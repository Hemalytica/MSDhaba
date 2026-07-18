import 'package:cloud_firestore/cloud_firestore.dart' hide Order;

// ─── Menu Item Model ───────────────────────────────────────────────────────
class MenuItem {
  final String id;
  final String name;
  final double price;
  final String category;
  final String emoji;
  final String description;
  final double rating;
  bool isAvailable;
  // true = vegetarian, false = non-vegetarian. Drives the veg/non-veg
  // filter and dot indicator across Menu Management, Create Bill and the
  // QR customer menu.
  bool isVeg;
  // Base64-encoded JPEG photo of the dish, picked in Menu Management.
  // Null/empty means no photo has been set yet — every screen falls back
  // to showing [emoji] in that case, so this is fully optional and never
  // breaks existing items.
  final String? imageBase64;

  MenuItem({
    required this.id,
    required this.name,
    required this.price,
    required this.category,
    required this.emoji,
    this.description = '',
    this.rating = 4.5,
    this.isAvailable = true,
    this.isVeg = true,
    this.imageBase64,
  });
}

// ─── Cart Item Model ────────────────────────────────────────────────────────
class CartItem {
  final MenuItem item;
  int quantity;
  String notes; // e.g. "Extra Gravy", "Less Spice"

  CartItem({required this.item, this.quantity = 1, this.notes = ''});

  double get total => item.price * quantity;

  CartItem copyWith({int? quantity, String? notes}) => CartItem(
        item: item,
        quantity: quantity ?? this.quantity,
        notes: notes ?? this.notes,
      );

  /// Cart items only persist a reference to the menu item (its id) plus the
  /// quantity/notes — the item's details are resolved back from
  /// [SampleData.menuItems] when reading from Firestore, since the menu
  /// itself isn't cloud-synced yet.
  Map<String, dynamic> toMap() => {
        'itemId': item.id,
        'quantity': quantity,
        'notes': notes,
      };

  /// Merges [additions] into [base], combining quantities for any line that
  /// matches on the same menu item id + notes, and appending any genuinely
  /// new line. Used to fold newly-served kitchen items into a table's
  /// already-served history without ever duplicating a line.
  static List<CartItem> merge(List<CartItem> base, List<CartItem> additions) {
    final result = base.map((c) => c.copyWith()).toList();
    for (final add in additions) {
      final idx = result.indexWhere(
        (c) => c.item.id == add.item.id && c.notes == add.notes,
      );
      if (idx >= 0) {
        result[idx].quantity += add.quantity;
      } else {
        result.add(add.copyWith());
      }
    }
    return result;
  }

  factory CartItem.fromMap(Map<String, dynamic> map) {
    final itemId = map['itemId'] as String? ?? '';
    // MenuService.init() runs before runApp, so SampleData.menuItems is
    // already populated with persisted data by the time this is called.
    final menuItem = SampleData.menuItems.firstWhere(
      (m) => m.id == itemId,
      orElse: () => MenuItem(
        id: itemId,
        name: 'Unknown Item',
        price: 0,
        category: 'Other',
        emoji: '❓',
      ),
    );
    return CartItem(
      item: menuItem,
      quantity: (map['quantity'] as num?)?.toInt() ?? 1,
      notes: map['notes'] as String? ?? '',
    );
  }
}

// ─── Order Model ────────────────────────────────────────────────────────────
enum OrderStatus { paid, pending, cancelled }

class Order {
  final String billId;
  final DateTime timestamp;
  final String tableNo;
  final double amount;
  final OrderStatus status;
  final List<CartItem> items;
  final String customerType;
  final String paymentMethod;
  final String customerName;
  final String customerPhone;

  /// e.g. "Split 1/3" — set when this order is one share of a split bill.
  /// Empty string for normal, non-split bills.
  final String splitLabel;

  /// Live kitchen-preparation stage (New -> Preparing -> Ready -> Served).
  /// Null until the order has been sent to the kitchen. Kept on this same
  /// `orders` document/field so the QR customer Order Status screen and the
  /// Kitchen Display System always read/write the single source of truth —
  /// no separate "order status" collection is created.
  final KitchenStatus? kitchenStatus;

  /// Timestamp of the last [kitchenStatus] change on *this* round — drives
  /// the KDS card's elapsed-time chip. Separate from [timestamp] (when the
  /// round was created) so "time spent in the current stage" is accurate.
  final DateTime? kitchenStatusAt;

  /// True once staff have tapped "Clear" on this round's Served card in
  /// the Kitchen Display System. Doesn't delete the document (still needed
  /// for the guest's Order Status screen and final-bill consolidation) —
  /// just hides it from the KDS "Served" tab.
  final bool acknowledged;

  Order({
    required this.billId,
    required this.timestamp,
    required this.tableNo,
    required this.amount,
    required this.status,
    required this.items,
    this.customerType = 'Walk-in',
    this.paymentMethod = 'Cash',
    this.customerName = '',
    this.customerPhone = '',
    this.splitLabel = '',
    this.kitchenStatus,
    this.kitchenStatusAt,
    this.acknowledged = false,
  });

  Map<String, dynamic> toMap() => {
        'billId': billId,
        'timestamp': Timestamp.fromDate(timestamp),
        'tableNo': tableNo,
        'amount': amount,
        'status': status.name,
        'items': items.map((c) => c.toMap()).toList(),
        'customerType': customerType,
        'paymentMethod': paymentMethod,
        'customerName': customerName,
        'customerPhone': customerPhone,
        'splitLabel': splitLabel,
        'kitchenStatus': kitchenStatus?.name,
        'kitchenStatusAt': kitchenStatusAt == null
            ? null
            : Timestamp.fromDate(kitchenStatusAt!),
        'acknowledged': acknowledged,
      };

  factory Order.fromMap(Map<String, dynamic> map) => Order(
        billId: map['billId'] as String,
        timestamp: (map['timestamp'] as Timestamp).toDate(),
        tableNo: map['tableNo'] as String? ?? '',
        amount: (map['amount'] as num?)?.toDouble() ?? 0,
        status: OrderStatus.values.firstWhere(
          (s) => s.name == map['status'],
          orElse: () => OrderStatus.pending,
        ),
        items: ((map['items'] as List?) ?? [])
            .map((m) => CartItem.fromMap(Map<String, dynamic>.from(m)))
            .toList(),
        customerType: map['customerType'] as String? ?? 'Walk-in',
        paymentMethod: map['paymentMethod'] as String? ?? 'Cash',
        customerName: map['customerName'] as String? ?? '',
        customerPhone: map['customerPhone'] as String? ?? '',
        splitLabel: map['splitLabel'] as String? ?? '',
        kitchenStatus: map['kitchenStatus'] == null
            ? null
            : KitchenStatus.values.firstWhere(
                (s) => s.name == map['kitchenStatus'],
                orElse: () => KitchenStatus.newOrder,
              ),
        kitchenStatusAt: (map['kitchenStatusAt'] as Timestamp?)?.toDate(),
        acknowledged: map['acknowledged'] as bool? ?? false,
      );
}

// ─── Inventory Item Model ───────────────────────────────────────────────────
class InventoryItem {
  final String id;
  final String name;
  final double available;
  final double minimum;
  final String unit;

  InventoryItem({
    String? id,
    required this.name,
    required this.available,
    required this.minimum,
    required this.unit,
  }) : id = id ?? DateTime.now().millisecondsSinceEpoch.toString();

  bool get isLowStock => available <= minimum;

  InventoryItem copyWith({
    double? available,
    double? minimum,
    String? unit,
    String? name,
  }) =>
      InventoryItem(
        id: id,
        name: name ?? this.name,
        available: available ?? this.available,
        minimum: minimum ?? this.minimum,
        unit: unit ?? this.unit,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'available': available,
        'minimum': minimum,
        'unit': unit,
      };

  factory InventoryItem.fromJson(Map<String, dynamic> json) => InventoryItem(
        // Older cached/seed data (saved before Firestore sync was added)
        // has no 'id' — fall back to a name-derived key so those rows keep
        // a stable identity across loads instead of getting a fresh
        // (and therefore duplicate-prone) id every time.
        id: json['id'] as String? ??
            'legacy_${(json['name'] as String? ?? 'item').toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '_')}',
        name: json['name'] as String,
        available: (json['available'] as num).toDouble(),
        minimum: (json['minimum'] as num).toDouble(),
        unit: json['unit'] as String,
      );
}

// ─── Customer Model ─────────────────────────────────────────────────────────
class Customer {
  final String name;
  final String phone;
  final double totalSpent;
  final int loyaltyPoints;
  final int visits;

  Customer({
    required this.name,
    required this.phone,
    required this.totalSpent,
    required this.loyaltyPoints,
    required this.visits,
  });

  Map<String, dynamic> toMap() => {
        'name': name,
        'phone': phone,
        'totalSpent': totalSpent,
        'loyaltyPoints': loyaltyPoints,
        'visits': visits,
      };

  factory Customer.fromMap(Map<String, dynamic> map) => Customer(
        name: map['name'] as String? ?? 'Walk-in Guest',
        phone: map['phone'] as String? ?? '',
        totalSpent: (map['totalSpent'] as num?)?.toDouble() ?? 0,
        loyaltyPoints: (map['loyaltyPoints'] as num?)?.toInt() ?? 0,
        visits: (map['visits'] as num?)?.toInt() ?? 0,
      );
}

// ─── Feedback Model ──────────────────────────────────────────────────────
class CustomerFeedback {
  final String id;
  final int rating; // 1-5 stars
  final String comment;
  final String tableId;
  final String tableName;
  final String customerName;
  final DateTime timestamp;

  CustomerFeedback({
    required this.id,
    required this.rating,
    required this.tableId,
    required this.tableName,
    required this.timestamp,
    this.comment = '',
    this.customerName = '',
  });

  Map<String, dynamic> toMap() => {
        'id': id,
        'rating': rating,
        'comment': comment,
        'tableId': tableId,
        'tableName': tableName,
        'customerName': customerName,
        'timestamp': Timestamp.fromDate(timestamp),
      };

  factory CustomerFeedback.fromMap(Map<String, dynamic> map) =>
      CustomerFeedback(
        id: map['id'] as String,
        rating: (map['rating'] as num?)?.toInt() ?? 5,
        comment: map['comment'] as String? ?? '',
        tableId: map['tableId'] as String? ?? '',
        tableName: map['tableName'] as String? ?? '',
        customerName: map['customerName'] as String? ?? '',
        timestamp: (map['timestamp'] as Timestamp).toDate(),
      );
}

// ─── Kitchen Status ─────────────────────────────────────────────────────────
// Tracks an order's progress through the kitchen, independent of the
// table's dining status (a table can be "Occupied" while the kitchen
// has already served the food).
enum KitchenStatus { newOrder, preparing, ready, served }

// ─── Table Status ───────────────────────────────────────────────────────────
// empty           = Green  -> no active order
// ordered         = Yellow -> items added, sent to kitchen
// preparing       = Orange -> kitchen is cooking
// occupied        = Red    -> food served, guests dining
// billRequested   = Blue   -> guest asked for the bill
enum TableStatus { empty, ordered, preparing, occupied, billRequested }

// ─── Kitchen Round ───────────────────────────────────────────────────────
/// One round sent to the kitchen: a snapshot of the items in that round,
/// its own live status, and when that status last changed. A table can
/// have multiple of these in [RestaurantTable.activeRounds] at once — e.g.
/// an earlier round still "Preparing" while a newly-placed order sits in
/// this table's list as a fresh "New" round — each shown as its own card
/// on the Kitchen Display System and progressed independently.
class KitchenRound {
  final String billId;
  final List<CartItem> items;
  KitchenStatus status;
  DateTime statusAt;

  KitchenRound({
    required this.billId,
    required this.items,
    required this.status,
    required this.statusAt,
  });

  Map<String, dynamic> toMap() => {
        'billId': billId,
        'items': items.map((c) => c.toMap()).toList(),
        'status': status.name,
        'statusAt': Timestamp.fromDate(statusAt),
      };

  factory KitchenRound.fromMap(Map<String, dynamic> map) => KitchenRound(
        billId: map['billId'] as String,
        items: ((map['items'] as List?) ?? [])
            .map((m) => CartItem.fromMap(Map<String, dynamic>.from(m)))
            .toList(),
        status: KitchenStatus.values.firstWhere(
          (s) => s.name == map['status'],
          orElse: () => KitchenStatus.newOrder,
        ),
        statusAt: (map['statusAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
      );
}

// ─── Restaurant Table Model ─────────────────────────────────────────────────
class RestaurantTable {
  final String id; // e.g. 'T1'
  final String name; // e.g. 'Table 1'
  final int capacity;
  TableStatus status;
  /// Items the customer/staff has added but not yet sent to the kitchen.
  /// The moment [cart] is sent (see TableService.sendToKitchen), its items
  /// move into a fresh [KitchenRound] in [activeRounds] and this list is
  /// cleared — so [cart] only ever holds items the kitchen hasn't seen
  /// yet, and can never be mixed with a round that's already cooking.
  List<CartItem> cart;
  String customerName;
  String customerType;
  String paymentMethod;
  DateTime? openedAt;
  DateTime? kitchenSentAt;

  /// Legacy single-value mirror of "the round most recently sent to the
  /// kitchen" — kept only for screens (Dashboard summary counts, Waiter
  /// App tab filters, Table Management's "in kitchen" banner, the QR
  /// customer's own order tracker) that just want a quick top-line status
  /// rather than the full multi-round picture. [activeRounds] is the real
  /// source of truth: a table can have several rounds in flight at once,
  /// each with its own independent status, and this mirror only tracks
  /// the newest one.
  KitchenStatus? kitchenStatus;
  DateTime? kitchenStatusAt; // timestamp of the last kitchen status change
  String? mergedWithLabel; // shows e.g. "+ Table 2" when merged
  String? waiterName; // staff member assigned to serve this table

  /// Every kitchen round sent this dining session that hasn't been marked
  /// Served yet. Each entry is independent — the Kitchen Display System
  /// shows one card per entry, so a round already "Preparing"/"Ready"
  /// keeps its own status untouched even while a brand-new round (from
  /// the customer ordering more) sits in this same list as "New".
  List<KitchenRound> activeRounds;

  /// Items from earlier kitchen rounds that have already been marked
  /// "Served" this dining session. Kept separate from [cart] so that once
  /// an item is served it never reappears in the Kitchen Display System's
  /// "New" tab and is never double-counted on the final bill — [cart] only
  /// ever holds items that have *not yet* been served.
  List<CartItem> servedItems;

  /// Read-only snapshot of the most recent round's items, kept only so the
  /// Kitchen Display System's "Served" tab still has something to show
  /// after [cart] is cleared (its items having moved into [servedItems]).
  /// Cleared when staff acknowledge/clear that round from the board.
  List<CartItem> lastServedItems;

  /// billId of this table's active order in the `orders` collection — lets
  /// the Kitchen Display System and the QR customer Order Status screen
  /// both read/write the same order document instead of duplicating data.
  String? currentOrderId;

  /// billId of every per-round kitchen order created this dining session
  /// (one per [sendToKitchen] call — see [currentOrderId]). These are
  /// working/tracking documents only; once the guest actually pays,
  /// [TableService.generateBill] removes them so Order History shows a
  /// single consolidated "Paid" bill instead of the round(s) lingering
  /// behind forever as "Pending".
  List<String> roundOrderIds;

  /// Set to true the moment staff generate the final bill for this table
  /// (payment complete, session over) so the guest's QR menu screen can
  /// show a "Rate your visit" prompt independent of the table's other
  /// fields, which [TableService._resetTable] clears right away so the
  /// table is immediately free for the next seating. Cleared back to
  /// false once the guest submits or skips the rating (see
  /// [TableService.clearPendingFeedback]).
  bool pendingFeedback;

  RestaurantTable({
    required this.id,
    required this.name,
    this.capacity = 4,
    this.status = TableStatus.empty,
    List<CartItem>? cart,
    this.customerName = '',
    this.customerType = 'Walk-in',
    this.paymentMethod = 'Cash',
    this.openedAt,
    this.kitchenSentAt,
    this.kitchenStatus,
    this.kitchenStatusAt,
    this.mergedWithLabel,
    this.waiterName,
    this.currentOrderId,
    List<KitchenRound>? activeRounds,
    List<CartItem>? servedItems,
    List<CartItem>? lastServedItems,
    List<String>? roundOrderIds,
    this.pendingFeedback = false,
  })  : cart = cart ?? [],
        activeRounds = activeRounds ?? [],
        servedItems = servedItems ?? [],
        lastServedItems = lastServedItems ?? [],
        roundOrderIds = roundOrderIds ?? [];

  /// Every item ordered this dining session — already-served items, every
  /// item still sitting in an in-flight kitchen round, plus whatever's
  /// pending and not yet sent — combined into single lines per item+notes
  /// (no duplicate rows even across several concurrent rounds). This is
  /// the list to use anywhere the *whole* order/bill is shown (Order tab,
  /// Split Bill, final bill).
  List<CartItem> get allItems {
    var result = servedItems;
    for (final round in activeRounds) {
      result = CartItem.merge(result, round.items);
    }
    return CartItem.merge(result, cart);
  }

  double get subtotal => allItems.fold(0.0, (s, c) => s + c.total);
  double get grandTotal => subtotal;

  /// Bill total that only counts items actually served — excludes whatever
  /// is still sitting in the kitchen (unserved) for the current round. Use
  /// this for the guest-facing "Bill Total" display; keep using
  /// [grandTotal]/[allItems] for staff-side billing (Request Bill,
  /// generateBill, Split Bill) where the full order — served or not — must
  /// be charged.
  double get servedTotal => servedItems.fold(0.0, (s, c) => s + c.total);
  int get itemCount => allItems.fold(0, (s, c) => s + c.quantity);
  bool get isEmpty => status == TableStatus.empty;

  Map<String, dynamic> toMap() => {
        'id': id,
        'name': name,
        'capacity': capacity,
        'status': status.name,
        'cart': cart.map((c) => c.toMap()).toList(),
        'customerName': customerName,
        'customerType': customerType,
        'paymentMethod': paymentMethod,
        'openedAt': openedAt == null ? null : Timestamp.fromDate(openedAt!),
        'kitchenSentAt':
            kitchenSentAt == null ? null : Timestamp.fromDate(kitchenSentAt!),
        'kitchenStatus': kitchenStatus?.name,
        'kitchenStatusAt': kitchenStatusAt == null
            ? null
            : Timestamp.fromDate(kitchenStatusAt!),
        'mergedWithLabel': mergedWithLabel,
        'waiterName': waiterName,
        'currentOrderId': currentOrderId,
        'activeRounds': activeRounds.map((r) => r.toMap()).toList(),
        'servedItems': servedItems.map((c) => c.toMap()).toList(),
        'lastServedItems': lastServedItems.map((c) => c.toMap()).toList(),
        'roundOrderIds': roundOrderIds,
        'pendingFeedback': pendingFeedback,
      };

  factory RestaurantTable.fromMap(Map<String, dynamic> map) => RestaurantTable(
        id: map['id'] as String,
        name: map['name'] as String? ?? map['id'] as String,
        capacity: (map['capacity'] as num?)?.toInt() ?? 4,
        status: TableStatus.values.firstWhere(
          (s) => s.name == map['status'],
          orElse: () => TableStatus.empty,
        ),
        cart: ((map['cart'] as List?) ?? [])
            .map((m) => CartItem.fromMap(Map<String, dynamic>.from(m)))
            .toList(),
        customerName: map['customerName'] as String? ?? '',
        customerType: map['customerType'] as String? ?? 'Walk-in',
        paymentMethod: map['paymentMethod'] as String? ?? 'Cash',
        openedAt: (map['openedAt'] as Timestamp?)?.toDate(),
        kitchenSentAt: (map['kitchenSentAt'] as Timestamp?)?.toDate(),
        kitchenStatus: map['kitchenStatus'] == null
            ? null
            : KitchenStatus.values.firstWhere(
                (s) => s.name == map['kitchenStatus'],
                orElse: () => KitchenStatus.newOrder,
              ),
        kitchenStatusAt: (map['kitchenStatusAt'] as Timestamp?)?.toDate(),
        mergedWithLabel: map['mergedWithLabel'] as String?,
        waiterName: map['waiterName'] as String?,
        currentOrderId: map['currentOrderId'] as String?,
        activeRounds: ((map['activeRounds'] as List?) ?? [])
            .map((m) => KitchenRound.fromMap(Map<String, dynamic>.from(m)))
            .toList(),
        servedItems: ((map['servedItems'] as List?) ?? [])
            .map((m) => CartItem.fromMap(Map<String, dynamic>.from(m)))
            .toList(),
        lastServedItems: ((map['lastServedItems'] as List?) ?? [])
            .map((m) => CartItem.fromMap(Map<String, dynamic>.from(m)))
            .toList(),
        roundOrderIds: ((map['roundOrderIds'] as List?) ?? [])
            .map((e) => e as String)
            .toList(),
        pendingFeedback: map['pendingFeedback'] as bool? ?? false,
      );
}

// ─── Sample Data ─────────────────────────────────────────────────────────────
class SampleData {
  static List<MenuItem> menuItems = [
    MenuItem(
        id: '1',
        name: 'Cheese Burger',
        price: 12.00,
        category: 'Burgers',
        emoji: '🍔',
        description:
            'Juicy grilled patty, melted cheddar, fresh lettuce and house sauce.',
        rating: 4.6),
    MenuItem(
        id: '2',
        name: 'Margherita Pizza',
        price: 15.00,
        category: 'Pizza',
        emoji: '🍕',
        description:
            'Classic wood-fired pizza with tomato, mozzarella and fresh basil.',
        rating: 4.8),
    MenuItem(
        id: '3',
        name: 'Pasta Alfredo',
        price: 11.00,
        category: 'Pasta',
        emoji: '🍝',
        description: 'Creamy parmesan alfredo sauce tossed with fettuccine.',
        rating: 4.4),
    MenuItem(
        id: '4',
        name: 'Crispy Fries',
        price: 4.50,
        category: 'Sides',
        emoji: '🍟',
        description: 'Golden, crunchy fries seasoned with sea salt.',
        rating: 4.3),
    MenuItem(
        id: '5',
        name: 'Tacos',
        price: 9.00,
        category: 'Mexican',
        emoji: '🌮',
        description:
            'Soft tortillas loaded with spiced filling, salsa and cheese.',
        rating: 4.5),
    MenuItem(
        id: '6',
        name: 'Coke',
        price: 3.00,
        category: 'Drinks',
        emoji: '🥤',
        description: 'Ice-cold classic cola, served chilled.',
        rating: 4.2),
    MenuItem(
        id: '7',
        name: 'Chocolate Lava',
        price: 8.00,
        category: 'Desserts',
        emoji: '🍫',
        description: 'Warm chocolate cake with a molten chocolate center.',
        rating: 4.9),
    MenuItem(
        id: '8',
        name: 'Caesar Salad',
        price: 10.00,
        category: 'Salads',
        emoji: '🥗',
        description: 'Crisp romaine, parmesan, croutons and Caesar dressing.',
        rating: 4.1),
    MenuItem(
        id: '9',
        name: 'Grilled Chicken',
        price: 16.00,
        category: 'Mains',
        emoji: '🍗',
        description: 'Herb-marinated chicken grilled to perfection.',
        rating: 4.7),
    MenuItem(
        id: '10',
        name: 'Iced Coffee',
        price: 5.00,
        category: 'Drinks',
        emoji: '☕',
        description: 'Smooth cold-brew coffee over ice.',
        rating: 4.4),
    MenuItem(
        id: '11',
        name: 'Club Sandwich',
        price: 13.00,
        category: 'Sandwiches',
        emoji: '🥪',
        description:
            'Triple-decker sandwich with chicken, egg, lettuce and tomato.',
        rating: 4.5),
    MenuItem(
        id: '12',
        name: 'Tiramisu',
        price: 7.50,
        category: 'Desserts',
        emoji: '🍰',
        description:
            'Classic Italian dessert with coffee-soaked layers and mascarpone.',
        rating: 4.8),
  ];

  static List<Order> orders = [];

  /// Default inventory used only on first launch (no saved data yet).
  /// Explicit ids (rather than the auto-generated timestamp id) because
  /// these are all constructed in the same list literal — evaluated
  /// essentially simultaneously — so relying on
  /// `DateTime.now().millisecondsSinceEpoch` here risks two items landing
  /// on the same millisecond and colliding on the same Firestore doc id,
  /// silently dropping one of them when the list is first seeded.
  static List<InventoryItem> get defaultInventory => [
        InventoryItem(
            id: 'inv_1',
            name: 'Chicken Breast',
            available: 2.5,
            minimum: 5.0,
            unit: 'kg'),
        InventoryItem(
            id: 'inv_2',
            name: 'Tomatoes',
            available: 8.0,
            minimum: 3.0,
            unit: 'kg'),
        InventoryItem(
            id: 'inv_3',
            name: 'Cheese',
            available: 1.2,
            minimum: 2.0,
            unit: 'kg'),
        InventoryItem(
            id: 'inv_4',
            name: 'Burger Buns',
            available: 20,
            minimum: 30,
            unit: 'pcs'),
        InventoryItem(
            id: 'inv_5',
            name: 'Olive Oil',
            available: 3.0,
            minimum: 1.0,
            unit: 'L'),
        InventoryItem(
            id: 'inv_6',
            name: 'Pasta',
            available: 5.0,
            minimum: 2.0,
            unit: 'kg'),
        InventoryItem(
            id: 'inv_7',
            name: 'Coke Cans',
            available: 12,
            minimum: 24,
            unit: 'pcs'),
        InventoryItem(
            id: 'inv_8',
            name: 'Lettuce',
            available: 4.0,
            minimum: 2.0,
            unit: 'kg'),
      ];

  // Keep for backward compat (non-persistent callers).
  static List<InventoryItem> inventory = [];

  static List<Customer> customers = [];
}
