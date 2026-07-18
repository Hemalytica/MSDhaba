import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart' hide Order;
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'menu_service.dart';

/// Singleton that persists the list of menu categories (e.g. "Starters",
/// "Gravy", "Rice", "Veg", "Non-Veg") the Owner defines, mirroring
/// [MenuService]'s Firestore-first / SharedPreferences-fallback pattern so
/// a category added or removed on one device shows up everywhere,
/// including the QR ordering menu guests see (reads are open to anyone).
///
/// Categories are stored as one doc per category in the `menu_categories`
/// collection, doc id = the category name itself (so duplicates are
/// naturally impossible and delete/lookup is a simple doc reference).
class CategoryService {
  CategoryService._();
  static final CategoryService instance = CategoryService._();

  static const _kKey = 'menu_categories_v1';

  final ValueNotifier<List<String>> categories =
      ValueNotifier<List<String>>([]);

  final CollectionReference<Map<String, dynamic>> _col =
      FirebaseFirestore.instance.collection('menu_categories');

  bool _initialized = false;
  bool _seededThisSession = false;

  /// Must be called once during app startup (before [runApp]), same as
  /// [MenuService.init]. Loads the local cache (or first-launch defaults)
  /// immediately, then starts a live Firestore listener so every device
  /// converges on the same category list shortly after.
  Future<void> init() async {
    if (_initialized) return;
    _initialized = true;
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_kKey);
    List<String> loaded;
    if (raw != null && raw.isNotEmpty) {
      try {
        final List<dynamic> decoded = jsonDecode(raw) as List<dynamic>;
        loaded = decoded.map((e) => e as String).toList();
      } catch (_) {
        loaded = _defaults();
      }
    } else {
      loaded = _defaults();
    }
    categories.value = loaded;
    await _persist(prefs);
    _listen();
  }

  void _listen() {
    _col.orderBy('order').snapshots().listen((snap) async {
      if (snap.docs.isEmpty && !_seededThisSession) {
        // Nothing in Firestore yet for this business — push up whatever
        // we currently have (cache or first-launch defaults) so it
        // becomes the shared source of truth for every device.
        _seededThisSession = true;
        for (var i = 0; i < categories.value.length; i++) {
          final name = categories.value[i];
          await _col
              .doc(name)
              .set({'name': name, 'order': i}).catchError((_) {});
        }
        return;
      }
      _seededThisSession = true;
      final list = snap.docs
          .map((d) => (d.data()['name'] as String?) ?? d.id)
          .toList();
      categories.value = list;
      await _save();
    }, onError: (_) {
      // Offline (or not yet signed in) — keep whatever's already cached.
    });
  }

  // ── Mutations ──────────────────────────────────────────────────────────

  /// Adds a new category. No-ops (returns false) if a category with the
  /// same name (case-insensitive) already exists.
  Future<bool> addCategory(String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return false;
    final exists = categories.value
        .any((c) => c.toLowerCase() == trimmed.toLowerCase());
    if (exists) return false;
    final updated = [...categories.value, trimmed];
    categories.value = updated;
    await _save();
    await _col
        .doc(trimmed)
        .set({'name': trimmed, 'order': updated.length - 1}).catchError((_) {});
    return true;
  }

  Future<void> deleteCategory(String name) async {
    categories.value = categories.value.where((c) => c != name).toList();
    await _save();
    await _col.doc(name).delete().catchError((_) {});
  }

  /// Renames a category in place (same position in the list) and cascades
  /// the rename to every menu item currently filed under [oldName] — via
  /// [MenuService.renameCategory] — so items never end up orphaned under a
  /// category name that no longer exists. Returns false (no-op) if
  /// [newName] is blank or collides with another existing category.
  Future<bool> renameCategory(String oldName, String newName) async {
    final trimmed = newName.trim();
    if (trimmed.isEmpty) return false;
    if (trimmed == oldName) return true;
    if (trimmed.toLowerCase() != oldName.toLowerCase()) {
      final exists = categories.value
          .any((c) => c.toLowerCase() == trimmed.toLowerCase());
      if (exists) return false;
    }
    final idx = categories.value.indexOf(oldName);
    if (idx == -1) return false;
    final updated = [...categories.value];
    updated[idx] = trimmed;
    categories.value = updated;
    await _save();
    await _col.doc(oldName).delete().catchError((_) {});
    await _col
        .doc(trimmed)
        .set({'name': trimmed, 'order': idx}).catchError((_) {});
    await MenuService.instance.renameCategory(oldName, trimmed);
    return true;
  }

  // ── Persistence (local cache) ─────────────────────────────────────────

  Future<void> _save() async {
    final prefs = await SharedPreferences.getInstance();
    await _persist(prefs);
  }

  Future<void> _persist(SharedPreferences prefs) async {
    await prefs.setString(_kKey, jsonEncode(categories.value));
  }

  // ── Default seed data ──────────────────────────────────────────────────
  // Matches the categories the sample menu items already use so nothing
  // looks unfiled on first launch.

  static List<String> _defaults() => [
        'Burgers',
        'Pizza',
        'Pasta',
        'Sides',
        'Mexican',
        'Drinks',
        'Desserts',
        'Salads',
        'Mains',
        'Sandwiches',
      ];
}
