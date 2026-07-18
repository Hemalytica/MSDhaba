import 'package:cloud_firestore/cloud_firestore.dart' hide Order;
import 'package:flutter/foundation.dart';
import '../models/models.dart';

/// Global real-time customer store, synced with the `customers` collection
/// in Firestore (doc id = sanitized phone number) so a guest's profile,
/// spend, and loyalty points stay consistent no matter which till or
/// device served them.
class CustomerService {
  CustomerService._() {
    _listen();
  }
  static final CustomerService instance = CustomerService._();

  final ValueNotifier<List<Customer>> customers =
      ValueNotifier<List<Customer>>([]);

  final CollectionReference<Map<String, dynamic>> _col =
      FirebaseFirestore.instance.collection('customers');

  void _listen() {
    _col.snapshots().listen((snap) {
      customers.value =
          snap.docs.map((d) => Customer.fromMap(d.data())).toList();
    }, onError: (_) {
      // Offline — keep whatever's already cached locally.
    });
  }

  String _sanitize(String s) => s.replaceAll(RegExp(r'[^0-9A-Za-z]'), '');

  /// Stable Firestore doc id for a customer. Orders placed with a phone
  /// number (Cashier / Create Bill) are keyed by phone, since that's the
  /// reliable cross-visit identifier. Orders placed without one (Waiter
  /// App, QR Menu, Table Order — none of which collect a phone number)
  /// fall back to a name-based key so they still get a customer record
  /// instead of being silently dropped, while still being kept separate
  /// from other named guests.
  String _docIdFor(String phone, String name) {
    final p = _sanitize(phone);
    if (p.isNotEmpty) return 'p_$p';
    final n = _sanitize(name.isEmpty ? 'Walk-in Guest' : name).toLowerCase();
    return 'n_$n';
  }

  /// Add or update a customer. If a matching customer already exists
  /// (same phone, or same name when no phone was captured), their
  /// totalSpent, loyaltyPoints, and visit count are incremented instead of
  /// a duplicate record being created. The increment is applied atomically
  /// server-side so concurrent bills from different devices/sources
  /// (QR Menu, Waiter App, Cashier, Table Order) never clobber each other.
  void upsertCustomer(Customer incoming) {
    final name = incoming.name.trim().isEmpty
        ? 'Walk-in Guest'
        : incoming.name.trim();
    final phone = incoming.phone.trim();
    final id = _docIdFor(phone, name);

    // Optimistic local update for instant UI feedback — the authoritative
    // snapshot listener above will reconcile this as soon as the write
    // round-trips, but this makes new/updated customers show up in the
    // Customers page immediately, without a manual refresh.
    final list = List<Customer>.from(customers.value);
    final idx = list.indexWhere((c) => _docIdFor(c.phone, c.name) == id);
    if (idx >= 0) {
      final existing = list[idx];
      list[idx] = Customer(
        name: name,
        phone: phone.isNotEmpty ? phone : existing.phone,
        totalSpent: existing.totalSpent + incoming.totalSpent,
        loyaltyPoints: existing.loyaltyPoints + incoming.loyaltyPoints,
        visits: existing.visits + 1,
      );
    } else {
      list.add(Customer(
        name: name,
        phone: phone,
        totalSpent: incoming.totalSpent,
        loyaltyPoints: incoming.loyaltyPoints,
        visits: 1,
      ));
    }
    customers.value = list;

    // Authoritative server-side increment, merged into the same `customers`
    // collection (no separate/duplicate collection involved).
    _col.doc(id).set({
      'name': name,
      'phone': phone,
      'totalSpent': FieldValue.increment(incoming.totalSpent),
      'loyaltyPoints': FieldValue.increment(incoming.loyaltyPoints),
      'visits': FieldValue.increment(1),
    }, SetOptions(merge: true)).catchError((_) {
      // Firestore's offline cache will retry the write automatically.
    });
  }

  double get totalRevenue =>
      customers.value.fold(0.0, (s, c) => s + c.totalSpent);

  double get avgPoints => customers.value.isEmpty
      ? 0
      : customers.value.fold(0, (s, c) => s + c.loyaltyPoints) /
          customers.value.length;

  Customer? byPhone(String phone) {
    try {
      return customers.value.firstWhere((c) => c.phone == phone);
    } catch (_) {
      return null;
    }
  }
}
