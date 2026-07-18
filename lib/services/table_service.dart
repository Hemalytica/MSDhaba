import 'package:cloud_firestore/cloud_firestore.dart' hide Order;
import 'package:flutter/foundation.dart';
import '../models/models.dart';
import 'order_service.dart';
import 'notification_service.dart';
import '../theme/app_theme.dart';
import 'package:flutter/material.dart';

/// Global real-time table store. Drives Table Management, the Kitchen
/// Display System, and the customer-facing QR menu — all three read the
/// same [tables] notifier, which is itself kept in sync with the
/// `tables` collection in Firestore so changes made on one device
/// (e.g. a guest placing a QR order) are reflected instantly on every
/// other device (e.g. the kitchen tablet).
class TableService {
  TableService._() {
    _listen();
  }
  static final TableService instance = TableService._();

  final ValueNotifier<List<RestaurantTable>> tables =
      ValueNotifier<List<RestaurantTable>>([]);

  final CollectionReference<Map<String, dynamic>> _col =
      FirebaseFirestore.instance.collection('tables');

  bool _seeded = false;

  void _listen() {
    _col.snapshots().listen((snap) async {
      if (snap.docs.isEmpty && !_seeded) {
        _seeded = true;
        await _seedFirestore();
        return; // the write above will trigger another snapshot
      }
      final list = snap.docs
          .map((d) => RestaurantTable.fromMap(d.data()))
          .toList()
        ..sort((a, b) => int.parse(a.id.replaceAll(RegExp(r'[^0-9]'), ''))
            .compareTo(int.parse(b.id.replaceAll(RegExp(r'[^0-9]'), ''))));
      tables.value = list;
    }, onError: (_) {
      // Offline or Firestore unavailable — fall back to an in-memory seed
      // so the app remains usable without connectivity.
      if (tables.value.isEmpty) _seedLocalOnly();
    });
  }

  Future<void> _seedFirestore() async {
    final batch = FirebaseFirestore.instance.batch();
    for (var i = 0; i < 12; i++) {
      final t = RestaurantTable(
        id: 'T${i + 1}',
        name: 'Table ${i + 1}',
        capacity: (i % 3 == 0) ? 6 : 4,
      );
      batch.set(_col.doc(t.id), t.toMap());
    }
    await batch.commit();
  }

  void _seedLocalOnly() {
    tables.value = List.generate(
      12,
      (i) => RestaurantTable(
        id: 'T${i + 1}',
        name: 'Table ${i + 1}',
        capacity: (i % 3 == 0) ? 6 : 4,
      ),
    );
  }

  RestaurantTable byId(String id) => tables.value.firstWhere((t) => t.id == id);

  int get occupiedCount =>
      tables.value.where((t) => t.status != TableStatus.empty).length;

  // ── Table roster management (Owner/Admin) ─────────────────────────────
  /// Next free 'T{n}' id, based on the highest numeric suffix currently in
  /// use (not just the count), so ids stay unique even after tables in the
  /// middle of the roster have been removed.
  String _nextTableId() {
    var maxN = 0;
    for (final t in tables.value) {
      final n = int.tryParse(t.id.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;
      if (n > maxN) maxN = n;
    }
    return 'T${maxN + 1}';
  }

  /// Adds a brand-new table to the roster. [name] defaults to match the
  /// auto-generated id (e.g. "Table 13") if left blank.
  Future<RestaurantTable> addTable({String? name, int capacity = 4}) async {
    final id = _nextTableId();
    final t = RestaurantTable(
      id: id,
      name: (name == null || name.trim().isEmpty)
          ? 'Table ${id.replaceAll(RegExp(r'[^0-9]'), '')}'
          : name.trim(),
      capacity: capacity,
    );
    tables.value = [...tables.value, t];
    await _col.doc(t.id).set(t.toMap()).catchError((_) {});
    return t;
  }

  /// Updates a table's display name and/or seating capacity. Does not
  /// touch anything order/status related.
  Future<void> updateTableDetails(String tableId,
      {String? name, int? capacity}) async {
    final t = byId(tableId);
    final updated = RestaurantTable(
      id: t.id,
      name: (name == null || name.trim().isEmpty) ? t.name : name.trim(),
      capacity: capacity ?? t.capacity,
      status: t.status,
      cart: t.cart,
      customerName: t.customerName,
      customerType: t.customerType,
      paymentMethod: t.paymentMethod,
      openedAt: t.openedAt,
      kitchenSentAt: t.kitchenSentAt,
      kitchenStatus: t.kitchenStatus,
      kitchenStatusAt: t.kitchenStatusAt,
      mergedWithLabel: t.mergedWithLabel,
      waiterName: t.waiterName,
      currentOrderId: t.currentOrderId,
      activeRounds: t.activeRounds,
      servedItems: t.servedItems,
      lastServedItems: t.lastServedItems,
      roundOrderIds: t.roundOrderIds,
      pendingFeedback: t.pendingFeedback,
    );
    _update(updated);
  }

  /// Removes a table from the roster entirely. Only safe to call on a
  /// table that's currently Empty (no open order/session) — callers
  /// should confirm that in the UI before invoking this.
  Future<void> removeTable(String tableId) async {
    tables.value = tables.value.where((t) => t.id != tableId).toList();
    await _col.doc(tableId).delete().catchError((_) {});
  }

  /// Applies [table] to the local notifier immediately (so the UI updates
  /// with zero latency) and pushes the same state to Firestore in the
  /// background so every other connected device converges to it too.
  void _update(RestaurantTable table) {
    tables.value = tables.value
        .map((t) => t.id == table.id ? table : t)
        .toList(growable: false);
    _col.doc(table.id).set(table.toMap()).catchError((_) {
      // Write will retry automatically once connectivity returns, thanks
      // to Firestore's built-in offline queue.
    });
  }

  // ── Cart editing ──────────────────────────────────────────────────────
  void addItem(String tableId, MenuItem item, {String notes = ''}) {
    final t = byId(tableId);
    final idx = t.cart.indexWhere(
      (c) => c.item.id == item.id && c.notes == notes,
    );
    if (idx >= 0) {
      t.cart[idx].quantity++;
    } else {
      t.cart.add(CartItem(item: item, notes: notes));
    }
    if (t.status == TableStatus.empty) {
      t.status = TableStatus.ordered;
      t.openedAt = DateTime.now();
    } else if (t.status == TableStatus.occupied ||
        t.status == TableStatus.billRequested ||
        t.status == TableStatus.preparing) {
      // Customer is adding more items — whether a previous round was
      // already served (occupied/billRequested) or is still actively
      // cooking (preparing) — move the table into "ordered" so the "Send
      // to Kitchen" button reappears for this new, separate round.
      // Anything already sent to the kitchen (in activeRounds) or already
      // served (servedItems) is left completely untouched.
      t.status = TableStatus.ordered;
    }
    _update(t);
  }

  /// Edits an item's quantity in the *pending, not-yet-sent* cart only.
  /// Once a round has been sent to the kitchen its items live in
  /// [RestaurantTable.activeRounds] instead, safely out of reach here, so
  /// editing the pending cart can never disturb a round the kitchen is
  /// already cooking.
  void updateQty(String tableId, int cartIndex, int delta) {
    final t = byId(tableId);
    if (cartIndex < 0 || cartIndex >= t.cart.length) return;
    t.cart[cartIndex].quantity += delta;
    if (t.cart[cartIndex].quantity <= 0) {
      t.cart.removeAt(cartIndex);
    }
    // Only free the whole table when there's truly nothing left on the
    // order — no pending cart items, no served history, and nothing still
    // active in the kitchen.
    if (t.cart.isEmpty &&
        t.servedItems.isEmpty &&
        t.activeRounds.isEmpty &&
        t.status != TableStatus.empty) {
      _resetTable(t);
    } else {
      _update(t);
    }
  }

  /// Updates the special-instructions note on an existing cart line (e.g.
  /// "Extra Gravy", "Less Spice") without changing its quantity.
  void updateNote(String tableId, int cartIndex, String note) {
    final t = byId(tableId);
    if (cartIndex < 0 || cartIndex >= t.cart.length) return;
    t.cart[cartIndex].notes = note;
    _update(t);
  }

  void removeItem(String tableId, int cartIndex) {
    final t = byId(tableId);
    if (cartIndex < 0 || cartIndex >= t.cart.length) return;
    t.cart.removeAt(cartIndex);
    // Same rule as updateQty: don't reset (and lose history) just because
    // the pending cart is now empty — only reset when there's no served
    // history and nothing still cooking either.
    if (t.cart.isEmpty && t.servedItems.isEmpty && t.activeRounds.isEmpty) {
      _resetTable(t);
    } else {
      _update(t);
    }
  }

  void setCustomer(String tableId, {String? name, String? type}) {
    final t = byId(tableId);
    if (name != null) t.customerName = name;
    if (type != null) t.customerType = type;
    _update(t);
  }

  // ── Editing items that are already in the kitchen or already served ────
  // Staff-side corrections — e.g. the kitchen needs one less of something
  // that's still cooking, or a served item needs to be removed/added after
  // the fact. Every method here writes straight to the `tables` document
  // (so the customer's live QR tracker and every other staff screen update
  // immediately) and, for anything still in an active round, also mirrors
  // the change into that round's `orders/{billId}` document so the Kitchen
  // Display System — which reads the `orders` collection, not `tables` —
  // reflects it too.

  /// Adjusts the quantity of an item within a round that's still in the
  /// kitchen (not yet served). Removes the line if it drops to zero.
  void updateActiveRoundItemQty(
      String tableId, String billId, int itemIndex, int delta) {
    final t = byId(tableId);
    final roundIdx = t.activeRounds.indexWhere((r) => r.billId == billId);
    if (roundIdx == -1) return;
    final round = t.activeRounds[roundIdx];
    if (itemIndex < 0 || itemIndex >= round.items.length) return;
    final items = List<CartItem>.from(round.items);
    items[itemIndex].quantity += delta;
    if (items[itemIndex].quantity <= 0) items.removeAt(itemIndex);
    _replaceActiveRoundItems(t, roundIdx, items);
  }

  /// Removes an item entirely from a round still in the kitchen.
  void removeActiveRoundItem(String tableId, String billId, int itemIndex) {
    final t = byId(tableId);
    final roundIdx = t.activeRounds.indexWhere((r) => r.billId == billId);
    if (roundIdx == -1) return;
    final round = t.activeRounds[roundIdx];
    if (itemIndex < 0 || itemIndex >= round.items.length) return;
    final items = List<CartItem>.from(round.items)..removeAt(itemIndex);
    _replaceActiveRoundItems(t, roundIdx, items);
  }

  /// Adds a new item straight onto a round that's still in the kitchen
  /// (rather than starting a whole separate round for one extra item).
  void addActiveRoundItem(String tableId, String billId, MenuItem item,
      {String notes = '', int quantity = 1}) {
    final t = byId(tableId);
    final roundIdx = t.activeRounds.indexWhere((r) => r.billId == billId);
    if (roundIdx == -1) return;
    final round = t.activeRounds[roundIdx];
    final items = List<CartItem>.from(round.items);
    final existing =
        items.indexWhere((c) => c.item.id == item.id && c.notes == notes);
    if (existing >= 0) {
      items[existing].quantity += quantity;
    } else {
      items.add(CartItem(item: item, notes: notes, quantity: quantity));
    }
    _replaceActiveRoundItems(t, roundIdx, items);
  }

  void _replaceActiveRoundItems(
      RestaurantTable t, int roundIdx, List<CartItem> items) {
    final round = t.activeRounds[roundIdx];
    final rounds = List<KitchenRound>.from(t.activeRounds);
    final roundEmptied = items.isEmpty;
    if (roundEmptied) {
      rounds.removeAt(roundIdx);
    } else {
      rounds[roundIdx] = KitchenRound(
        billId: round.billId,
        items: items,
        status: round.status,
        statusAt: round.statusAt,
      );
    }
    t.activeRounds = rounds;
    if (roundEmptied) {
      // The round was deleted down to nothing before it was ever served —
      // it never happened, so it shouldn't still occupy a table status or
      // a live card on the Kitchen Display. Mirror the same fallback
      // markServed uses, and drop it from the round-id list that
      // generateBill later cleans up (there's nothing left to bill).
      t.roundOrderIds.remove(round.billId);
      _refreshLegacyMirror(t, round.billId);
      if (rounds.isEmpty && t.cart.isEmpty) {
        t.status = TableStatus.occupied;
      }
    }
    if (rounds.isEmpty && t.cart.isEmpty && t.servedItems.isEmpty) {
      _resetTable(t);
    } else {
      _update(t);
    }
    if (roundEmptied) {
      // Delete the order doc outright instead of leaving a zero-item
      // ghost card behind — updateItems() only changes `items`/`amount`,
      // it never touches kitchenStatus, so the Kitchen Display's
      // status-based filter would otherwise keep showing this round
      // forever with nothing in it.
      OrderService.instance.removeOrders([round.billId]);
    } else {
      // Mirror onto the live order document so the Kitchen Display System
      // (reads OrderService.instance.orders, a separate `orders`
      // collection) shows the exact same items/total the guest and other
      // staff now see.
      final newAmount = items.fold<double>(0.0, (s, c) => s + c.total);
      OrderService.instance.updateItems(round.billId, items, newAmount);
    }
  }

  /// Adjusts the quantity of an item that's already been marked Served
  /// (e.g. correcting what was actually delivered). Purely a `tables`-side
  /// correction — the item has already left the kitchen, so there's no
  /// `orders` document left tracking it individually; it only affects the
  /// running total and history the guest and staff see from here on.
  void updateServedItemQty(String tableId, int itemIndex, int delta) {
    final t = byId(tableId);
    if (itemIndex < 0 || itemIndex >= t.servedItems.length) return;
    final items = List<CartItem>.from(t.servedItems);
    items[itemIndex].quantity += delta;
    if (items[itemIndex].quantity <= 0) items.removeAt(itemIndex);
    _replaceServedItems(t, items);
  }

  /// Removes a served item entirely (e.g. it was rung in by mistake).
  void removeServedItem(String tableId, int itemIndex) {
    final t = byId(tableId);
    if (itemIndex < 0 || itemIndex >= t.servedItems.length) return;
    final items = List<CartItem>.from(t.servedItems)..removeAt(itemIndex);
    _replaceServedItems(t, items);
  }

  /// Adds an item directly to the served history without sending it
  /// through the kitchen (e.g. staff forgot to ring something in that was
  /// already brought to the table).
  void addServedItem(String tableId, MenuItem item,
      {String notes = '', int quantity = 1}) {
    final t = byId(tableId);
    final items = CartItem.merge(t.servedItems,
        [CartItem(item: item, notes: notes, quantity: quantity)]);
    _replaceServedItems(t, items);
  }

  void _replaceServedItems(RestaurantTable t, List<CartItem> items) {
    t.servedItems = items;
    if (items.isEmpty && t.cart.isEmpty && t.activeRounds.isEmpty) {
      _resetTable(t);
    } else {
      _update(t);
    }
  }

  // ── Kitchen workflow ──────────────────────────────────────────────────
  /// Finds the table currently holding an active round with [billId], and
  /// that round itself. Every action below (start/ready/served) targets a
  /// specific round, not a whole table, which is what lets several rounds
  /// for the same table progress independently.
  RestaurantTable _tableForRound(String billId) => tables.value.firstWhere(
        (t) => t.activeRounds.any((r) => r.billId == billId),
      );

  KitchenRound _round(RestaurantTable t, String billId) =>
      t.activeRounds.firstWhere((r) => r.billId == billId);

  /// Sends whatever is currently in [RestaurantTable.cart] to the kitchen
  /// as a brand-new, independent round. Unlike a single-status-per-table
  /// design, this never touches a round that's already in progress — if
  /// an earlier round is still "Preparing" or "Ready" when the customer
  /// orders more, that round keeps cooking untouched while the new items
  /// show up as their own fresh card in the Kitchen Display System's "New"
  /// tab. Returns the new round's billId, or null if the cart was empty.
  String? sendToKitchen(String tableId) {
    final t = byId(tableId);
    if (t.cart.isEmpty) return null;
    final newItemCount = t.cart.fold<int>(0, (s, c) => s + c.quantity);
    // A fresh order document per round — never reused — so the QR
    // customer's Order Status screen and the Kitchen Display System are
    // always looking at exactly this round's items.
    final billId = OrderService.instance.createKitchenOrder(t);
    final round = KitchenRound(
      billId: billId,
      items: List<CartItem>.from(t.cart),
      status: KitchenStatus.newOrder,
      statusAt: DateTime.now(),
    );
    t.activeRounds = [...t.activeRounds, round];
    // Remember every round's billId for this dining session so the final
    // bill can clean them up once the guest actually pays (see
    // generateBill) instead of leaving each round stuck as "Pending" in
    // Order History forever.
    t.roundOrderIds.add(billId);
    // The round's items now live in activeRounds, so clear the pending
    // cart — this is what stops a *future* addItem() call from ever
    // mixing new items into a round the kitchen has already seen.
    t.cart = [];
    t.status = TableStatus.preparing;
    t.kitchenSentAt = DateTime.now();
    // Legacy mirror — see the field doc on RestaurantTable.kitchenStatus.
    t.kitchenStatus = KitchenStatus.newOrder;
    t.kitchenStatusAt = round.statusAt;
    t.currentOrderId = billId;
    _update(t);
    NotificationService.instance.notify(
      icon: Icons.soup_kitchen_outlined,
      color: AppColors.amber,
      title: 'New Kitchen Order — ${t.name}',
      sub: '$newItemCount item(s) sent to kitchen',
    );
    return billId;
  }

  /// Keeps [RestaurantTable.kitchenStatus]/[kitchenStatusAt] (the legacy
  /// summary mirror) pointing at a sensible round after [billId]'s round
  /// changes — only if it was already tracking that exact round.
  void _refreshLegacyMirror(RestaurantTable t, String billId,
      {KitchenRound? updatedRound}) {
    if (t.currentOrderId != billId) return;
    if (updatedRound != null) {
      t.kitchenStatus = updatedRound.status;
      t.kitchenStatusAt = updatedRound.statusAt;
    } else if (t.activeRounds.isNotEmpty) {
      // The tracked round just finished — hand the mirror off to whatever
      // other round is still active, oldest first.
      final next = t.activeRounds.first;
      t.currentOrderId = next.billId;
      t.kitchenStatus = next.status;
      t.kitchenStatusAt = next.statusAt;
    } else {
      t.currentOrderId = null;
      t.kitchenStatus = KitchenStatus.served;
      t.kitchenStatusAt = DateTime.now();
    }
  }

  /// Kitchen presses "Start" on a specific round's New card.
  void startCooking(String billId) {
    final t = _tableForRound(billId);
    final round = _round(t, billId);
    round.status = KitchenStatus.preparing;
    round.statusAt = DateTime.now();
    t.status = TableStatus.preparing;
    _refreshLegacyMirror(t, billId, updatedRound: round);
    _update(t);
    OrderService.instance.updateKitchenStatus(billId, KitchenStatus.preparing);
  }

  /// Kitchen presses "Ready" once a specific round's food is plated.
  void markReady(String billId) {
    final t = _tableForRound(billId);
    final round = _round(t, billId);
    round.status = KitchenStatus.ready;
    round.statusAt = DateTime.now();
    _refreshLegacyMirror(t, billId, updatedRound: round);
    _update(t);
    OrderService.instance.updateKitchenStatus(billId, KitchenStatus.ready);
    NotificationService.instance.notify(
      icon: Icons.notifications_active_outlined,
      color: AppColors.primaryOrange,
      title: 'Order Ready — ${t.name}',
      sub: 'Waiting to be served',
    );
  }

  void markPreparing(String tableId) {
    final t = byId(tableId);
    t.status = TableStatus.preparing;
    _update(t);
  }

  /// Waiter/kitchen presses "Served" on a specific round — folds just that
  /// round's items into the table's permanent `servedItems` history (so
  /// they're billed exactly once and never resurface in the kitchen) and
  /// removes it from `activeRounds`. Any other round still in progress for
  /// this table (say, a newer "New" round sent while this one was
  /// cooking) is left completely untouched with its own status/card.
  void markServed(String billId) {
    final t = _tableForRound(billId);
    final round = _round(t, billId);
    t.servedItems = CartItem.merge(t.servedItems, round.items);
    t.lastServedItems = round.items.map((c) => c.copyWith()).toList();
    t.activeRounds = t.activeRounds.where((r) => r.billId != billId).toList();
    // Only fall back to "Occupied" once nothing else is left cooking or
    // pending for this table.
    if (t.activeRounds.isEmpty && t.cart.isEmpty) {
      t.status = TableStatus.occupied;
    }
    _refreshLegacyMirror(t, billId);
    _update(t);
    OrderService.instance.updateKitchenStatus(billId, KitchenStatus.served);
    NotificationService.instance.notify(
      icon: Icons.check_circle_outline,
      color: AppColors.accentGreen,
      title: 'Order Served — ${t.name}',
      sub: 'Food has been served',
    );
  }

  /// Removes a fully-served round off the kitchen board (Served tab) once
  /// staff have acknowledged it. Does not affect the table's dining status
  /// or its already-merged `servedItems` billing history — the round's
  /// order document is only flagged, never deleted (see
  /// [OrderService.acknowledgeOrder]).
  void clearKitchen(String billId) {
    OrderService.instance.acknowledgeOrder(billId);
  }

  void requestBill(String tableId) {
    final t = byId(tableId);
    t.status = TableStatus.billRequested;
    _update(t);
    NotificationService.instance.notify(
      icon: Icons.receipt_long_outlined,
      color: AppColors.primaryBlue,
      title: 'Bill Requested — ${t.name}',
      sub: '₹${t.grandTotal.toStringAsFixed(0)} due',
      category: AppNotificationCategory.billRequested,
    );
  }

  /// Staff taps "Back to Dining" to undo an accidental/premature bill
  /// request — just reverts the table's status, with no effect on kitchen
  /// rounds (previously this reused [markServed] purely for its status
  /// side-effect, which doesn't fit now that markServed operates on a
  /// specific round's billId).
  void backToDining(String tableId) {
    final t = byId(tableId);
    if (t.status != TableStatus.billRequested) return;
    t.status = TableStatus.occupied;
    _update(t);
  }

  /// Customer taps "Call Waiter" from the QR menu — raises a staff
  /// notification without changing the table's billing status.
  void callWaiter(String tableId) {
    final t = byId(tableId);
    NotificationService.instance.notify(
      icon: Icons.front_hand_outlined,
      color: AppColors.primaryBlue,
      title: 'Waiter Called — ${t.name}',
      sub: 'Customer needs assistance',
      category: AppNotificationCategory.waiterCall,
    );
  }

  // ── Transfer & merge ──────────────────────────────────────────────────
  void transferTable(String fromId, String toId) {
    final from = byId(fromId);
    final to = byId(toId);
    if (to.status != TableStatus.empty) return; // target must be free
    to.cart = List.from(from.cart);
    to.servedItems = List.from(from.servedItems);
    // Carry over any rounds still active in the kitchen too, so a table
    // transfer never silently drops an in-flight order.
    to.activeRounds = List.from(from.activeRounds);
    to.roundOrderIds = List.from(from.roundOrderIds);
    to.kitchenStatus = from.kitchenStatus;
    to.kitchenStatusAt = from.kitchenStatusAt;
    to.currentOrderId = from.currentOrderId;
    to.status = from.status;
    to.customerName = from.customerName;
    to.customerType = from.customerType;
    to.openedAt = from.openedAt;
    to.kitchenSentAt = from.kitchenSentAt;
    _resetTable(from);
    _update(to);
  }

  void mergeTables(String intoId, String otherId) {
    final into = byId(intoId);
    final other = byId(otherId);
    if (other.cart.isNotEmpty) {
      into.cart.addAll(other.cart);
    }
    if (other.servedItems.isNotEmpty) {
      into.servedItems = CartItem.merge(into.servedItems, other.servedItems);
    }
    if (other.activeRounds.isNotEmpty) {
      // Both tables' in-flight rounds keep progressing independently —
      // they just now both show up under the merged table.
      into.activeRounds = [...into.activeRounds, ...other.activeRounds];
      into.roundOrderIds = [...into.roundOrderIds, ...other.roundOrderIds];
      into.currentOrderId ??= other.currentOrderId;
      into.kitchenStatus ??= other.kitchenStatus;
      into.kitchenStatusAt ??= other.kitchenStatusAt;
    }
    into.mergedWithLabel = (into.mergedWithLabel == null)
        ? other.name
        : '${into.mergedWithLabel} + ${other.name}';
    if (into.status == TableStatus.empty) into.status = TableStatus.ordered;
    _resetTable(other);
    _update(into);
  }

  // ── Billing ────────────────────────────────────────────────────────────
  /// Generates the final [Order], pushes it to [OrderService] history, and
  /// frees the table. Returns the order so the caller can show/print it.
  ///
  /// The bill is built from [RestaurantTable.allItems] — every item served
  /// across every round this dining session, plus anything still sitting
  /// unsent in the cart — consolidated into single lines per item+notes so
  /// nothing is duplicated and quantities/prices are correct even after
  /// several rounds of "customer adds more items".
  Order generateBill(String tableId, {String? paymentMethod}) {
    final t = byId(tableId);
    final order = Order(
      billId: OrderService.instance.nextBillId,
      timestamp: DateTime.now(),
      tableNo: t.mergedWithLabel == null
          ? t.name
          : '${t.name} (${t.mergedWithLabel})',
      amount: t.grandTotal,
      status: OrderStatus.paid,
      items: List.from(t.allItems),
      customerType: t.customerType,
      paymentMethod: paymentMethod ?? t.paymentMethod,
    );
    OrderService.instance.addOrder(order);
    // The guest has now paid in full for this consolidated bill, so the
    // individual per-round "Pending" tracking orders it was built from are
    // no longer needed — remove them so Order History shows only the one
    // final "Paid" entry instead of the paid bill sitting alongside every
    // round it was made of, still marked Pending.
    OrderService.instance.removeOrders(t.roundOrderIds);
    _resetTable(t, pendingFeedback: true);
    return order;
  }

  void _resetTable(RestaurantTable t, {bool pendingFeedback = false}) {
    t.status = TableStatus.empty;
    t.cart = [];
    t.activeRounds = [];
    t.servedItems = [];
    t.lastServedItems = [];
    t.customerName = '';
    t.customerType = 'Walk-in';
    t.openedAt = null;
    t.kitchenSentAt = null;
    t.kitchenStatus = null;
    t.kitchenStatusAt = null;
    t.mergedWithLabel = null;
    t.waiterName = null;
    t.currentOrderId = null;
    t.roundOrderIds = [];
    t.pendingFeedback = pendingFeedback;
    _update(t);
  }

  /// Frees the table without generating an [Order] — used after a Split
  /// Bill has already pushed one Order per share to [OrderService], so the
  /// table just needs to be reset to Empty.
  void closeTableAfterSplit(String tableId) {
    final t = byId(tableId);
    // Same cleanup as generateBill: the split-bill shares already cover
    // every item, so the per-round "Pending" tracking orders they were
    // built from should no longer linger in Order History.
    OrderService.instance.removeOrders(t.roundOrderIds);
    _resetTable(t, pendingFeedback: true);
  }

  /// Called once the guest has submitted (or skipped) the post-bill rating
  /// prompt, so the table stops showing it and is fully ready for the
  /// next seating.
  void clearPendingFeedback(String tableId) {
    final t = byId(tableId);
    if (!t.pendingFeedback) return;
    t.pendingFeedback = false;
    _update(t);
  }

  /// Assigns (or reassigns) the staff member responsible for serving a
  /// table. Used by the Waiter App so each waiter can see only the tables
  /// they're working.
  void assignWaiter(String tableId, String? waiterName) {
    final t = byId(tableId);
    t.waiterName = waiterName;
    _update(t);
  }
}
