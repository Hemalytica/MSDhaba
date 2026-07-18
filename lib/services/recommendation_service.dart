import '../models/models.dart';
import 'order_service.dart';

/// Lightweight recommendation engine — no external AI service required.
/// It mines past paid orders for co-occurrence patterns ("people who
/// ordered X also ordered Y") and falls back to overall popularity and
/// complementary categories (drinks/sides/desserts) when there isn't
/// enough order history yet (e.g. a brand-new restaurant).
class RecommendationService {
  RecommendationService._();

  /// Categories treated as natural "add-ons" to a main dish when nothing
  /// better can be inferred from history.
  static const _addOnCategories = ['Drinks', 'Sides', 'Desserts'];

  /// Returns up to [limit] menu items recommended alongside [cartItems],
  /// excluding anything already in the cart. Combines:
  ///  1. Frequently-bought-together pairs from real order history.
  ///  2. Restaurant-wide popular items (by how often they appear in paid
  ///     orders), as a tiebreaker / fallback.
  ///  3. Complementary add-on categories (drinks/sides/desserts) so a
  ///     cart of just mains always gets a sensible nudge.
  static List<MenuItem> recommendFor(
    List<CartItem> cartItems, {
    int limit = 4,
  }) {
    final cartItemIds = cartItems.map((c) => c.item.id).toSet();
    final paidOrders = OrderService.instance.orders.value
        .where((o) => o.status == OrderStatus.paid)
        .toList();

    // ── 1. Co-occurrence score: for every past order that contains at
    // least one item currently in the cart, count every *other* item in
    // that order as a vote for "frequently bought together".
    final coOccurrence = <String, int>{};
    for (final order in paidOrders) {
      final idsInOrder = order.items.map((c) => c.item.id).toSet();
      final overlap = idsInOrder.intersection(cartItemIds);
      if (overlap.isEmpty) continue;
      for (final ci in order.items) {
        if (cartItemIds.contains(ci.item.id)) continue;
        coOccurrence[ci.item.id] = (coOccurrence[ci.item.id] ?? 0) + 1;
      }
    }

    // ── 2. Overall popularity, used as a fallback/tiebreaker.
    final popularity = <String, int>{};
    for (final order in paidOrders) {
      for (final ci in order.items) {
        if (cartItemIds.contains(ci.item.id)) continue;
        popularity[ci.item.id] = (popularity[ci.item.id] ?? 0) + ci.quantity;
      }
    }

    // Combined score: co-occurrence weighted heavily over raw popularity.
    final scored = <String, double>{};
    for (final item in SampleData.menuItems) {
      if (cartItemIds.contains(item.id) || !item.isAvailable) continue;
      final co = coOccurrence[item.id] ?? 0;
      final pop = popularity[item.id] ?? 0;
      scored[item.id] = (co * 3.0) + (pop * 1.0);
    }

    var ranked = SampleData.menuItems
        .where((m) => scored.containsKey(m.id) && scored[m.id]! > 0)
        .toList()
      ..sort((a, b) => scored[b.id]!.compareTo(scored[a.id]!));

    // ── 3. Not enough signal yet (new restaurant / empty history) —
    // recommend complementary add-on categories instead, preferring ones
    // not already represented in the cart, then top-rated items overall.
    if (ranked.length < limit) {
      final cartCategories = cartItems.map((c) => c.item.category).toSet();
      final addOns = SampleData.menuItems
          .where((m) =>
              !cartItemIds.contains(m.id) &&
              m.isAvailable &&
              _addOnCategories.contains(m.category) &&
              !cartCategories.contains(m.category) &&
              !ranked.contains(m))
          .toList()
        ..sort((a, b) => b.rating.compareTo(a.rating));

      final remainder = SampleData.menuItems
          .where((m) =>
              !cartItemIds.contains(m.id) &&
              m.isAvailable &&
              !ranked.contains(m) &&
              !addOns.contains(m))
          .toList()
        ..sort((a, b) => b.rating.compareTo(a.rating));

      ranked = [...ranked, ...addOns, ...remainder];
    }

    return ranked.take(limit).toList();
  }

  /// "Popular Combo" — the single most common multi-item pairing across
  /// all paid order history, used to show a quick "X + Y" suggestion.
  /// Returns null if there isn't enough order history yet.
  static List<MenuItem>? popularCombo() {
    final paidOrders = OrderService.instance.orders.value
        .where((o) => o.status == OrderStatus.paid && o.items.length >= 2)
        .toList();
    if (paidOrders.isEmpty) return null;

    final pairCounts = <String, int>{};
    final pairItems = <String, List<MenuItem>>{};
    for (final order in paidOrders) {
      final uniqueItems = {for (final ci in order.items) ci.item.id: ci.item}
          .values
          .toList();
      for (var i = 0; i < uniqueItems.length; i++) {
        for (var j = i + 1; j < uniqueItems.length; j++) {
          final a = uniqueItems[i];
          final b = uniqueItems[j];
          final key = ([a.id, b.id]..sort()).join('+');
          pairCounts[key] = (pairCounts[key] ?? 0) + 1;
          pairItems[key] = [a, b];
        }
      }
    }
    if (pairCounts.isEmpty) return null;
    final topKey =
        pairCounts.entries.reduce((a, b) => a.value >= b.value ? a : b).key;
    return pairItems[topKey];
  }
}
