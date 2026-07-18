import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../theme/app_theme.dart';
import '../models/models.dart';
import '../services/sound_service.dart';
import '../services/order_service.dart';
import '../services/receipt_service.dart';
import '../services/settings_service.dart';
import '../services/draft_bill_service.dart';
import '../services/category_service.dart';
import 'split_bill_dialog.dart';

// ─── Draft Bill Model ────────────────────────────────────────────────────────
class DraftBill {
  final String id;
  String label;
  String customerType;
  String paymentMethod;
  String customerPhone;
  final List<CartItem> cart;

  DraftBill({
    required this.id,
    required this.label,
    this.customerType = 'Walk-in',
    this.paymentMethod = 'Cash',
    this.customerPhone = '',
    List<CartItem>? cart,
  }) : cart = cart ?? [];

  double get subtotal => cart.fold(0, (s, c) => s + c.total);
  double get grandTotal => subtotal;

  /// Serializes this draft — including its cart — so it can be restored
  /// after the app is closed/backgrounded. See [DraftBillService].
  Map<String, dynamic> toMap() => {
    'id': id,
    'label': label,
    'customerType': customerType,
    'paymentMethod': paymentMethod,
    'customerPhone': customerPhone,
    'cart': cart.map((c) => c.toMap()).toList(),
  };

  factory DraftBill.fromMap(Map<String, dynamic> map) => DraftBill(
    id: map['id'] as String? ?? 'D1',
    label: map['label'] as String? ?? 'Customer 1',
    customerType: map['customerType'] as String? ?? 'Walk-in',
    paymentMethod: map['paymentMethod'] as String? ?? 'Cash',
    customerPhone: map['customerPhone'] as String? ?? '',
    cart: ((map['cart'] as List?) ?? [])
        .map((m) => CartItem.fromMap(Map<String, dynamic>.from(m as Map)))
        .toList(),
  );
}

// ─── Create Bill Screen ──────────────────────────────────────────────────────
class CreateBillScreen extends StatefulWidget {
  const CreateBillScreen({super.key});

  @override
  State<CreateBillScreen> createState() => _CreateBillScreenState();
}

class _CreateBillScreenState extends State<CreateBillScreen> {
  // Drafts
  late List<DraftBill> _drafts;
  int _activeDraftIndex = 0;
  int _draftCounter = 1;

  // Menu filters
  String _selectedCategory = 'All';
  String _searchQuery = '';
  // 'All' | 'Veg' | 'Non-Veg'
  String _selectedDiet = 'All';

  final List<String> _paymentMethods = ['Cash', 'UPI'];
  final List<String> _customerTypes = [
    'Walk-in',
    'Regular',
    'VIP',
    'Online',
    'Staff',
    'Corporate',
  ];

  DraftBill get _active => _drafts[_activeDraftIndex];

  @override
  void initState() {
    super.initState();
    _drafts = [DraftBill(id: 'D1', label: 'Customer 1')];
    _restoreDrafts();
  }

  /// Reloads whatever was last saved by [_persistDrafts] — e.g. a cart the
  /// waiter was mid-way through building when the app was closed or
  /// backgrounded — so it's right there when Create Bill opens again.
  /// Falls back silently to the fresh single empty draft from [initState]
  /// if nothing was ever saved.
  Future<void> _restoreDrafts() async {
    // main.dart kicks this off at app boot, so by the time Create Bill is
    // actually opened this is usually already resolved — restoring on the
    // very first frame instead of flashing an empty cart while
    // SharedPreferences is read from disk. If it hasn't finished yet (e.g.
    // Create Bill is opened unusually fast), this simply awaits the same
    // in-flight read rather than starting a second one.
    await DraftBillService.instance.prefetch();
    final rawDrafts = DraftBillService.instance.cachedDrafts;
    if (rawDrafts == null || rawDrafts.isEmpty) return;
    final restored = rawDrafts.map((m) => DraftBill.fromMap(m)).toList();
    final activeIndex = DraftBillService.instance.cachedActiveIndex;
    final counter = DraftBillService.instance.cachedCounter;
    if (!mounted) return;
    setState(() {
      _drafts = restored;
      _activeDraftIndex = activeIndex.clamp(0, _drafts.length - 1);
      _draftCounter = counter;
    });
  }

  /// Saves every draft's cart + fields so nothing added to a cart is lost
  /// until either the item is removed from the cart or the bill is
  /// generated. Called after every mutation below — cheap local write, so
  /// it's fine to call on every keystroke/tap.
  void _persistDrafts() {
    DraftBillService.instance.saveDrafts(
      _drafts.map((d) => d.toMap()).toList(),
      activeIndex: _activeDraftIndex,
      counter: _draftCounter,
    );
  }

  void _newDraft() {
    _draftCounter++;
    setState(() {
      _drafts.add(
        DraftBill(id: 'D$_draftCounter', label: 'Customer $_draftCounter'),
      );
      _activeDraftIndex = _drafts.length - 1;
    });
    _persistDrafts();
  }

  void _closeDraft(int index) {
    if (_drafts.length == 1) {
      // Reset instead of removing the last draft
      setState(() {
        _drafts[0] = DraftBill(id: _drafts[0].id, label: _drafts[0].label);
      });
      _persistDrafts();
      return;
    }
    setState(() {
      _drafts.removeAt(index);
      if (_activeDraftIndex >= _drafts.length) {
        _activeDraftIndex = _drafts.length - 1;
      }
    });
    _persistDrafts();
  }

  void _addToCart(MenuItem item) {
    SoundService.playBeep();
    setState(() {
      final cart = _active.cart;
      final idx = cart.indexWhere((c) => c.item.id == item.id);
      if (idx >= 0) {
        cart[idx].quantity++;
      } else {
        cart.add(CartItem(item: item));
      }
    });
    _persistDrafts();
  }

  void _updateQty(int idx, int delta) {
    setState(() {
      final cart = _active.cart;
      cart[idx].quantity += delta;
      if (cart[idx].quantity <= 0) cart.removeAt(idx);
    });
    _persistDrafts();
  }

  // Owner-managed category list (Menu Management → category icon), kept
  // live here so a category added/removed/renamed there shows up
  // immediately instead of this screen showing a stale, hardcoded list.
  List<String> get _categories =>
      ['All', ...CategoryService.instance.categories.value];

  List<MenuItem> get _filteredItems => SampleData.menuItems.where((item) {
    // If the selected category was renamed/deleted elsewhere (Menu
    // Management), fall back to showing all categories instead of an
    // empty grid.
    final catStillExists =
        CategoryService.instance.categories.value.contains(_selectedCategory);
    final matchCat = _selectedCategory == 'All' ||
        !catStillExists ||
        item.category == _selectedCategory;
    final matchSearch = item.name.toLowerCase().contains(
      _searchQuery.toLowerCase(),
    );
    final matchDiet = _selectedDiet == 'All' ||
        (_selectedDiet == 'Veg' ? item.isVeg : !item.isVeg);
    return matchCat && matchSearch && matchDiet && item.isAvailable;
  }).toList();

  void _showUpiDialog(
    String upiId, {
    required VoidCallback onPaymentConfirmed,
  }) {
    showDialog(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Row(
          children: [
            Text('🟢', style: TextStyle(fontSize: 22)),
            SizedBox(width: 8),
            Text('Pay via UPI'),
          ],
        ),
        content: upiId.isEmpty
            ? const Text(
                'No UPI ID configured.\nPlease ask the owner/admin to set a UPI ID in Settings.',
                style: TextStyle(color: AppColors.mediumGray),
              )
            : Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    decoration: BoxDecoration(
                      border: Border.all(
                        color: AppColors.primaryOrange.withOpacity(0.4),
                      ),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    padding: const EdgeInsets.all(8),
                    child: SizedBox(
                      width: 180,
                      height: 180,
                      child: QrImageView(
                        data: 'upi://pay?pa=$upiId&pn=Restaurant',
                        version: QrVersions.auto,
                        size: 180,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Scan QR or pay to',
                    style: TextStyle(fontSize: 12, color: AppColors.mediumGray),
                  ),
                  const SizedBox(height: 4),
                  SelectableText(
                    upiId,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                      color: AppColors.primaryOrange,
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Once the guest has paid, confirm below to generate\n'
                    'and print the bill.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 11, color: AppColors.mediumGray),
                  ),
                ],
              ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx),
            child: const Text('Not Yet'),
          ),
          if (upiId.isNotEmpty)
            FilledButton.icon(
              onPressed: () {
                // Close the QR dialog, then run the same settle-and-print
                // flow "Settle Bill" uses, so confirming a UPI payment
                // goes straight to generating/printing the bill instead
                // of dropping back onto the payment-method screen.
                Navigator.pop(dialogCtx);
                onPaymentConfirmed();
              },
              icon: const Icon(Icons.check_circle_outline),
              label: const Text('Payment Received'),
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.accentGreen,
              ),
            ),
        ],
      ),
    );
  }

  void _showBillDialog() {
    final draft = _active;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: const [
            Icon(Icons.check_circle, color: AppColors.accentGreen, size: 28),
            SizedBox(width: 8),
            Text('Confirm Payment'),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Customer: ${draft.label} · ${draft.customerType}'),
            if (draft.customerPhone.trim().isNotEmpty)
              Text('Phone: ${draft.customerPhone.trim()}')
            else
              const Text(
                'No phone added — this visit won\'t be saved to Customers.',
                style: TextStyle(fontSize: 12, color: AppColors.mediumGray),
              ),
            Text('Items: ${draft.cart.length}'),
            Text('Payment: ${draft.paymentMethod}'),
            const Divider(),
            Text(
              'Total: ₹${draft.grandTotal.toStringAsFixed(2)}',
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 18,
                color: AppColors.primaryOrange,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton.icon(
            onPressed: () {
              Navigator.pop(ctx);
              _settleActiveDraft();
            },
            icon: const Icon(Icons.print),
            label: const Text('Settle Bill'),
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.primaryOrange,
            ),
          ),
        ],
      ),
    );
  }

  /// Builds the [Order] for the active draft, saves it, closes the draft,
  /// and opens the print/WhatsApp dispatch sheet. Shared by the manual
  /// "Settle Bill" button in [_showBillDialog] and by the UPI "Payment
  /// Received" confirmation, so paying via UPI goes straight to
  /// generating/printing the bill instead of requiring a second manual
  /// step afterward. [paymentMethodOverride] lets the UPI flow force
  /// 'UPI' even if `draft.paymentMethod` hasn't been rebuilt into this
  /// closure's scope yet.
  void _settleActiveDraft({String? paymentMethodOverride}) {
    final draft = _active;
    final draftIndex = _activeDraftIndex;
    final phone = draft.customerPhone.trim();
    final name = draft.label.trim().isEmpty
        ? 'Walk-in Guest'
        : draft.label.trim();
    final order = Order(
      billId: OrderService.instance.nextBillId,
      timestamp: DateTime.now(),
      tableNo: draft.label,
      amount: draft.grandTotal,
      status: OrderStatus.paid,
      items: List.from(draft.cart),
      customerType: draft.customerType,
      paymentMethod: paymentMethodOverride ?? draft.paymentMethod,
      customerName: name,
      customerPhone: phone,
    );
    OrderService.instance.addOrder(order);
    _finalizeAndDispatch(order, draftIndex, phone, name, draft.grandTotal);
  }

  /// Closes the draft and opens the print/WhatsApp action sheet for the
  /// freshly-created bill. The customer record itself is now created/
  /// updated automatically by OrderService.addOrder for every order
  /// source, so no separate upsert is needed here.
  void _finalizeAndDispatch(
    Order order,
    int draftIndex,
    String phone,
    String name,
    double amount,
  ) {
    _closeDraft(draftIndex);
    _showDispatchSheet(order, phone);
  }

  /// Bottom sheet offering to actually print (OS print dialog — works with
  /// any paired Bluetooth/USB/thermal printer) or send the bill on WhatsApp.
  void _showDispatchSheet(Order order, String phone) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                '${order.tableNo} · ₹${order.amount.toStringAsFixed(2)} settled',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
            ListTile(
              leading: const Icon(
                Icons.print_outlined,
                color: AppColors.primaryOrange,
              ),
              title: const Text('Print Bill'),
              subtitle: const Text('Opens the system print dialog'),
              onTap: () {
                Navigator.pop(ctx);
                ReceiptService.instance.printReceipt(order);
              },
            ),
            ListTile(
              leading: const Icon(Icons.chat, color: AppColors.accentGreen),
              title: const Text('Send on WhatsApp'),
              subtitle: Text(
                phone.isEmpty
                    ? 'No phone on file — opens chooser'
                    : 'To $phone',
              ),
              onTap: () {
                Navigator.pop(ctx);
                ReceiptService.instance.sendWhatsApp(order, phone: phone);
              },
            ),
            ListTile(
              leading: const Icon(Icons.share_outlined),
              title: const Text('Share PDF'),
              onTap: () {
                Navigator.pop(ctx);
                ReceiptService.instance.sharePdf(order);
              },
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  void _splitActiveBill() {
    final draft = _active;
    if (draft.cart.isEmpty) return;
    final draftIndex = _activeDraftIndex;
    showSplitBillDialog(
      context: context,
      billLabel: draft.label,
      items: List.from(draft.cart),
      grandTotal: draft.grandTotal,
      customerType: draft.customerType,
      onOrderCreated: (_) {},
      onAllSettled: () => _closeDraft(draftIndex),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isWide = MediaQuery.of(context).size.width > 700;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          'Create Bill',
          style: TextStyle(
            fontWeight: FontWeight.bold,
            color: AppDynamic.textPrimary(context),
          ),
        ),
        backgroundColor: AppDynamic.card(context),
        elevation: 1,
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(48),
          child: _buildDraftTabs(),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Chip(
              label: Text(
                '${_active.cart.length} items',
                style: const TextStyle(color: Colors.white, fontSize: 12),
              ),
              backgroundColor: AppColors.primaryOrange,
              padding: EdgeInsets.zero,
            ),
          ),
        ],
      ),
      body: isWide
          ? Row(
              children: [
                Expanded(flex: 6, child: _buildMenuPane()),
                Container(width: 1, color: AppDynamic.divider(context)),
                SizedBox(width: 360, child: _buildCartPane()),
              ],
            )
          : _buildMobileLayout(),
    );
  }

  // ─── Draft Tabs ────────────────────────────────────────────────────────────
  Widget _buildDraftTabs() {
    return Container(
      color: AppDynamic.card(context),
      height: 48,
      child: Row(
        children: [
          Expanded(
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              itemCount: _drafts.length,
              itemBuilder: (_, i) {
                final draft = _drafts[i];
                final isActive = i == _activeDraftIndex;
                return GestureDetector(
                  onTap: () => setState(() => _activeDraftIndex = i),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    margin: const EdgeInsets.only(right: 6),
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    decoration: BoxDecoration(
                      color: isActive
                          ? AppColors.primaryOrange
                          : AppDynamic.inputFill(context),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: isActive
                            ? AppColors.primaryOrange
                            : AppDynamic.divider(context),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          draft.label,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: isActive
                                ? Colors.white
                                : AppDynamic.textPrimary(context),
                          ),
                        ),
                        if (draft.cart.isNotEmpty) ...[
                          const SizedBox(width: 4),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 5,
                              vertical: 1,
                            ),
                            decoration: BoxDecoration(
                              color: isActive
                                  ? Colors.white.withOpacity(0.3)
                                  : AppColors.primaryOrange,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              '${draft.cart.length}',
                              style: TextStyle(
                                fontSize: 10,
                                color: isActive ? Colors.white : Colors.white,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                        const SizedBox(width: 6),
                        GestureDetector(
                          onTap: () => _closeDraft(i),
                          child: Icon(
                            Icons.close,
                            size: 14,
                            color: isActive
                                ? Colors.white70
                                : AppColors.mediumGray,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          // New draft "+" button
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: GestureDetector(
              onTap: _newDraft,
              child: Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: AppDynamic.tint(context),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: AppColors.primaryOrange),
                ),
                child: const Icon(
                  Icons.add,
                  size: 18,
                  color: AppColors.primaryOrange,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ─── Mobile layout ─────────────────────────────────────────────────────────
  Widget _buildMobileLayout() {
    return Column(
      children: [
        Expanded(child: _buildMenuPane()),
        if (_active.cart.isNotEmpty)
          Container(
            decoration: BoxDecoration(
              color: AppDynamic.card(context),
              boxShadow: [
                BoxShadow(
                  color: Colors.black12,
                  blurRadius: 10,
                  offset: const Offset(0, -4),
                ),
              ],
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(20),
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        '${_active.cart.length} items · ₹${_active.subtotal.toStringAsFixed(2)}',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      TextButton(
                        onPressed: _showCartBottomSheet,
                        child: const Text(
                          'View Cart',
                          style: TextStyle(color: AppColors.primaryOrange),
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  child: FilledButton.icon(
                    onPressed: _showBillDialog,
                    icon: const Icon(Icons.bolt),
                    label: Text(
                      'GENERATE BILL · ₹${_active.grandTotal.toStringAsFixed(2)}',
                    ),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.primaryOrange,
                      minimumSize: const Size(double.infinity, 50),
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  void _showCartBottomSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => StatefulBuilder(
        builder: (ctx, setModalState) => DraggableScrollableSheet(
          initialChildSize: 0.7,
          maxChildSize: 0.95,
          minChildSize: 0.4,
          expand: false,
          builder: (_, controller) => _buildCartPane(
            scrollController: controller,
            modalSetState: setModalState,
          ),
        ),
      ),
    );
  }

  // ─── Menu Pane ─────────────────────────────────────────────────────────────
  Widget _buildMenuPane() {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
          child: TextField(
            onChanged: (v) => setState(() => _searchQuery = v),
            decoration: InputDecoration(
              hintText: 'Search food...',
              prefixIcon: const Icon(Icons.search),
              contentPadding: const EdgeInsets.symmetric(vertical: 0),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              fillColor: AppDynamic.inputFill(context),
              filled: true,
            ),
          ),
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 38,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            itemCount: _categories.length,
            itemBuilder: (_, i) {
              final cat = _categories[i];
              final selected = cat == _selectedCategory;
              return Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  label: Text(cat),
                  selected: selected,
                  selectedColor: AppColors.primaryOrange,
                  labelStyle: TextStyle(
                    color: selected
                        ? Colors.white
                        : AppDynamic.textPrimary(context),
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                  ),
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
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  avatar: diet == 'All' ? null : VegDot(isVeg: diet == 'Veg'),
                  label: Text(diet, style: const TextStyle(fontSize: 12)),
                  selected: selected,
                  selectedColor: color,
                  labelStyle: TextStyle(
                    color: selected ? Colors.white : AppDynamic.textPrimary(context),
                    fontWeight: FontWeight.w600,
                    fontSize: 12,
                  ),
                  onSelected: (_) => setState(() => _selectedDiet = diet),
                ),
              );
            }).toList(),
          ),
        ),
        const SizedBox(height: 10),
        Expanded(
          child: GridView.builder(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3,
              childAspectRatio: 0.85,
              crossAxisSpacing: 10,
              mainAxisSpacing: 10,
            ),
            itemCount: _filteredItems.length,
            itemBuilder: (_, i) => _FoodCard(
              item: _filteredItems[i],
              cartQty: _active.cart
                  .firstWhere(
                    (c) => c.item.id == _filteredItems[i].id,
                    orElse: () =>
                        CartItem(item: _filteredItems[i], quantity: 0),
                  )
                  .quantity,
              onAdd: () => _addToCart(_filteredItems[i]),
            ),
          ),
        ),
      ],
    );
  }

  // ─── Cart / Bill Summary Pane ───────────────────────────────────────────────
  Widget _buildCartPane({
    ScrollController? scrollController,
    StateSetter? modalSetState,
  }) {
    final draft = _active;

    void rebuildBoth(VoidCallback fn) {
      setState(fn);
      if (modalSetState != null) modalSetState(() {});
      _persistDrafts();
    }

    return Container(
      color: AppDynamic.card(context),
      child: Column(
        children: [
          // Header row
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Bill Summary',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: AppDynamic.textPrimary(context),
                  ),
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (draft.cart.isNotEmpty)
                      IconButton(
                        tooltip: 'Split Bill',
                        icon: const Icon(
                          Icons.call_split,
                          size: 18,
                          color: AppColors.primaryOrange,
                        ),
                        // NOTE: intentionally NOT wrapped in rebuildBoth().
                        // _splitActiveBill() calls showDialog() internally,
                        // and showDialog() pushes a new route/overlay entry.
                        // Doing that from inside setState()'s callback made
                        // Flutter start inserting the dialog's route while
                        // this widget (and the bottom sheet, via
                        // modalSetState) were still mid-rebuild, which is
                        // what caused the "Cannot hit test a render box
                        // with no size" crash when tapping this button.
                        // showSplitBillDialog's own onAllSettled callback
                        // already triggers the right setState once the
                        // dialog is actually done, so no extra rebuild is
                        // needed here.
                        onPressed: _splitActiveBill,
                      ),
                    DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        value: draft.customerType,
                        isDense: true,
                        icon: const Icon(
                          Icons.arrow_drop_down,
                          size: 16,
                          color: AppColors.primaryOrange,
                        ),
                        style: const TextStyle(
                          fontSize: 13,
                          color: AppColors.mediumGray,
                          fontFamily: 'Inter',
                        ),
                        items: _customerTypes
                            .map(
                              (t) => DropdownMenuItem(
                                value: t,
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(
                                      Icons.person_outline,
                                      size: 14,
                                      color: AppColors.mediumGray,
                                    ),
                                    const SizedBox(width: 4),
                                    Text(t),
                                  ],
                                ),
                              ),
                            )
                            .toList(),
                        onChanged: (v) {
                          if (v != null)
                            rebuildBoth(() => draft.customerType = v);
                        },
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const Divider(height: 1),

          // Draft label editor
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: Row(
              children: [
                const Icon(
                  Icons.label_outline,
                  size: 14,
                  color: AppColors.mediumGray,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: TextFormField(
                    initialValue: draft.label,
                    style: TextStyle(
                      fontSize: 13,
                      color: AppDynamic.textPrimary(context),
                    ),
                    decoration: const InputDecoration(
                      isDense: true,
                      border: InputBorder.none,
                      hintText: 'Customer / Table name',
                      hintStyle: TextStyle(
                        color: AppColors.mediumGray,
                        fontSize: 13,
                      ),
                    ),
                    onChanged: (v) => rebuildBoth(
                      () => draft.label = v.isEmpty ? draft.label : v,
                    ),
                  ),
                ),
                const Icon(Icons.edit, size: 12, color: AppColors.mediumGray),
              ],
            ),
          ),

          // Customer phone editor — links this bill to a Customer profile
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
            child: Row(
              children: [
                const Icon(
                  Icons.phone_outlined,
                  size: 14,
                  color: AppColors.mediumGray,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: TextFormField(
                    key: ValueKey('phone-${draft.id}'),
                    initialValue: draft.customerPhone,
                    keyboardType: TextInputType.phone,
                    style: TextStyle(
                      fontSize: 13,
                      color: AppDynamic.textPrimary(context),
                    ),
                    decoration: const InputDecoration(
                      isDense: true,
                      border: InputBorder.none,
                      hintText: 'Phone (optional, saves to Customers)',
                      hintStyle: TextStyle(
                        color: AppColors.mediumGray,
                        fontSize: 13,
                      ),
                    ),
                    onChanged: (v) =>
                        rebuildBoth(() => draft.customerPhone = v),
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1),

          // Cart items
          Expanded(
            child: draft.cart.isEmpty
                ? Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: const [
                        Icon(
                          Icons.shopping_cart_outlined,
                          size: 48,
                          color: AppColors.mediumGray,
                        ),
                        SizedBox(height: 8),
                        Text(
                          'Cart is empty',
                          style: TextStyle(color: AppColors.mediumGray),
                        ),
                        Text(
                          'Add items from menu',
                          style: TextStyle(
                            fontSize: 12,
                            color: AppColors.mediumGray,
                          ),
                        ),
                      ],
                    ),
                  )
                : ListView.builder(
                    controller: scrollController,
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    itemCount: draft.cart.length,
                    itemBuilder: (_, i) => _CartRow(
                      cartItem: draft.cart[i],
                      index: i + 1,
                      onIncrease: () => rebuildBoth(() {
                        draft.cart[i].quantity++;
                      }),
                      onDecrease: () => rebuildBoth(() {
                        draft.cart[i].quantity--;
                        if (draft.cart[i].quantity <= 0) draft.cart.removeAt(i);
                      }),
                    ),
                  ),
          ),

          // Totals
          Container(
            margin: const EdgeInsets.all(12),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppDynamic.tint(context),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Total',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                ),
                Text(
                  '₹${draft.grandTotal.toStringAsFixed(2)}',
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 20,
                    color: AppColors.primaryOrange,
                  ),
                ),
              ],
            ),
          ),

          // Payment method
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: _paymentMethods.map((pm) {
                final selected = pm == draft.paymentMethod;
                return Expanded(
                  child: GestureDetector(
                    onTap: () async {
                      rebuildBoth(() => draft.paymentMethod = pm);
                      if (pm == 'UPI') {
                        await SettingsService.instance.ready;
                        final upiId = SettingsService.instance.getString(
                          'upi_id',
                        );
                        if (!mounted) return;
                        _showUpiDialog(
                          upiId,
                          onPaymentConfirmed: () =>
                              _settleActiveDraft(paymentMethodOverride: 'UPI'),
                        );
                      }
                    },
                    child: Container(
                      margin: const EdgeInsets.symmetric(horizontal: 3),
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      decoration: BoxDecoration(
                        color: selected
                            ? AppColors.primaryOrange
                            : AppDynamic.inputFill(context),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: selected
                              ? AppColors.primaryOrange
                              : AppDynamic.divider(context),
                        ),
                      ),
                      child: Column(
                        children: [
                          Text(
                            pm == 'UPI' ? '🟢' : '💵',
                            style: const TextStyle(fontSize: 16),
                          ),
                          Text(
                            pm,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: selected
                                  ? Colors.white
                                  : AppDynamic.textPrimary(context),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),

          const SizedBox(height: 10),

          // Generate Bill Button
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
            child: FilledButton.icon(
              onPressed: draft.cart.isEmpty ? null : _showBillDialog,
              icon: const Icon(Icons.bolt),
              label: const Text(
                'GENERATE & PRINT BILL',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.primaryOrange,
                minimumSize: const Size(double.infinity, 52),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Sub-widgets (unchanged) ─────────────────────────────────────────────────
class _FoodCard extends StatelessWidget {
  final MenuItem item;
  final int cartQty;
  final VoidCallback onAdd;
  const _FoodCard({
    required this.item,
    required this.cartQty,
    required this.onAdd,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onAdd,
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: Stack(
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: Container(
                    color: AppDynamic.tint(context),
                    width: double.infinity,
                    child: (item.imageBase64 != null &&
                            item.imageBase64!.isNotEmpty)
                        ? Image.memory(
                            base64Decode(item.imageBase64!),
                            fit: BoxFit.cover,
                            width: double.infinity,
                            height: double.infinity,
                            errorBuilder: (_, __, ___) => Center(
                              child: Text(item.emoji,
                                  style: const TextStyle(fontSize: 36)),
                            ),
                          )
                        : Center(
                            child: Text(
                              item.emoji,
                              style: const TextStyle(fontSize: 36),
                            ),
                          ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          VegDot(isVeg: item.isVeg, size: 10),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              item.name,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                      Text(
                        '₹${item.price.toStringAsFixed(2)}',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                          color: AppColors.primaryOrange,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            Positioned(
              top: 6,
              right: 6,
              child: Container(
                width: 26,
                height: 26,
                decoration: BoxDecoration(
                  color: cartQty > 0
                      ? AppColors.accentGreen
                      : AppColors.primaryOrange,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black26,
                      blurRadius: 4,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: cartQty > 0
                    ? Center(
                        child: Text(
                          '$cartQty',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      )
                    : const Icon(Icons.add, color: Colors.white, size: 16),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CartRow extends StatelessWidget {
  final CartItem cartItem;
  final int index;
  final VoidCallback onIncrease, onDecrease;
  const _CartRow({
    required this.cartItem,
    required this.index,
    required this.onIncrease,
    required this.onDecrease,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Row(
        children: [
          Text(
            '$index.',
            style: const TextStyle(color: AppColors.mediumGray, fontSize: 12),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              cartItem.item.name,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          Row(
            children: [
              _QtyBtn(icon: Icons.remove, onTap: onDecrease),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Text(
                  '${cartItem.quantity}',
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                  ),
                ),
              ),
              _QtyBtn(icon: Icons.add, onTap: onIncrease),
            ],
          ),
          const SizedBox(width: 10),
          Text(
            '₹${cartItem.total.toStringAsFixed(2)}',
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
          ),
        ],
      ),
    );
  }
}

class _QtyBtn extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  const _QtyBtn({required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 24,
        height: 24,
        decoration: BoxDecoration(
          color: AppColors.primaryOrange.withOpacity(0.1),
          shape: BoxShape.circle,
          border: Border.all(color: AppColors.primaryOrange.withOpacity(0.4)),
        ),
        child: Icon(icon, size: 14, color: AppColors.primaryOrange),
      ),
    );
  }
}

class _TotalRow extends StatelessWidget {
  final String label, value;
  const _TotalRow(this.label, this.value);

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 13, color: AppColors.mediumGray),
        ),
        Text(
          value,
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
        ),
      ],
    );
  }
}
