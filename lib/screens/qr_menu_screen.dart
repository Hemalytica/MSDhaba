import 'dart:convert';
import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../models/models.dart';
import '../services/table_service.dart';
import '../services/feedback_service.dart';
import '../services/recommendation_service.dart';
import '../services/category_service.dart';
import 'order_status_screen.dart';

/// Public, no-login customer ordering screen opened by scanning a table's
/// QR code. Lets a guest browse the menu, build a cart with special
/// instructions, place the order straight to the kitchen, track its
/// live status across multiple rounds, and call a waiter — all without
/// staff involvement.
///
/// Multi-round flow:
///   Round 1: Customer adds items → _placeOrder() → KDS "New" tab shows
///            only those items → Kitchen serves → markServed() moves items
///            to servedItems → customer sees "Served" status.
///   Round N: Customer taps "Order More" (available any time, even while
///            an earlier round is still Preparing/Ready) → adds NEW items
///            only → _placeOrder() → sendToKitchen() creates a FRESH,
///            independent order doc/round for just the new items. The
///            earlier round keeps cooking untouched with its own status;
///            the new round shows up as its own separate "New" card in
///            the KDS with an "+ Add-on" badge → Kitchen serves each round
///            on its own schedule → served items merge into servedItems
///            via CartItem.merge() → Final bill = allItems (every round
///            combined, no duplicates).
class QrMenuScreen extends StatefulWidget {
  final String tableId;
  const QrMenuScreen({super.key, required this.tableId});

  @override
  State<QrMenuScreen> createState() => _QrMenuScreenState();
}

class _QrMenuScreenState extends State<QrMenuScreen> {
  String _selectedCategory = 'All';
  String _searchQuery = '';
  // 'All' | 'Veg' | 'Non-Veg'
  String _selectedDiet = 'All';

  // Items the customer has selected but NOT yet sent to kitchen.
  // Always represents only the current pending round.
  final List<CartItem> _pendingCart = [];

  // true  → show the order-tracking view
  // false → show the menu-browsing view
  bool _justOrdered = false;

  // Tracks how many rounds have been sent so the tracking screen can say
  // "Round 2 of your order" and the KDS banner can show "+ Add-on".
  int _roundsSent = 0;

  // billId of the most recently created kitchen order document, used to
  // open OrderStatusScreen so the customer can watch that specific round.
  String? _currentBillId;

  bool _feedbackSubmitted = false;
  int _feedbackStars = 0;
  final TextEditingController _feedbackController = TextEditingController();

  // Post-bill rating: shown once staff generate/settle the final bill for
  // this table (table.pendingFeedback == true), independent of the
  // in-session feedback card above. Separate state so it doesn't collide
  // with the in-session prompt.
  int _postBillStars = 0;
  final TextEditingController _postBillController = TextEditingController();

  // Tracks whether the guest has already tapped "Request Bill" for the
  // current dining session, so the button can confirm success and can't
  // be spammed. Reset in addItem() server-side (table.status flips back
  // to ordered/occupied) is mirrored here via didChangeDependencies-style
  // checks in the build method — see _requestBill().
  bool _billRequested = false;

  // Owner-managed category list (Menu Management → category icon), kept
  // live here so a category added/removed mid-session shows up without
  // the guest needing to rescan the QR code.
  List<String> get _categories =>
      ['All', ...CategoryService.instance.categories.value];

  final List<String> _instructionPresets = const [
    'Extra Gravy',
    'Less Spice',
    'Extra Spicy',
    'No Onion',
  ];

  List<MenuItem> get _filteredItems => SampleData.menuItems.where((item) {
        final matchCat =
            _selectedCategory == 'All' || item.category == _selectedCategory;
        final matchSearch =
            item.name.toLowerCase().contains(_searchQuery.toLowerCase());
        final matchDiet = _selectedDiet == 'All' ||
            (_selectedDiet == 'Veg' ? item.isVeg : !item.isVeg);
        return matchCat && matchSearch && matchDiet && item.isAvailable;
      }).toList();

  double get _pendingSubtotal => _pendingCart.fold(0.0, (s, c) => s + c.total);
  int get _pendingCount => _pendingCart.fold(0, (s, c) => s + c.quantity);

  // ── Pending cart helpers ──────────────────────────────────────────────

  void _addToPendingCart(MenuItem item, {String notes = ''}) {
    setState(() {
      final idx = _pendingCart
          .indexWhere((c) => c.item.id == item.id && c.notes == notes);
      if (idx >= 0) {
        _pendingCart[idx].quantity++;
      } else {
        _pendingCart.add(CartItem(item: item, notes: notes));
      }
    });
  }

  void _updatePendingQty(int idx, int delta) {
    setState(() {
      _pendingCart[idx].quantity += delta;
      if (_pendingCart[idx].quantity <= 0) _pendingCart.removeAt(idx);
    });
  }

  // ── Place order ───────────────────────────────────────────────────────

  /// Sends the current pending cart to the kitchen as a new round.
  ///
  /// Key guarantee: [TableService.sendToKitchen] always creates a FRESH
  /// order document from [RestaurantTable.cart], which at this point only
  /// contains the newly added items (previous rounds were moved into
  /// [servedItems] by [TableService.markServed]). So the KDS "New" tab
  /// will show exactly the new items — never a replay of what was already
  /// served.
  void _placeOrder() {
    if (_pendingCart.isEmpty) return;

    // A new round means the table's status moves out of billRequested
    // server-side (see TableService.addItem), so the guest can request
    // the bill again once this round is served.
    _billRequested = false;

    // Push each pending line into the table's cart exactly as grouped
    // (one addItem call per unique item+notes line, with the correct qty).
    for (final ci in _pendingCart) {
      // addItem increments by 1 per call, so call it once per unit.
      for (var i = 0; i < ci.quantity; i++) {
        TableService.instance.addItem(widget.tableId, ci.item, notes: ci.notes);
      }
    }

    // sendToKitchen() creates a fresh order doc with only the current
    // cart's items (new items only) as an independent round — any earlier
    // round that's still Preparing/Ready in the kitchen is left untouched
    // and keeps its own status. Returns this new round's billId directly,
    // so we don't need to re-read it off the table afterward.
    final newBillId = TableService.instance.sendToKitchen(widget.tableId);

    setState(() {
      _pendingCart.clear();
      _justOrdered = true;
      _roundsSent++;
      _currentBillId = newBillId;
    });

    // Navigate to the live Order Status screen for this specific round.
    // When the customer pops back (via "Back to Menu"), _justOrdered is
    // still true so they land on the tracking view, not the menu grid.
    if (newBillId != null && mounted) {
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => OrderStatusScreen(
            billId: newBillId,
            tableId: widget.tableId,
          ),
        ),
      );
    }
  }

  // ── UI helpers ────────────────────────────────────────────────────────

  // Whether we've already checked the persisted table state (Firestore)
  // to restore the tracking view once, right after this screen is (re)
  // created. Guards against re-running the restore every time the table
  // updates — after the first check, "Order More" / navigation should be
  // free to change _justOrdered locally without this overriding it again.
  bool _restoredFromServer = false;

  @override
  void initState() {
    super.initState();
    // Rebuild the category chips if the Owner adds/removes a category
    // while this guest's menu is open.
    CategoryService.instance.categories.addListener(_onCategoriesChanged);
    // Restore "My Order" tracking view after an app restart / page
    // refresh. _justOrdered/_roundsSent/_currentBillId are in-memory-only
    // state, so on their own they'd reset and drop the guest back on the
    // menu-browsing view even though their order is still very much alive
    // in Firestore (table.activeRounds / table.servedItems). Since those
    // fields *are* persisted and reloaded via TableService's live
    // listener, use them to reconstruct the tracking view once the first
    // snapshot for this table arrives.
    // Try immediately in case TableService already has this table cached
    // (e.g. we navigated here from elsewhere in the app) — no setState()
    // here since we're still pre-build, so a plain field assignment is
    // picked up by the very first build automatically.
    _tryRestoreFromServer(useSetState: false);
    // Also listen for the case where the very first Firestore snapshot for
    // this table hasn't arrived yet when initState runs — once it does,
    // this fires and (this time, safely post-first-build) calls setState.
    TableService.instance.tables.addListener(_onTablesChangedForRestore);
  }

  void _onTablesChangedForRestore() => _tryRestoreFromServer(useSetState: true);

  void _tryRestoreFromServer({required bool useSetState}) {
    if (_restoredFromServer || !mounted) return;
    final tables = TableService.instance.tables.value;
    final matches = tables.where((t) => t.id == widget.tableId);
    if (matches.isEmpty) return; // no snapshot for this table yet
    final table = matches.first;
    final hasOrderedThisSession =
        table.activeRounds.isNotEmpty || table.servedItems.isNotEmpty;
    if (!hasOrderedThisSession) return;
    _restoredFromServer = true;
    void apply() {
      _justOrdered = true;
      // Best-effort round count so "Round N" labels still make sense
      // after a refresh: every still-cooking round, plus one for the
      // (possibly several, already-merged) served history.
      _roundsSent =
          table.activeRounds.length + (table.servedItems.isNotEmpty ? 1 : 0);
      _currentBillId = table.activeRounds.isNotEmpty
          ? table.activeRounds.last.billId
          : null;
    }

    if (useSetState) {
      setState(apply);
    } else {
      apply();
    }
  }

  void _onCategoriesChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    CategoryService.instance.categories.removeListener(_onCategoriesChanged);
    TableService.instance.tables.removeListener(_onTablesChangedForRestore);
    _feedbackController.dispose();
    _postBillController.dispose();
    super.dispose();
  }

  /// Resets all per-visit local state so the same device/QR scan starts
  /// clean for whoever sits down next, once this guest's rating prompt
  /// has been submitted or skipped.
  void _endSession() {
    TableService.instance.clearPendingFeedback(widget.tableId);
    setState(() {
      _justOrdered = false;
      _roundsSent = 0;
      _currentBillId = null;
      _billRequested = false;
      _feedbackSubmitted = false;
      _feedbackStars = 0;
      _feedbackController.clear();
      _postBillStars = 0;
      _postBillController.clear();
    });
  }

  void _submitPostBillRating(RestaurantTable table) {
    if (_postBillStars == 0) return;
    FeedbackService.instance.submit(
      tableId: table.id,
      tableName: table.name,
      rating: _postBillStars,
      comment: _postBillController.text,
    );
    _endSession();
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Thanks for your feedback!'),
        backgroundColor: AppColors.accentGreen,
      ),
    );
  }

  void _submitFeedback(RestaurantTable table) {
    if (_feedbackStars == 0) return;
    FeedbackService.instance.submit(
      tableId: table.id,
      tableName: table.name,
      rating: _feedbackStars,
      comment: _feedbackController.text,
      customerName: table.customerName,
    );
    setState(() => _feedbackSubmitted = true);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Thanks for your feedback!'),
        backgroundColor: AppColors.accentGreen,
      ),
    );
  }

  void _callWaiter() {
    TableService.instance.callWaiter(widget.tableId);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('A waiter has been notified and is on the way.'),
        backgroundColor: AppColors.primaryBlue,
      ),
    );
  }

  void _requestBill() {
    TableService.instance.requestBill(widget.tableId);
    setState(() => _billRequested = true);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Bill requested! Your waiter is bringing it over.'),
        backgroundColor: AppColors.primaryBlue,
      ),
    );
  }

  void _showItemSheet(MenuItem item) {
    String note = '';
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => Padding(
          padding: EdgeInsets.only(
            left: 20,
            right: 20,
            top: 20,
            bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  MenuItemAvatar(
                    imageBase64: item.imageBase64,
                    emoji: item.emoji,
                    size: 56,
                    emojiFontSize: 32,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            VegDot(isVeg: item.isVeg, size: 12),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(item.name,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.bold)),
                            ),
                          ],
                        ),
                        Row(
                          children: [
                            const Icon(Icons.star,
                                color: AppColors.amber, size: 14),
                            const SizedBox(width: 3),
                            Text(item.rating.toStringAsFixed(1),
                                style: const TextStyle(
                                    fontSize: 12, color: AppColors.mediumGray)),
                            const SizedBox(width: 10),
                            Text('₹${item.price.toStringAsFixed(2)}',
                                style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.bold,
                                    color: AppColors.primaryOrange)),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (item.description.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(item.description,
                    style: const TextStyle(
                        fontSize: 13, color: AppColors.mediumGray)),
              ],
              const SizedBox(height: 16),
              const Text('Special Instructions',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _instructionPresets
                    .map((p) => ChoiceChip(
                          label: Text(p, style: const TextStyle(fontSize: 12)),
                          selected: note == p,
                          selectedColor:
                              AppColors.primaryOrange.withOpacity(0.15),
                          onSelected: (sel) =>
                              setSheet(() => note = sel ? p : ''),
                        ))
                    .toList(),
              ),
              const SizedBox(height: 10),
              TextField(
                decoration: const InputDecoration(
                  isDense: true,
                  hintText: 'Add a custom note (optional)',
                  border: OutlineInputBorder(),
                ),
                onChanged: (v) => note = v,
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: () {
                  _addToPendingCart(item, notes: note.trim());
                  Navigator.pop(ctx);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      duration: const Duration(milliseconds: 900),
                      content: Text('${item.name} added to cart'),
                      backgroundColor: AppColors.accentGreen,
                    ),
                  );
                },
                icon: const Icon(Icons.add_shopping_cart),
                label: const Text('Add to Cart'),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.primaryOrange,
                  minimumSize: const Size(double.infinity, 48),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showCartSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => StatefulBuilder(
        builder: (ctx, setSheet) => DraggableScrollableSheet(
          initialChildSize: 0.65,
          maxChildSize: 0.92,
          minChildSize: 0.4,
          expand: false,
          builder: (_, controller) => Column(
            children: [
              const SizedBox(height: 10),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.mediumGray.withOpacity(0.4),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        _roundsSent > 0 ? 'Add More Items' : 'Your Cart',
                        style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: AppDynamic.textPrimary(ctx)),
                      ),
                    ),
                    // Round indicator shown when this is an add-on round
                    if (_roundsSent > 0)
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: AppColors.primaryBlue.withOpacity(0.12),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          'Round ${_roundsSent + 1}',
                          style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: AppColors.primaryBlue),
                        ),
                      ),
                  ],
                ),
              ),
              // Info banner for add-on rounds
              if (_roundsSent > 0)
                Container(
                  margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: AppColors.primaryBlue.withOpacity(0.07),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                        color: AppColors.primaryBlue.withOpacity(0.25)),
                  ),
                  child: const Row(
                    children: [
                      Icon(Icons.info_outline,
                          size: 15, color: AppColors.primaryBlue),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Only these new items will appear in the kitchen. '
                          'Previous rounds are not shown again.',
                          style: TextStyle(
                              fontSize: 11, color: AppColors.primaryBlue),
                        ),
                      ),
                    ],
                  ),
                ),
              Expanded(
                child: _pendingCart.isEmpty
                    ? const Center(
                        child: Text('Your cart is empty',
                            style: TextStyle(color: AppColors.mediumGray)))
                    : Column(
                        children: [
                          Expanded(
                            child: ListView.builder(
                              controller: controller,
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 16),
                              itemCount: _pendingCart.length,
                              itemBuilder: (_, i) {
                                final c = _pendingCart[i];
                                return Card(
                                  margin: const EdgeInsets.only(bottom: 8),
                                  child: ListTile(
                                    leading: MenuItemAvatar(
                                      imageBase64: c.item.imageBase64,
                                      emoji: c.item.emoji,
                                      size: 40,
                                      emojiFontSize: 22,
                                    ),
                                    title: Text(c.item.name,
                                        style: const TextStyle(
                                            fontWeight: FontWeight.bold)),
                                    subtitle: c.notes.isEmpty
                                        ? null
                                        : Text(c.notes,
                                            style: const TextStyle(
                                                fontSize: 11,
                                                color:
                                                    AppColors.primaryOrange)),
                                    trailing: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        IconButton(
                                          icon: const Icon(
                                              Icons.remove_circle_outline,
                                              size: 20),
                                          onPressed: () {
                                            _updatePendingQty(i, -1);
                                            setSheet(() {});
                                          },
                                        ),
                                        Text('${c.quantity}'),
                                        IconButton(
                                          icon: const Icon(
                                              Icons.add_circle_outline,
                                              size: 20,
                                              color: AppColors.primaryOrange),
                                          onPressed: () {
                                            _updatePendingQty(i, 1);
                                            setSheet(() {});
                                          },
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                          _RecommendationsStrip(
                            cartItems: _pendingCart,
                            onAdd: (item) {
                              _addToPendingCart(item);
                              setSheet(() {});
                            },
                          ),
                        ],
                      ),
              ),
              if (_pendingCart.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                              _roundsSent > 0
                                  ? 'New Items Total'
                                  : 'Grand Total',
                              style:
                                  const TextStyle(fontWeight: FontWeight.bold)),
                          Text('₹${_pendingSubtotal.toStringAsFixed(2)}',
                              style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 16,
                                  color: AppColors.primaryOrange)),
                        ],
                      ),
                      const SizedBox(height: 10),
                      FilledButton.icon(
                        onPressed: () {
                          Navigator.pop(ctx);
                          _placeOrder();
                        },
                        icon: const Icon(Icons.send),
                        label: Text(_roundsSent > 0
                            ? 'Send to Kitchen'
                            : 'Place Order'),
                        style: FilledButton.styleFrom(
                          backgroundColor: _roundsSent > 0
                              ? AppColors.primaryOrange
                              : AppColors.accentGreen,
                          minimumSize: const Size(double.infinity, 48),
                        ),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }

  // ── Build ─────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<List<RestaurantTable>>(
      valueListenable: TableService.instance.tables,
      builder: (context, tables, _) {
        final table = tables.where((t) => t.id == widget.tableId).isEmpty
            ? null
            : tables.firstWhere((t) => t.id == widget.tableId);

        if (table == null) {
          return Scaffold(
            appBar: AppBar(title: const Text('Menu')),
            body: const Center(child: Text('Table not found')),
          );
        }

        if (table.pendingFeedback) {
          return _buildPostBillRating(table);
        }

        return Scaffold(
          backgroundColor: AppDynamic.background(context),
          appBar: AppBar(
            title: Text('${table.name} · Menu'),
            backgroundColor: AppDynamic.card(context),
            elevation: 1,
            actions: [
              // When browsing to add more items, a quick "My Order" shortcut
              // lets the customer jump back to the tracking view.
              if (_roundsSent > 0 && !_justOrdered)
                TextButton.icon(
                  onPressed: () => setState(() => _justOrdered = true),
                  icon: const Icon(Icons.receipt_outlined, size: 18),
                  label: const Text('My Order'),
                  style: TextButton.styleFrom(
                      foregroundColor: AppColors.primaryOrange),
                ),
              IconButton(
                icon: const Icon(Icons.front_hand_outlined,
                    color: AppColors.primaryBlue),
                tooltip: 'Call Waiter',
                onPressed: _callWaiter,
              ),
            ],
          ),
          body: _justOrdered ? _buildTrackOrder(table) : _buildMenuBrowse(),
          floatingActionButton: _justOrdered || _pendingCart.isEmpty
              ? null
              : FloatingActionButton.extended(
                  onPressed: _showCartSheet,
                  backgroundColor: AppColors.primaryOrange,
                  icon: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      const Icon(Icons.shopping_cart),
                      Positioned(
                        right: -6,
                        top: -6,
                        child: Container(
                          padding: const EdgeInsets.all(3),
                          decoration: const BoxDecoration(
                              color: Colors.white, shape: BoxShape.circle),
                          child: Text('$_pendingCount',
                              style: const TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.primaryOrange)),
                        ),
                      ),
                    ],
                  ),
                  label: Text('₹${_pendingSubtotal.toStringAsFixed(0)}'),
                ),
        );
      },
    );
  }

  // ─── Post-bill rating screen ─────────────────────────────────────────────
  // Shown the moment staff generate/settle this table's final bill
  // (table.pendingFeedback == true) — the natural "you're done, how was
  // it?" moment, independent of the in-session feedback card which only
  // appears while a round is marked served but the guest may still be
  // ordering more.
  Widget _buildPostBillRating(RestaurantTable table) {
    return Scaffold(
      backgroundColor: AppDynamic.background(context),
      appBar: AppBar(
        title: const Text('Thank You!'),
        backgroundColor: AppDynamic.card(context),
        elevation: 1,
        automaticallyImplyLeading: false,
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.celebration_outlined,
                    size: 56, color: AppColors.primaryOrange),
                const SizedBox(height: 12),
                Text(
                  'Your bill is settled',
                  style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: AppDynamic.textPrimary(context)),
                ),
                const SizedBox(height: 6),
                Text(
                  'Thanks for dining at ${table.name}! We\'d love to hear '
                  'how it went.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppDynamic.textSecondary(context)),
                ),
                const SizedBox(height: 24),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: List.generate(5, (i) {
                    final starIndex = i + 1;
                    return IconButton(
                      iconSize: 36,
                      icon: Icon(
                        starIndex <= _postBillStars
                            ? Icons.star
                            : Icons.star_border,
                        color: AppColors.amber,
                      ),
                      onPressed: () =>
                          setState(() => _postBillStars = starIndex),
                    );
                  }),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _postBillController,
                  maxLines: 3,
                  decoration: InputDecoration(
                    hintText: 'Anything you\'d like to tell us? (optional)',
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12)),
                  ),
                ),
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: _postBillStars == 0
                        ? null
                        : () => _submitPostBillRating(table),
                    style: FilledButton.styleFrom(
                        backgroundColor: AppColors.primaryOrange),
                    child: const Padding(
                      padding: EdgeInsets.symmetric(vertical: 12),
                      child: Text('Submit Rating'),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                TextButton(
                  onPressed: _endSession,
                  child: const Text('Skip'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ─── Browse / Search / Menu Grid ────────────────────────────────────────
  Widget _buildMenuBrowse() {
    final combo =
        _pendingCart.isEmpty ? RecommendationService.popularCombo() : null;
    return Column(
      children: [
        // Banner reminding the customer they are adding a new round, not
        // replacing their existing order.
        if (_roundsSent > 0)
          Container(
            margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: AppColors.primaryOrange.withOpacity(0.08),
              borderRadius: BorderRadius.circular(12),
              border:
                  Border.all(color: AppColors.primaryOrange.withOpacity(0.25)),
            ),
            child: Row(
              children: [
                const Icon(Icons.add_circle_outline,
                    size: 16, color: AppColors.primaryOrange),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Round ${_roundsSent + 1} — adding new items to your '
                    'existing order. Only new items go to the kitchen.',
                    style: const TextStyle(
                        fontSize: 11, color: AppColors.primaryOrange),
                  ),
                ),
              ],
            ),
          ),
        if (combo != null && combo.length >= 2)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppDynamic.tint(context),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Text('${combo[0].emoji}${combo[1].emoji}',
                      style: const TextStyle(fontSize: 22)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Popular Combo',
                            style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: AppColors.primaryOrange)),
                        Text('${combo[0].name} + ${combo[1].name}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                fontSize: 12, fontWeight: FontWeight.bold)),
                      ],
                    ),
                  ),
                  TextButton(
                    onPressed: () {
                      _addToPendingCart(combo[0]);
                      _addToPendingCart(combo[1]);
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          duration: Duration(milliseconds: 900),
                          content: Text('Combo added to cart'),
                          backgroundColor: AppColors.accentGreen,
                        ),
                      );
                    },
                    child: const Text('Add Combo'),
                  ),
                ],
              ),
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: TextField(
            onChanged: (v) => setState(() => _searchQuery = v),
            decoration: InputDecoration(
              hintText: 'Search food...',
              prefixIcon: const Icon(Icons.search),
              filled: true,
              fillColor: AppDynamic.inputFill(context),
              contentPadding: const EdgeInsets.symmetric(vertical: 0),
              border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none),
            ),
          ),
        ),
        SizedBox(
          height: 40,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            itemCount: _categories.length,
            itemBuilder: (_, i) {
              final cat = _categories[i];
              final selected = cat == _selectedCategory;
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: ChoiceChip(
                  label: Text(cat, style: const TextStyle(fontSize: 12)),
                  selected: selected,
                  selectedColor: AppColors.primaryOrange,
                  labelStyle: TextStyle(
                      color: selected
                          ? Colors.white
                          : AppDynamic.textPrimary(context)),
                  onSelected: (_) => setState(() => _selectedCategory = cat),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 34,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            children: ['All', 'Veg', 'Non-Veg'].map((diet) {
              final selected = diet == _selectedDiet;
              final color = diet == 'Veg'
                  ? AppColors.accentGreen
                  : diet == 'Non-Veg'
                      ? AppColors.errorRed
                      : AppColors.primaryOrange;
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: ChoiceChip(
                  avatar: diet == 'All' ? null : VegDot(isVeg: diet == 'Veg'),
                  label: Text(diet, style: const TextStyle(fontSize: 12)),
                  selected: selected,
                  selectedColor: color,
                  labelStyle: TextStyle(
                      color: selected
                          ? Colors.white
                          : AppDynamic.textPrimary(context)),
                  onSelected: (_) => setState(() => _selectedDiet = diet),
                ),
              );
            }).toList(),
          ),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: Container(
            color: AppColors.warmCream,
            child: _filteredItems.isEmpty
                ? const Center(
                    child: Text('No items found',
                        style: TextStyle(color: AppColors.mediumGray)))
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(12, 12, 12, 90),
                    itemCount: _filteredItems.length,
                    itemBuilder: (_, i) {
                      final item = _filteredItems[i];
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(16),
                          onTap: () => _showItemSheet(item),
                          child: Container(
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                  color: const Color(0xFFF0E4D2), width: 1),
                            ),
                            padding: const EdgeInsets.all(14),
                            child: Stack(
                              children: [
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    MenuItemAvatar(
                                      imageBase64: item.imageBase64,
                                      emoji: item.emoji,
                                      size: 56,
                                      emojiFontSize: 28,
                                      circle: true,
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Padding(
                                            padding: const EdgeInsets.only(
                                                right: 24),
                                            child: Text(item.name,
                                                maxLines: 1,
                                                overflow:
                                                    TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                    fontWeight:
                                                        FontWeight.bold,
                                                    fontSize: 15,
                                                    color: Colors.black87)),
                                          ),
                                          const SizedBox(height: 3),
                                          Text(item.description,
                                              maxLines: 2,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                  fontSize: 12,
                                                  height: 1.3,
                                                  color:
                                                      AppColors.mediumGray)),
                                          const SizedBox(height: 10),
                                          Row(
                                            mainAxisAlignment:
                                                MainAxisAlignment
                                                    .spaceBetween,
                                            children: [
                                              Text(
                                                  '₹${item.price.toStringAsFixed(0)}',
                                                  style: const TextStyle(
                                                      fontWeight:
                                                          FontWeight.bold,
                                                      color: AppColors
                                                          .priceMaroon,
                                                      fontSize: 16)),
                                              OutlinedButton(
                                                onPressed: () =>
                                                    _showItemSheet(item),
                                                style: OutlinedButton.styleFrom(
                                                  foregroundColor:
                                                      AppColors.primaryOrange,
                                                  side: const BorderSide(
                                                      color: AppColors
                                                          .primaryOrange),
                                                  shape:
                                                      RoundedRectangleBorder(
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            20),
                                                  ),
                                                  padding: const EdgeInsets
                                                      .symmetric(
                                                      horizontal: 18,
                                                      vertical: 6),
                                                ),
                                                child: const Text('+ Add',
                                                    style: TextStyle(
                                                        fontWeight:
                                                            FontWeight.bold)),
                                              ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                                Positioned(
                                  top: 0,
                                  right: 0,
                                  child: VegDot(isVeg: item.isVeg, size: 16),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ),
      ],
    );
  }

  // ─── Order Tracking View ─────────────────────────────────────────────────
  Widget _buildTrackOrder(RestaurantTable table) {
    final steps = [
      ('New', KitchenStatus.newOrder, Icons.receipt_long),
      ('Preparing', KitchenStatus.preparing, Icons.soup_kitchen),
      ('Ready', KitchenStatus.ready, Icons.notifications_active),
      ('Served', KitchenStatus.served, Icons.check_circle),
    ];
    final currentIdx = steps.indexWhere((s) => s.$2 == table.kitchenStatus);

    // Every round that hasn't been marked Served yet — not just the round
    // this guest most recently placed (_currentBillId). A table can have
    // several rounds cooking independently at once (e.g. Round 1 still
    // Preparing while Round 2 was just sent), and each one needs to stay
    // visible with its own status until the kitchen actually serves it.
    // table.activeRounds comes straight from the live Firestore listener,
    // so it's also what keeps this section correct across app restarts —
    // unlike _currentBillId, which is only in-memory local state and
    // resets to null on refresh.
    final activeRounds = table.activeRounds;
    // Items already served — permanent history for this dining session,
    // kept separate from activeRounds so a served round never lingers
    // under "In Kitchen" once it's actually been delivered.
    final served = table.servedItems;
    // "Served" only once every round the kitchen still has is actually
    // done — not just the most recently updated one (table.kitchenStatus
    // is a single-value mirror of the *latest* round only, so relying on
    // it here let an earlier still-cooking round get reported as Served).
    final isServed = activeRounds.isEmpty && served.isNotEmpty;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Status banner ──────────────────────────────────────────────
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: isServed
                  ? AppColors.accentGreen.withOpacity(0.1)
                  : AppColors.primaryOrange.withOpacity(0.1),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                Icon(
                  isServed ? Icons.check_circle : Icons.soup_kitchen,
                  color: isServed
                      ? AppColors.accentGreen
                      : AppColors.primaryOrange,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _roundsSent > 1
                            ? 'Round $_roundsSent sent to kitchen'
                            : 'Your order has been sent to the kitchen!',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      if (_roundsSent > 1)
                        Text(
                          'Round 1–${_roundsSent - 1} already served · '
                          'Round $_roundsSent is being prepared',
                          style: const TextStyle(
                              fontSize: 11, color: AppColors.mediumGray),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 20),

          // ── Progress tracker ───────────────────────────────────────────
          Text('Order Status',
              style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: AppDynamic.textPrimary(context))),
          const SizedBox(height: 12),
          for (var i = 0; i < steps.length; i++)
            _TrackStep(
              label: steps[i].$1,
              icon: steps[i].$3,
              // The final "Served" step should only light up once every
              // active round is actually done — table.kitchenStatus alone
              // (used for the earlier steps) only mirrors the most
              // recently updated round, which could make this show
              // "Served" while another round is still cooking.
              isDone: steps[i].$2 == KitchenStatus.served
                  ? isServed
                  : (currentIdx >= 0 && i <= currentIdx),
              isLast: i == steps.length - 1,
            ),

          const SizedBox(height: 20),

          // ── Active rounds (in-kitchen items) ───────────────────────────
          // One block per round still cooking, each labelled with that
          // round's own live status, so nothing gets mislabeled "In
          // Kitchen" once it's actually been served, and no round's items
          // disappear just because a newer round was placed after it.
          Text(
            'In Kitchen',
            style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.bold,
                color: AppDynamic.textPrimary(context)),
          ),
          const SizedBox(height: 8),
          if (activeRounds.isEmpty)
            const Text('No items in kitchen right now.',
                style: TextStyle(color: AppColors.mediumGray, fontSize: 13))
          else
            for (var i = 0; i < activeRounds.length; i++) ...[
              if (activeRounds.length > 1) ...[
                if (i > 0) const SizedBox(height: 14),
                Row(
                  children: [
                    Text(
                      'Round ${i + 1}',
                      style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: AppColors.primaryBlue),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 7, vertical: 2),
                      decoration: BoxDecoration(
                        color: _kitchenStatusColor(activeRounds[i].status)
                            .withOpacity(0.12),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        _kitchenStatusLabel(activeRounds[i].status),
                        style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            color:
                                _kitchenStatusColor(activeRounds[i].status)),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
              ],
              ...activeRounds[i].items.map((c) => _OrderLine(
                    cartItem: c,
                    accent: _kitchenStatusColor(activeRounds[i].status),
                  )),
            ],

          // ── Previously served rounds ───────────────────────────────────
          if (served.isNotEmpty) ...[
            const SizedBox(height: 16),
            const Divider(),
            const SizedBox(height: 4),
            Row(
              children: [
                const Icon(Icons.check_circle_outline,
                    size: 15, color: AppColors.accentGreen),
                const SizedBox(width: 6),
                Text(
                  'Previously Served',
                  style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      color: AppDynamic.textPrimary(context)),
                ),
              ],
            ),
            const SizedBox(height: 8),
            ...served.map((c) => _OrderLine(
                  cartItem: c,
                  accent: AppColors.accentGreen,
                  dimmed: true,
                )),
          ],

          const Divider(height: 28),

          // ── Served total (only items actually served so far) ──────────
          // Deliberately uses table.servedTotal, not table.grandTotal, so
          // this guest-facing figure never includes items still sitting
          // unserved in the kitchen for the current round.
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                served.isNotEmpty ? 'Bill Total (all rounds)' : 'Total',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              Text('₹${table.servedTotal.toStringAsFixed(2)}',
                  style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                      color: AppColors.primaryOrange)),
            ],
          ),

          const SizedBox(height: 24),

          // ── Feedback (only when latest round is served) ────────────────
          if (isServed) ...[
            _FeedbackCard(
              submitted: _feedbackSubmitted,
              stars: _feedbackStars,
              controller: _feedbackController,
              onStarTap: (s) => setState(() => _feedbackStars = s),
              onSubmit: () => _submitFeedback(table),
              onSkip: () => setState(() => _feedbackSubmitted = true),
            ),
            const SizedBox(height: 24),
          ],

          // ── Action buttons ─────────────────────────────────────────────
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  // Go back to menu to browse new items for the next round.
                  // _roundsSent stays as-is; when _placeOrder() is called
                  // again it will increment and create a fresh kitchen doc.
                  onPressed: () => setState(() => _justOrdered = false),
                  icon: const Icon(Icons.add),
                  label: const Text('Order More'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton.icon(
                  // Request Bill uses table.grandTotal = allItems total,
                  // which includes every round served + current in-kitchen.
                  // Disabled until the food has actually been served —
                  // asking for the bill while it's still New/Preparing/Ready
                  // would settle a table before the guest has eaten.
                  onPressed:
                      (!isServed || _billRequested) ? null : _requestBill,
                  icon: Icon(_billRequested
                      ? Icons.check_circle_outline
                      : Icons.receipt_long),
                  label: Text(_billRequested
                      ? 'Bill Requested'
                      : (isServed ? 'Request Bill' : 'Waiting to be Served')),
                  style: FilledButton.styleFrom(
                      backgroundColor: AppColors.primaryBlue),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // Human-readable label/color for one round's live kitchen status — used
  // so each round in the tracker shows exactly what stage it's really at
  // (New / Preparing / Ready / Served) instead of every round being
  // lumped under a single, possibly stale "In Kitchen" caption.
  static String _kitchenStatusLabel(KitchenStatus s) {
    switch (s) {
      case KitchenStatus.newOrder:
        return 'New';
      case KitchenStatus.preparing:
        return 'Preparing';
      case KitchenStatus.ready:
        return 'Ready';
      case KitchenStatus.served:
        return 'Served';
    }
  }

  static Color _kitchenStatusColor(KitchenStatus s) {
    switch (s) {
      case KitchenStatus.newOrder:
        return AppColors.amber;
      case KitchenStatus.preparing:
        return AppColors.primaryOrange;
      case KitchenStatus.ready:
        return AppColors.accentGreen;
      case KitchenStatus.served:
        return AppColors.primaryBlue;
    }
  }
}

// ─── Single order line in the tracking view ───────────────────────────────
class _OrderLine extends StatelessWidget {
  final CartItem cartItem;
  final Color accent;
  final bool dimmed;

  const _OrderLine({
    required this.cartItem,
    required this.accent,
    this.dimmed = false,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Container(
            width: 24,
            height: 24,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: accent.withOpacity(dimmed ? 0.08 : 0.15),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              '${cartItem.quantity}',
              style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: accent.withOpacity(dimmed ? 0.6 : 1.0)),
            ),
          ),
          const SizedBox(width: 10),
          Text(cartItem.item.emoji,
              style: TextStyle(fontSize: 16, color: dimmed ? null : null)),
          const SizedBox(width: 6),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  cartItem.item.name,
                  style: TextStyle(
                      fontSize: 13,
                      color: dimmed
                          ? AppColors.mediumGray
                          : AppDynamic.textPrimary(context)),
                ),
                if (cartItem.notes.isNotEmpty)
                  Text(cartItem.notes,
                      style: const TextStyle(
                          fontSize: 11,
                          color: AppColors.primaryOrange,
                          fontStyle: FontStyle.italic)),
              ],
            ),
          ),
          Text(
            '₹${cartItem.total.toStringAsFixed(0)}',
            style: TextStyle(
                fontSize: 13,
                color: dimmed
                    ? AppColors.mediumGray
                    : AppDynamic.textPrimary(context)),
          ),
        ],
      ),
    );
  }
}

// ─── Feedback prompt shown after the order is served ─────────────────────
class _FeedbackCard extends StatelessWidget {
  final bool submitted;
  final int stars;
  final TextEditingController controller;
  final ValueChanged<int> onStarTap;
  final VoidCallback onSubmit;
  final VoidCallback onSkip;

  const _FeedbackCard({
    required this.submitted,
    required this.stars,
    required this.controller,
    required this.onStarTap,
    required this.onSubmit,
    required this.onSkip,
  });

  @override
  Widget build(BuildContext context) {
    if (submitted) {
      return Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.accentGreen.withOpacity(0.1),
          borderRadius: BorderRadius.circular(12),
        ),
        child: const Row(
          children: [
            Icon(Icons.favorite, color: AppColors.accentGreen),
            SizedBox(width: 10),
            Expanded(
              child: Text('Thanks for dining with us!',
                  style: TextStyle(fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppDynamic.card(context),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppDynamic.divider(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('How was your meal?',
              style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                  color: AppDynamic.textPrimary(context))),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (var i = 1; i <= 5; i++)
                IconButton(
                  iconSize: 32,
                  padding: EdgeInsets.zero,
                  icon: Icon(
                    i <= stars ? Icons.star : Icons.star_border,
                    color: AppColors.amber,
                  ),
                  onPressed: () => onStarTap(i),
                ),
            ],
          ),
          const SizedBox(height: 8),
          TextField(
            controller: controller,
            maxLines: 2,
            decoration: InputDecoration(
              isDense: true,
              hintText: 'Tell us more (optional)',
              filled: true,
              fillColor: AppDynamic.inputFill(context),
              border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: BorderSide.none),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextButton(
                  onPressed: onSkip,
                  child: const Text('Skip'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton(
                  onPressed: stars == 0 ? null : onSubmit,
                  style: FilledButton.styleFrom(
                      backgroundColor: AppColors.primaryOrange),
                  child: const Text('Submit'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ─── AI Food Recommendation strip (shown in the cart sheet) ──────────────
class _RecommendationsStrip extends StatelessWidget {
  final List<CartItem> cartItems;
  final ValueChanged<MenuItem> onAdd;

  const _RecommendationsStrip({
    required this.cartItems,
    required this.onAdd,
  });

  @override
  Widget build(BuildContext context) {
    final recs = RecommendationService.recommendFor(cartItems, limit: 5);
    if (recs.isEmpty) return const SizedBox.shrink();

    return Container(
      padding: const EdgeInsets.only(top: 8, bottom: 4),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: AppDynamic.divider(context))),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                const Icon(Icons.auto_awesome,
                    size: 14, color: AppColors.primaryOrange),
                const SizedBox(width: 4),
                Text('You might also like',
                    style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: AppDynamic.textPrimary(context))),
              ],
            ),
          ),
          const SizedBox(height: 6),
          SizedBox(
            height: 92,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: recs.length,
              itemBuilder: (_, i) {
                final item = recs[i];
                return Container(
                  width: 110,
                  margin: const EdgeInsets.only(right: 8),
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: AppDynamic.tint(context),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          MenuItemAvatar(
                            imageBase64: item.imageBase64,
                            emoji: item.emoji,
                            size: 22,
                            borderRadius: 6,
                            emojiFontSize: 14,
                          ),
                          const Spacer(),
                          InkWell(
                            onTap: () => onAdd(item),
                            child: const Icon(Icons.add_circle,
                                size: 18, color: AppColors.primaryOrange),
                          ),
                        ],
                      ),
                      const Spacer(),
                      Text(item.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 11, fontWeight: FontWeight.bold)),
                      Text('₹${item.price.toStringAsFixed(0)}',
                          style: const TextStyle(
                              fontSize: 10, color: AppColors.primaryOrange)),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Progress step in the tracking view ──────────────────────────────────
class _TrackStep extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool isDone;
  final bool isLast;

  const _TrackStep({
    required this.label,
    required this.icon,
    required this.isDone,
    required this.isLast,
  });

  @override
  Widget build(BuildContext context) {
    final color = isDone ? AppColors.accentGreen : AppColors.mediumGray;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Column(
            children: [
              CircleAvatar(
                radius: 16,
                backgroundColor: color.withOpacity(0.15),
                child: Icon(icon, size: 16, color: color),
              ),
              if (!isLast)
                Expanded(
                  child: Container(
                    width: 2,
                    color: color.withOpacity(0.3),
                  ),
                ),
            ],
          ),
          const SizedBox(width: 12),
          Padding(
            padding: const EdgeInsets.only(top: 6, bottom: 18),
            child: Text(
              label,
              style: TextStyle(
                  fontWeight: isDone ? FontWeight.bold : FontWeight.normal,
                  color: isDone
                      ? AppDynamic.textPrimary(context)
                      : AppColors.mediumGray),
            ),
          ),
        ],
      ),
    );
  }
}
