import '../models/models.dart';
import 'customer_service.dart';

/// Global real-time order store, kept in sync with the `orders` collection
/// in Firestore so Order History, Reports, Dashboard, and Customers all
/// see the same data across every device.
import 'package:cloud_firestore/cloud_firestore.dart' hide Order;
import 'package:flutter/foundation.dart';

class OrderService {
  OrderService._() {
    _listen();
  }
  static final OrderService instance = OrderService._();

  final ValueNotifier<List<Order>> orders = ValueNotifier<List<Order>>([]);

  final CollectionReference<Map<String, dynamic>> _col =
      FirebaseFirestore.instance.collection('orders');

  int _billCounter = 0;
  bool _counterInitialized = false;

  void _listen() {
    _col.orderBy('timestamp', descending: true).snapshots().listen((snap) {
      final list = snap.docs.map((d) => Order.fromMap(d.data())).toList();
      orders.value = list;
      if (!_counterInitialized) {
        // Seed the local bill counter from existing history so new bill
        // IDs continue the same sequence instead of restarting at 1.
        _counterInitialized = true;
        _billCounter = list.length;
      }
    }, onError: (_) {
      // Offline — keep whatever's already cached locally.
    });
  }

  String get nextBillId =>
      'BILL-${(_billCounter + 1).toString().padLeft(3, '0')}';

  /// Add a completed order and notify all listeners. Also keeps the
  /// `customers` collection (Customers page) in sync automatically — every
  /// order, regardless of where it was placed from (QR Menu, Waiter App,
  /// Cashier, or Table Order), creates or updates the matching customer
  /// record so nothing has to remember to do this separately.
  void addOrder(Order order) {
    _billCounter++;
    // Optimistic local update so the UI reflects the new order instantly,
    // even before the Firestore round trip completes.
    orders.value = [order, ...orders.value];
    _col.doc(order.billId).set(order.toMap()).catchError((_) {
      // Firestore's offline cache will retry the write automatically.
    });

    if (order.status == OrderStatus.paid) {
      CustomerService.instance.upsertCustomer(
        Customer(
          name: order.customerName,
          phone: order.customerPhone,
          totalSpent: order.amount,
          loyaltyPoints: (order.amount / 100).floor(),
          visits: 1,
        ),
      );
    }
  }

  /// Removes one or more per-round kitchen-tracking orders (see
  /// [createKitchenOrder]) once they've been superseded by a single
  /// consolidated bill from [TableService.generateBill] or a split bill.
  /// Without this, every round a table sent to the kitchen stayed in Order
  /// History forever as its own separate "Pending" entry, even after the
  /// whole table was paid in full.
  void removeOrders(Iterable<String> billIds) {
    final idSet = billIds.toSet();
    if (idSet.isEmpty) return;
    orders.value =
        orders.value.where((o) => !idSet.contains(o.billId)).toList();
    for (final id in idSet) {
      _col.doc(id).delete().catchError((_) {});
    }
  }

  /// Updates the item list and total for an existing order document —
  /// called by [TableService] when staff add/remove/adjust an item that's
  /// still in an active kitchen round, so the Kitchen Display System (which
  /// renders straight from this `orders` collection) shows the exact same
  /// items as the table record and the guest's live tracker.
  void updateItems(String billId, List<CartItem> items, double amount) {
    orders.value = orders.value.map((o) {
      if (o.billId == billId) {
        return Order(
          billId: o.billId,
          timestamp: o.timestamp,
          tableNo: o.tableNo,
          amount: amount,
          status: o.status,
          items: items,
          customerType: o.customerType,
          paymentMethod: o.paymentMethod,
          customerName: o.customerName,
          customerPhone: o.customerPhone,
          splitLabel: o.splitLabel,
          kitchenStatus: o.kitchenStatus,
          kitchenStatusAt: o.kitchenStatusAt,
          acknowledged: o.acknowledged,
        );
      }
      return o;
    }).toList();
    _col.doc(billId).update({
      'items': items.map((c) => c.toMap()).toList(),
      'amount': amount,
    }).catchError((_) {});
  }

  /// Update an existing order's status.
  void updateStatus(String billId, OrderStatus status) {
    orders.value = orders.value.map((o) {
      if (o.billId == billId) {
        return Order(
          billId: o.billId,
          timestamp: o.timestamp,
          tableNo: o.tableNo,
          amount: o.amount,
          status: status,
          items: o.items,
          customerType: o.customerType,
          paymentMethod: o.paymentMethod,
          customerName: o.customerName,
          customerPhone: o.customerPhone,
          splitLabel: o.splitLabel,
          kitchenStatus: o.kitchenStatus,
          kitchenStatusAt: o.kitchenStatusAt,
          acknowledged: o.acknowledged,
        );
      }
      return o;
    }).toList();
    _col.doc(billId).update({'status': status.name}).catchError((_) {});
  }

  /// Creates a fresh live order document each time a round is sent to the
  /// kitchen. This is always called with a clean [table.cart] (only items
  /// from the current, not-yet-served round), so the KDS document — and
  /// therefore the QR customer's Order Status screen — always shows exactly
  /// the new items, never a repeat of anything already served.
  /// Returns the new billId.
  String createKitchenOrder(RestaurantTable table) {
    final billId = nextBillId;
    _billCounter++;
    // Amount for this kitchen-round document is only the new items (cart);
    // the consolidated full-session total is calculated by generateBill()
    // from allItems when the customer actually pays.
    final roundAmount = table.cart.fold<double>(0.0, (s, c) => s + c.total);
    final order = Order(
      billId: billId,
      timestamp: DateTime.now(),
      tableNo: table.name,
      amount: roundAmount,
      status: OrderStatus.pending,
      items: List<CartItem>.from(table.cart),
      customerType: table.customerType,
      paymentMethod: table.paymentMethod,
      customerName: table.customerName,
      kitchenStatus: KitchenStatus.newOrder,
      kitchenStatusAt: DateTime.now(),
    );
    orders.value = [order, ...orders.value];
    _col.doc(billId).set(order.toMap()).catchError((_) {});
    return billId;
  }

  /// Updates just the kitchen-progress stage on an existing order document
  /// — called by the Kitchen Display System (via TableService) whenever
  /// staff move an order through New -> Preparing -> Ready -> Served.
  void updateKitchenStatus(String billId, KitchenStatus status) {
    final now = DateTime.now();
    orders.value = orders.value.map((o) {
      if (o.billId == billId) {
        return Order(
          billId: o.billId,
          timestamp: o.timestamp,
          tableNo: o.tableNo,
          amount: o.amount,
          status: o.status,
          items: o.items,
          customerType: o.customerType,
          paymentMethod: o.paymentMethod,
          customerName: o.customerName,
          customerPhone: o.customerPhone,
          splitLabel: o.splitLabel,
          kitchenStatus: status,
          kitchenStatusAt: now,
          acknowledged: o.acknowledged,
        );
      }
      return o;
    }).toList();
    _col.doc(billId).update({
      'kitchenStatus': status.name,
      'kitchenStatusAt': Timestamp.fromDate(now),
    }).catchError((_) {});
  }

  /// Hides a Served round from the Kitchen Display System's "Served" tab
  /// once staff tap "Clear" — the document itself stays put (still needed
  /// by the guest's Order Status screen and by final-bill consolidation).
  void acknowledgeOrder(String billId) {
    orders.value = orders.value.map((o) {
      if (o.billId == billId) {
        return Order(
          billId: o.billId,
          timestamp: o.timestamp,
          tableNo: o.tableNo,
          amount: o.amount,
          status: o.status,
          items: o.items,
          customerType: o.customerType,
          paymentMethod: o.paymentMethod,
          customerName: o.customerName,
          customerPhone: o.customerPhone,
          splitLabel: o.splitLabel,
          kitchenStatus: o.kitchenStatus,
          kitchenStatusAt: o.kitchenStatusAt,
          acknowledged: true,
        );
      }
      return o;
    }).toList();
    _col.doc(billId).update({'acknowledged': true}).catchError((_) {});
  }

  /// Real-time stream of a single order document — used by the QR customer
  /// Order Status screen via StreamBuilder so it updates instantly whenever
  /// the kitchen changes the order's status, with no manual refresh.
  Stream<Order?> watchOrder(String billId) {
    return _col.doc(billId).snapshots().map(
          (snap) => snap.exists ? Order.fromMap(snap.data()!) : null,
        );
  }

  double get totalRevenue => orders.value
      .where((o) => o.status == OrderStatus.paid)
      .fold(0.0, (s, o) => s + o.amount);

  /// All orders placed by a given customer, most recent first.
  List<Order> ordersForPhone(String phone) => orders.value
      .where((o) => o.customerPhone.isNotEmpty && o.customerPhone == phone)
      .toList();
}
