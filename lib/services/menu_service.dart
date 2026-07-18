import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart' hide Order;
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/models.dart';

/// Singleton that persists [MenuItem]s permanently in the `menu_items`
/// Firestore collection (one doc per item, doc id = [MenuItem.id]) so a
/// menu edited on one device — Menu Management on the manager's phone,
/// say — shows up immediately on every other device, including the QR
/// ordering menu guests see (menu reads are open to anyone in
/// firestore.rules, since QR guests never sign in). All screens that
/// previously read from [SampleData.menuItems] should read
/// [MenuService.instance.items] instead.
///
/// A SharedPreferences copy is kept as an instant-paint / fully offline
/// fallback — mirrors [SettingsService] and [InventoryService] — so the
/// menu still loads instantly (and edits still queue) with no network at
/// all; Firestore's own offline persistence, enabled in main.dart, backs
/// the writes/reads too. [SampleData.menuItems] is kept in sync on every
/// update so legacy call-sites that still reference the static list get
/// current data without a separate migration.
class MenuService {
  MenuService._();
  static final MenuService instance = MenuService._();

  static const _kKey = 'menu_items_v1';

  final ValueNotifier<List<MenuItem>> items = ValueNotifier<List<MenuItem>>([]);

  final CollectionReference<Map<String, dynamic>> _col =
      FirebaseFirestore.instance.collection('menu_items');

  bool _initialized = false;
  bool _seededThisSession = false;

  /// Must be called once during app startup (before [runApp]). Loads the
  /// local cache (or first-launch defaults) synchronously-ish so the menu
  /// is available immediately, then starts a live Firestore listener so
  /// every device converges on the same data shortly after.
  Future<void> init() async {
    if (_initialized) return;
    _initialized = true;
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_kKey);
    List<MenuItem> loaded;
    if (raw != null && raw.isNotEmpty) {
      try {
        final List<dynamic> decoded = jsonDecode(raw) as List<dynamic>;
        loaded =
            decoded.map((e) => _fromJson(e as Map<String, dynamic>)).toList();
      } catch (_) {
        // Corrupt data — fall back to defaults
        loaded = _defaults();
      }
    } else {
      // First launch — seed default menu
      loaded = _defaults();
    }
    items.value = loaded;
    // Keep legacy static reference in sync
    SampleData.menuItems = loaded;
    // Persist immediately so first-launch defaults are saved locally
    await _persist(prefs);
    _listen();
  }

  void _listen() {
    _col.snapshots().listen((snap) async {
      if (snap.docs.isEmpty && !_seededThisSession) {
        // Nothing in Firestore yet for this business — push up whatever
        // we currently have (cache or first-launch defaults) so it
        // becomes the shared source of truth for every device.
        _seededThisSession = true;
        for (final item in items.value) {
          await _col.doc(item.id).set(_toJson(item)).catchError((_) {});
        }
        return;
      }
      _seededThisSession = true;
      final list = snap.docs.map((d) => _fromJson(d.data())).toList();
      items.value = list;
      SampleData.menuItems = list;
      await _save();
    }, onError: (_) {
      // Offline (or not yet signed in) — keep whatever's already cached
      // locally rather than clearing the menu.
    });
  }

  // ── Mutations ──────────────────────────────────────────────────────────

  Future<void> addItem(MenuItem item) async {
    items.value = [...items.value, item];
    SampleData.menuItems = items.value;
    await _save();
    await _col.doc(item.id).set(_toJson(item)).catchError((_) {});
  }

  Future<void> updateItem(MenuItem updated) async {
    items.value =
        items.value.map((m) => m.id == updated.id ? updated : m).toList();
    SampleData.menuItems = items.value;
    await _save();
    await _col.doc(updated.id).set(_toJson(updated)).catchError((_) {});
  }

  Future<void> deleteItem(String id) async {
    items.value = items.value.where((m) => m.id != id).toList();
    SampleData.menuItems = items.value;
    await _save();
    await _col.doc(id).delete().catchError((_) {});
  }

  Future<void> toggleAvailability(String id, bool available) async {
    items.value = items.value.map((m) {
      if (m.id == id) m.isAvailable = available;
      return m;
    }).toList();
    SampleData.menuItems = items.value;
    await _save();
    await _col.doc(id).set(
        {'isAvailable': available}, SetOptions(merge: true)).catchError((_) {});
  }

  /// Re-files every menu item currently under [oldCategory] into
  /// [newCategory]. Called by [CategoryService.renameCategory] so a
  /// category rename never leaves items pointing at a name that no
  /// longer exists.
  Future<void> renameCategory(String oldCategory, String newCategory) async {
    if (oldCategory == newCategory) return;
    final affectedIds = items.value
        .where((m) => m.category == oldCategory)
        .map((m) => m.id)
        .toSet();
    if (affectedIds.isEmpty) return;
    final updated = items.value.map((m) {
      if (!affectedIds.contains(m.id)) return m;
      return MenuItem(
        id: m.id,
        name: m.name,
        price: m.price,
        category: newCategory,
        emoji: m.emoji,
        description: m.description,
        rating: m.rating,
        isAvailable: m.isAvailable,
        isVeg: m.isVeg,
        imageBase64: m.imageBase64,
      );
    }).toList();
    items.value = updated;
    SampleData.menuItems = updated;
    await _save();
    for (final item in updated.where((m) => affectedIds.contains(m.id))) {
      await _col.doc(item.id).set(_toJson(item)).catchError((_) {});
    }
  }

  // ── Persistence (local cache) ─────────────────────────────────────────

  Future<void> _save() async {
    final prefs = await SharedPreferences.getInstance();
    await _persist(prefs);
  }

  Future<void> _persist(SharedPreferences prefs) async {
    final encoded = jsonEncode(items.value.map(_toJson).toList());
    await prefs.setString(_kKey, encoded);
  }

  // ── Serialisation ──────────────────────────────────────────────────────

  static Map<String, dynamic> _toJson(MenuItem m) => {
        'id': m.id,
        'name': m.name,
        'price': m.price,
        'category': m.category,
        'emoji': m.emoji,
        'description': m.description,
        'rating': m.rating,
        'isAvailable': m.isAvailable,
        'isVeg': m.isVeg,
        'imageBase64': m.imageBase64,
      };

  static MenuItem _fromJson(Map<String, dynamic> j) => MenuItem(
        id: j['id'] as String,
        name: j['name'] as String,
        price: (j['price'] as num).toDouble(),
        category: j['category'] as String,
        emoji: j['emoji'] as String,
        description: j['description'] as String? ?? '',
        rating: (j['rating'] as num?)?.toDouble() ?? 4.5,
        isAvailable: j['isAvailable'] as bool? ?? true,
        // Older saved menus won't have this field — default to veg so
        // nothing silently disappears from an existing "Veg" filter.
        isVeg: j['isVeg'] as bool? ?? true,
        imageBase64: j['imageBase64'] as String?,
      );

  // ── Default seed data ──────────────────────────────────────────────────

  static List<MenuItem> _defaults() => [
        MenuItem(
            id: '1',
            name: 'Cheese Burger',
            price: 12.00,
            category: 'Burgers',
            emoji: '🍔',
            description:
                'Juicy grilled patty, melted cheddar, fresh lettuce and house sauce.',
            rating: 4.6,
            isVeg: false),
        MenuItem(
            id: '2',
            name: 'Margherita Pizza',
            price: 15.00,
            category: 'Pizza',
            emoji: '🍕',
            description:
                'Classic wood-fired pizza with tomato, mozzarella and fresh basil.',
            rating: 4.8,
            isVeg: true),
        MenuItem(
            id: '3',
            name: 'Pasta Alfredo',
            price: 11.00,
            category: 'Pasta',
            emoji: '🍝',
            description:
                'Creamy parmesan alfredo sauce tossed with fettuccine.',
            rating: 4.4,
            isVeg: true),
        MenuItem(
            id: '4',
            name: 'Crispy Fries',
            price: 4.50,
            category: 'Sides',
            emoji: '🍟',
            description: 'Golden, crunchy fries seasoned with sea salt.',
            rating: 4.3,
            isVeg: true),
        MenuItem(
            id: '5',
            name: 'Tacos',
            price: 9.00,
            category: 'Mexican',
            emoji: '🌮',
            description:
                'Soft tortillas loaded with spiced filling, salsa and cheese.',
            rating: 4.5,
            isVeg: false),
        MenuItem(
            id: '6',
            name: 'Coke',
            price: 3.00,
            category: 'Drinks',
            emoji: '🥤',
            description: 'Ice-cold classic cola, served chilled.',
            rating: 4.2,
            isVeg: true),
        MenuItem(
            id: '7',
            name: 'Chocolate Lava',
            price: 8.00,
            category: 'Desserts',
            emoji: '🍫',
            description: 'Warm chocolate cake with a molten chocolate center.',
            rating: 4.9,
            isVeg: true),
        MenuItem(
            id: '8',
            name: 'Caesar Salad',
            price: 10.00,
            category: 'Salads',
            emoji: '🥗',
            description:
                'Crisp romaine, parmesan, croutons and Caesar dressing.',
            rating: 4.1,
            isVeg: true),
        MenuItem(
            id: '9',
            name: 'Grilled Chicken',
            price: 16.00,
            category: 'Mains',
            emoji: '🍗',
            description: 'Herb-marinated chicken grilled to perfection.',
            rating: 4.7,
            isVeg: false),
        MenuItem(
            id: '10',
            name: 'Iced Coffee',
            price: 5.00,
            category: 'Drinks',
            emoji: '☕',
            description: 'Smooth cold-brew coffee over ice.',
            rating: 4.4,
            isVeg: true),
        MenuItem(
            id: '11',
            name: 'Club Sandwich',
            price: 13.00,
            category: 'Sandwiches',
            emoji: '🥪',
            description:
                'Triple-decker sandwich with chicken, egg, lettuce and tomato.',
            rating: 4.5,
            isVeg: false),
        MenuItem(
            id: '12',
            name: 'Tiramisu',
            price: 7.50,
            category: 'Desserts',
            emoji: '🍰',
            description:
                'Classic Italian dessert with coffee-soaked layers and mascarpone.',
            rating: 4.8,
            isVeg: true),
      ];
}
