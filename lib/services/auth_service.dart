import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart' hide Order;
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

/// ─── Roles ──────────────────────────────────────────────────────────────
/// Every staff account (i.e. every account that signs in through the
/// Login/Sign Up screens) is assigned exactly one of these roles. QR-menu
/// guests never sign in, so "Customer" isn't represented here.
enum AppRole { owner, cashier, waiter, kitchen, inventory }

extension AppRoleX on AppRole {
  String get label => switch (this) {
        AppRole.owner => 'Owner / Admin',
        AppRole.cashier => 'Cashier',
        AppRole.waiter => 'Waiter',
        AppRole.kitchen => 'Kitchen Staff',
        AppRole.inventory => 'Inventory Manager',
      };

  static AppRole fromName(String? name) => AppRole.values.firstWhere(
        (r) => r.name == name,
        orElse: () => AppRole.waiter,
      );
}

/// Feature keys used to gate navigation/screens. Kept as plain strings (not
/// an enum) so new features can be added without touching every call site.
class Perm {
  static const dashboard = 'dashboard';
  static const tables = 'tables';
  static const kitchen = 'kitchen';
  static const bill = 'bill';
  static const orders = 'orders';
  static const waiter = 'waiter';
  static const inventory = 'inventory';
  static const customers = 'customers';
  static const reports = 'reports';
  static const menu = 'menu';
  static const qr = 'qr';
  static const feedback = 'feedback';
  static const settings = 'settings';
  static const users = 'users'; // Owner-only: manage staff roles
}

/// Which feature keys each role is allowed to see/use. Owner always has
/// every permission regardless of what's listed here.
const Map<AppRole, Set<String>> _rolePermissions = {
  AppRole.owner: {
    Perm.dashboard,
    Perm.tables,
    Perm.kitchen,
    Perm.bill,
    Perm.orders,
    Perm.waiter,
    Perm.inventory,
    Perm.customers,
    Perm.reports,
    Perm.menu,
    Perm.qr,
    Perm.feedback,
    Perm.settings,
    Perm.users,
  },
  AppRole.cashier: {
    Perm.dashboard,
    Perm.tables,
    Perm.bill,
    Perm.orders,
    Perm.customers,
    Perm.qr,
    Perm.feedback,
    Perm.reports,
    Perm.settings,
  },
  AppRole.waiter: {
    Perm.tables,
    Perm.waiter,
    Perm.kitchen,
    Perm.orders,
  },
  AppRole.kitchen: {
    Perm.kitchen,
  },
  AppRole.inventory: {
    Perm.inventory,
    Perm.reports,
  },
};

class AppUser {
  final String uid;
  final String name;
  final String email;
  final AppRole role;
  final bool active;
  final DateTime? createdAt;

  AppUser({
    required this.uid,
    required this.name,
    required this.email,
    required this.role,
    this.active = true,
    this.createdAt,
  });

  bool can(String permKey) =>
      role == AppRole.owner || (_rolePermissions[role]?.contains(permKey) ?? false);

  Map<String, dynamic> toMap() => {
        'uid': uid,
        'name': name,
        'email': email,
        'role': role.name,
        'active': active,
        'createdAt':
            createdAt == null ? FieldValue.serverTimestamp() : Timestamp.fromDate(createdAt!),
      };

  factory AppUser.fromMap(Map<String, dynamic> map) => AppUser(
        uid: map['uid'] as String? ?? '',
        name: map['name'] as String? ?? 'Staff',
        email: map['email'] as String? ?? '',
        role: AppRoleX.fromName(map['role'] as String?),
        active: map['active'] as bool? ?? true,
        createdAt: (map['createdAt'] as Timestamp?)?.toDate(),
      );

  AppUser copyWith({AppRole? role, bool? active}) => AppUser(
        uid: uid,
        name: name,
        email: email,
        role: role ?? this.role,
        active: active ?? this.active,
        createdAt: createdAt,
      );
}

/// Loads/creates the signed-in user's role document and keeps it live so
/// the whole app (nav, screens, settings) reacts instantly if an owner
/// changes someone's role while they're using the app.
class AuthService {
  AuthService._() {
    FirebaseAuth.instance.authStateChanges().listen(_onAuthChanged);
  }
  static final AuthService instance = AuthService._();

  final CollectionReference<Map<String, dynamic>> _col =
      FirebaseFirestore.instance.collection('users');

  /// null while signed out OR while the user doc hasn't loaded yet.
  /// Check [loading] to tell the two apart.
  final ValueNotifier<AppUser?> currentUser = ValueNotifier<AppUser?>(null);
  final ValueNotifier<bool> loading = ValueNotifier<bool>(false);

  void _onAuthChanged(User? user) {
    _sub?.cancel();
    if (user == null) {
      currentUser.value = null;
      loading.value = false;
      return;
    }
    loading.value = true;
    _sub = _col.doc(user.uid).snapshots().listen((doc) async {
      if (doc.exists) {
        currentUser.value = AppUser.fromMap(doc.data()!);
        loading.value = false;
      } else {
        // First sign-in on this device after account creation — bootstrap
        // the role doc.
        await _bootstrapUserDoc(user);
      }
    }, onError: (_) {
      loading.value = false;
    });
  }

  StreamSubscription? _sub;

  Future<void> _bootstrapUserDoc(User user) async {
    // The very first staff account ever created becomes the Owner/Admin
    // automatically; everyone after that starts as a Waiter until an
    // Owner promotes them from Settings → Users & Roles.
    final existing = await _col.limit(1).get();
    final role = existing.docs.isEmpty ? AppRole.owner : AppRole.waiter;
    final appUser = AppUser(
      uid: user.uid,
      name: user.displayName?.trim().isNotEmpty == true
          ? user.displayName!.trim()
          : (user.email?.split('@').first ?? 'Staff'),
      email: user.email ?? '',
      role: role,
      active: true,
      createdAt: DateTime.now(),
    );
    await _col.doc(user.uid).set(appUser.toMap());
    // The snapshot listener above will pick this up and populate
    // currentUser; nothing else to do here.
  }

  /// Call once right after a successful sign-in/sign-up so role data is
  /// ready before MainShell builds its nav (avoids a flash of the wrong
  /// menu). Safe to call even if a listener is already in flight.
  Future<void> bootstrapAfterSignIn() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    final doc = await _col.doc(user.uid).get();
    if (!doc.exists) {
      await _bootstrapUserDoc(user);
    }
  }

  bool can(String permKey) => currentUser.value?.can(permKey) ?? false;

  /// All staff accounts, for the Owner's Users & Roles screen.
  Stream<List<AppUser>> watchAllUsers() => _col
      .orderBy('createdAt', descending: true)
      .snapshots()
      .map((s) => s.docs.map((d) => AppUser.fromMap(d.data())).toList());

  Future<void> setRole(String uid, AppRole role) =>
      _col.doc(uid).update({'role': role.name});

  Future<void> setActive(String uid, bool active) =>
      _col.doc(uid).update({'active': active});
}
