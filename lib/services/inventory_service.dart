import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart' hide Order;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/models.dart';
import '../theme/app_theme.dart';
import 'notification_service.dart';

/// Persists [InventoryItem]s permanently in the `inventory` Firestore
/// collection (one doc per item, doc id = [InventoryItem.id]) so stock
/// levels set by any staff member, on any device, are visible to every
/// other device instantly — and survive a reinstall or a switch to a new
/// phone/tablet, the same way [MenuService] does for the menu and
/// [CustomerService] does for customers.
///
/// Previously inventory only ever lived in SharedPreferences on whichever
/// single device it was edited on: stock counts set at the kitchen tablet
/// were invisible on the manager's phone, and a reinstall or device swap
/// wiped them for good.
///
/// A SharedPreferences copy is still kept as an instant-paint / fully
/// offline fallback (mirrors [SettingsService]) — Firestore's own offline
/// persistence, enabled in main.dart, backs the writes/reads too, so
/// edits made offline queue and sync automatically once connectivity
/// returns.
class InventoryService {
  InventoryService._() {
    _ready = _loadCache();
    _listen();
  }
  static final InventoryService instance = InventoryService._();

  static const _kCacheKey = 'inventory_items_cache_v1';

  final ValueNotifier<List<InventoryItem>> items =
      ValueNotifier<List<InventoryItem>>([]);

  final CollectionReference<Map<String, dynamic>> _col =
      FirebaseFirestore.instance.collection('inventory');

  bool _seededThisSession = false;

  /// Resolves once the local cache has been read into [items], so a
  /// caller that needs data right away (e.g. a screen's initial build)
  /// can `await InventoryService.instance.ready` instead of racing the
  /// async cache read and seeing an empty list.
  late final Future<void> _ready;
  Future<void> get ready => _ready;

  Future<void> _loadCache() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_kCacheKey);
    if (raw == null || raw.isEmpty) return;
    try {
      final decoded = jsonDecode(raw) as List;
      items.value = decoded
          .map((e) => InventoryItem.fromJson(Map<String, dynamic>.from(e)))
          .toList();
    } catch (_) {
      // Corrupt cache — ignore; the Firestore snapshot below will
      // repopulate it shortly (or defaults will be seeded).
    }
  }

  void _listen() {
    _col.snapshots().listen((snap) async {
      if (snap.docs.isEmpty && !_seededThisSession) {
        // Nothing in Firestore yet for this business — seed it once with
        // the starter list so there's something to work with, mirroring
        // MenuService's first-launch default seeding. The snapshot
        // listener will pick the seeded docs straight back up.
        _seededThisSession = true;
        final defaults = SampleData.defaultInventory;
        for (final item in defaults) {
          await _col.doc(item.id).set(item.toJson()).catchError((_) {});
        }
        return;
      }
      _seededThisSession = true;
      final list = snap.docs
          .map((d) => InventoryItem.fromJson(d.data()))
          .toList()
        ..sort((a, b) => a.name.compareTo(b.name));
      items.value = list;
      _checkLowStock(list);
      _saveCache(list);
    }, onError: (_) {
      // Offline (or not yet signed in) — keep whatever's already cached
      // locally rather than clearing the list.
    });
  }

  Future<void> _saveCache(List<InventoryItem> list) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
        _kCacheKey, jsonEncode(list.map((i) => i.toJson()).toList()));
  }

  bool get isLowStockAny => items.value.any((i) => i.isLowStock);

  List<InventoryItem> get lowStock =>
      items.value.where((i) => i.isLowStock).toList();

  // Ids already alerted on so a still-low item doesn't re-notify on every
  // sync — cleared for an item the moment it's restocked back above its
  // minimum, so the next time it dips low it alerts again.
  final Set<String> _lowStockNotified = {};

  void _checkLowStock(List<InventoryItem> list) {
    for (final item in list) {
      if (item.isLowStock) {
        if (_lowStockNotified.add(item.id)) {
          NotificationService.instance.notify(
            icon: Icons.inventory_2_outlined,
            color: AppColors.errorRed,
            title: 'Low Stock — ${item.name}',
            sub:
                '${_fmtQty(item.available)} ${item.unit} left (min ${_fmtQty(item.minimum)} ${item.unit})',
            category: AppNotificationCategory.lowStock,
          );
        }
      } else {
        _lowStockNotified.remove(item.id);
      }
    }
  }

  String _fmtQty(double v) =>
      v % 1 == 0 ? v.toStringAsFixed(0) : v.toStringAsFixed(1);

  /// Adds a new item. Optimistic local update so the UI reflects it
  /// instantly, even before the Firestore round trip completes.
  Future<void> addItem(InventoryItem item) async {
    items.value = [...items.value, item];
    _checkLowStock(items.value);
    await _saveCache(items.value);
    await _col.doc(item.id).set(item.toJson()).catchError((_) {
      // Firestore's offline cache will retry the write automatically.
    });
  }

  Future<void> updateItem(InventoryItem updated) async {
    items.value =
        items.value.map((i) => i.id == updated.id ? updated : i).toList();
    _checkLowStock(items.value);
    await _saveCache(items.value);
    await _col.doc(updated.id).set(updated.toJson()).catchError((_) {});
  }

  Future<void> deleteItem(String id) async {
    items.value = items.value.where((i) => i.id != id).toList();
    await _saveCache(items.value);
    await _col.doc(id).delete().catchError((_) {});
  }
}