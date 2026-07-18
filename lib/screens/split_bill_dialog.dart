import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../models/models.dart';
import '../services/order_service.dart';
import '../services/receipt_service.dart';

/// One share of a split bill.
class _Share {
  String label;
  double amount;
  String paymentMethod;
  bool paid;
  _Share(this.label, this.amount,
      {this.paymentMethod = 'Cash', this.paid = false});
}

/// Shows the Split Bill dialog for a finished cart (table or draft bill).
/// On confirm, creates one [Order] per share (tagged with its split label)
/// and notifies the caller via [onOrderCreated]/[onAllSettled] so it can
/// free the table / close the draft.
Future<void> showSplitBillDialog({
  required BuildContext context,
  required String billLabel, // table/customer name
  required List<CartItem> items,
  required double grandTotal,
  required void Function(Order order) onOrderCreated,
  required VoidCallback onAllSettled,
  String customerType = 'Walk-in',
}) async {
  await showDialog(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => _SplitBillSheet(
      billLabel: billLabel,
      items: items,
      grandTotal: grandTotal,
      onOrderCreated: onOrderCreated,
      onAllSettled: onAllSettled,
      customerType: customerType,
    ),
  );
}

class _SplitBillSheet extends StatefulWidget {
  final String billLabel;
  final List<CartItem> items;
  final double grandTotal;
  final void Function(Order order) onOrderCreated;
  final VoidCallback onAllSettled;
  final String customerType;

  const _SplitBillSheet({
    required this.billLabel,
    required this.items,
    required this.grandTotal,
    required this.onOrderCreated,
    required this.onAllSettled,
    required this.customerType,
  });

  @override
  State<_SplitBillSheet> createState() => _SplitBillSheetState();
}

class _SplitBillSheetState extends State<_SplitBillSheet> {
  int _splitCount = 2;
  bool _custom = false;
  List<_Share> _shares = [];
  final List<TextEditingController> _customCtrls = [];
  final List<String> _paymentMethods = ['Cash', 'Card', 'UPI'];

  @override
  void initState() {
    super.initState();
    _buildEqualShares(2);
  }

  void _buildEqualShares(int n) {
    final each = widget.grandTotal / n;
    _shares = List.generate(
      n,
      (i) => _Share('Guest ${i + 1}', double.parse(each.toStringAsFixed(2))),
    );
    // Adjust the last share so the sum exactly matches the grand total
    // (avoids rounding-error mismatches across shares).
    final sum = _shares.fold<double>(0, (s, x) => s + x.amount);
    final diff = widget.grandTotal - sum;
    _shares.last.amount =
        double.parse((_shares.last.amount + diff).toStringAsFixed(2));
    _custom = false;
    _syncCustomControllers();
  }

  void _syncCustomControllers() {
    for (final c in _customCtrls) {
      c.dispose();
    }
    _customCtrls.clear();
    for (final s in _shares) {
      _customCtrls
          .add(TextEditingController(text: s.amount.toStringAsFixed(2)));
    }
  }

  void _switchToCustom() {
    setState(() {
      _custom = true;
    });
  }

  void _addCustomShare() {
    setState(() {
      _shares.add(_Share('Guest ${_shares.length + 1}', 0));
      _customCtrls.add(TextEditingController(text: '0.00'));
      _custom = true;
    });
  }

  void _removeShare(int i) {
    if (_shares.length <= 2) return;
    setState(() {
      _shares.removeAt(i);
      _customCtrls.removeAt(i).dispose();
    });
  }

  double get _customSum => _custom
      ? _customCtrls.fold<double>(
          0, (s, c) => s + (double.tryParse(c.text) ?? 0))
      : _shares.fold<double>(0, (s, x) => s + x.amount);

  bool get _customValid =>
      !_custom || (_customSum - widget.grandTotal).abs() < 0.01;

  @override
  void dispose() {
    for (final c in _customCtrls) {
      c.dispose();
    }
    super.dispose();
  }

  Order _settleShare(_Share share, int index) {
    final order = Order(
      billId: OrderService.instance.nextBillId,
      timestamp: DateTime.now(),
      tableNo: widget.billLabel,
      amount: share.amount,
      status: OrderStatus.paid,
      items: widget.items, // full item list referenced for kitchen/audit trail
      customerType: widget.customerType,
      paymentMethod: share.paymentMethod,
      customerName: share.label,
      splitLabel: 'Split ${index + 1}/${_shares.length}',
    );
    OrderService.instance.addOrder(order);
    widget.onOrderCreated(order);
    return order;
  }

  @override
  Widget build(BuildContext context) {
    if (_custom) {
      for (var i = 0; i < _shares.length; i++) {
        _shares[i].amount = double.tryParse(_customCtrls[i].text) ?? 0;
      }
    }
    final allPaid = _shares.every((s) => s.paid);

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420, maxHeight: 640),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.call_split, color: AppColors.primaryOrange),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text('Split Bill · ${widget.billLabel}',
                        style: const TextStyle(
                            fontSize: 16, fontWeight: FontWeight.bold)),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text('Total: ₹${widget.grandTotal.toStringAsFixed(2)}',
                  style: const TextStyle(
                      color: AppColors.primaryOrange,
                      fontWeight: FontWeight.bold)),
              const SizedBox(height: 12),
              // Split-count selector
              Wrap(
                spacing: 8,
                children: [
                  for (final n in [2, 3, 4])
                    ChoiceChip(
                      label: Text('$n'),
                      selected: !_custom && _splitCount == n,
                      onSelected: (_) => setState(() {
                        _splitCount = n;
                        _buildEqualShares(n);
                      }),
                    ),
                  ActionChip(
                    avatar: const Icon(Icons.tune, size: 16),
                    label: const Text('Custom'),
                    backgroundColor: _custom
                        ? AppColors.primaryOrange.withOpacity(0.15)
                        : null,
                    onPressed: _switchToCustom,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Padding(
                padding: const EdgeInsets.only(right: 4),
                child: Row(
                  children: [
                    const Expanded(flex: 3, child: SizedBox()),
                    const SizedBox(width: 8),
                    const Expanded(flex: 2, child: SizedBox()),
                    const SizedBox(width: 8),
                    const SizedBox(width: 90), // matches DropdownButton width
                    const SizedBox(
                      width: 72,
                      child: Text('Paid?',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: AppColors.mediumGray)),
                    ),
                  ],
                ),
              ),
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: _shares.length,
                  separatorBuilder: (_, __) => const Divider(height: 16),
                  itemBuilder: (_, i) {
                    final s = _shares[i];
                    return Row(
                      children: [
                        Expanded(
                          flex: 3,
                          child: TextFormField(
                            initialValue: s.label,
                            decoration: const InputDecoration(
                              isDense: true,
                              labelText: 'Name',
                            ),
                            onChanged: (v) => s.label = v,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          flex: 2,
                          child: _custom
                              ? TextFormField(
                                  controller: _customCtrls[i],
                                  keyboardType:
                                      const TextInputType.numberWithOptions(
                                          decimal: true),
                                  decoration: const InputDecoration(
                                    isDense: true,
                                    prefixText: '₹',
                                    labelText: 'Amount',
                                  ),
                                  onChanged: (_) => setState(() {}),
                                )
                              : Text('₹${s.amount.toStringAsFixed(2)}',
                                  style: const TextStyle(
                                      fontWeight: FontWeight.bold)),
                        ),
                        const SizedBox(width: 8),
                        DropdownButton<String>(
                          value: s.paymentMethod,
                          isDense: true,
                          underline: const SizedBox(),
                          items: _paymentMethods
                              .map((p) =>
                                  DropdownMenuItem(value: p, child: Text(p)))
                              .toList(),
                          onChanged: (v) =>
                              setState(() => s.paymentMethod = v ?? 'Cash'),
                        ),
                        SizedBox(
                          width: 72,
                          child: InkWell(
                            borderRadius: BorderRadius.circular(8),
                            onTap: () => setState(() => s.paid = !s.paid),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Checkbox(
                                  value: s.paid,
                                  activeColor: AppColors.accentGreen,
                                  onChanged: (v) =>
                                      setState(() => s.paid = v ?? false),
                                ),
                                Text(
                                  s.paid ? 'Paid' : 'Unpaid',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: s.paid
                                        ? AppColors.accentGreen
                                        : AppColors.errorRed,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        if (_custom && _shares.length > 2)
                          IconButton(
                            icon: const Icon(Icons.close, size: 16),
                            onPressed: () => _removeShare(i),
                          ),
                      ],
                    );
                  },
                ),
              ),
              if (_custom)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Row(
                    children: [
                      TextButton.icon(
                        onPressed: _addCustomShare,
                        icon: const Icon(Icons.add, size: 16),
                        label: const Text('Add person'),
                      ),
                      const Spacer(),
                      Text(
                        _customValid
                            ? 'Matches total ✓'
                            : 'Sum ₹${_customSum.toStringAsFixed(2)} ≠ ₹${widget.grandTotal.toStringAsFixed(2)}',
                        style: TextStyle(
                          fontSize: 12,
                          color: _customValid
                              ? AppColors.accentGreen
                              : AppColors.errorRed,
                        ),
                      ),
                    ],
                  ),
                ),
              if (!allPaid)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Row(
                    children: [
                      const Icon(Icons.info_outline,
                          size: 14, color: AppColors.errorRed),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          'Tick "Paid" for every guest to enable Settle & Close Bill.',
                          style: const TextStyle(
                              fontSize: 12, color: AppColors.errorRed),
                        ),
                      ),
                      TextButton(
                        onPressed: () => setState(() {
                          for (final s in _shares) {
                            s.paid = true;
                          }
                        }),
                        child: const Text('Mark all paid'),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 8),
              Row(
                children: [
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Cancel'),
                  ),
                  const Spacer(),
                  Flexible(
                    child: Text(
                      '${_shares.where((s) => s.paid).length}/${_shares.length} paid',
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: allPaid
                              ? AppColors.accentGreen
                              : AppColors.errorRed),
                    ),
                  ),
                  const SizedBox(width: 12),
                  // Wrapped in Flexible: a Row lays out non-flex children
                  // (like this button) with an UNBOUNDED main-axis width
                  // constraint by design (it measures each inflexible
                  // child's natural size before handing remaining space to
                  // Spacer/Expanded). FilledButton.icon's label normally
                  // tolerates that fine, but on narrow viewports (e.g. a
                  // docked DevTools panel shrinking the browser content
                  // area) this combination has thrown "BoxConstraints
                  // forces an infinite width" here. Flexible forces the Row
                  // to give this child a genuinely bounded max width
                  // instead, which resolves it regardless of viewport size.
                  Flexible(
                    child: FilledButton.icon(
                    onPressed: (!allPaid || !_customValid)
                        ? null
                        : () async {
                            final List<Order> created = [];
                            for (var i = 0; i < _shares.length; i++) {
                              created.add(_settleShare(_shares[i], i));
                            }
                            // Close this dialog BEFORE mutating table state.
                            // onAllSettled() (closeTableAfterSplit) notifies
                            // TableService.instance.tables, which rebuilds
                            // TableDetailScreen's whole Scaffold (via its
                            // ValueListenableBuilder), including the
                            // bottomNavigationBar. If that rebuild happens
                            // while this Dialog route is still on top /
                            // mid-transition, Flutter ends up hit-testing
                            // against a render tree that changed shape out
                            // from under it, which is what caused the
                            // "Cannot hit test a render box with no size"
                            // crash when tapping Settle & Close Bill. Popping
                            // first, then settling on the next frame, avoids
                            // the race - same fix pattern already used for
                            // create_bill_screen.dart's Split Bill button.
                            final rootContext =
                                Navigator.of(context, rootNavigator: true)
                                    .context;
                            if (context.mounted) Navigator.pop(context);
                            WidgetsBinding.instance.addPostFrameCallback((_) {
                              widget.onAllSettled();
                              if (created.isNotEmpty &&
                                  rootContext.mounted) {
                                _showPostSplitActions(rootContext, created);
                              }
                            });
                          },
                      icon: const Icon(Icons.check_circle),
                      label: const Text('Settle & Close Bill',
                          overflow: TextOverflow.ellipsis),
                      style: FilledButton.styleFrom(
                          backgroundColor: AppColors.accentGreen),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showPostSplitActions(BuildContext context, List<Order> orders) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('Bill split into shares — print or share receipts',
                  style: TextStyle(fontWeight: FontWeight.bold)),
            ),
            for (final o in orders)
              ListTile(
                leading: const Icon(Icons.receipt_long_outlined),
                title:
                    Text('${o.customerName} — ₹${o.amount.toStringAsFixed(2)}'),
                subtitle: Text(o.splitLabel),
                trailing: Wrap(
                  spacing: 4,
                  children: [
                    IconButton(
                      icon: const Icon(Icons.print_outlined),
                      onPressed: () => ReceiptService.instance.printReceipt(o),
                    ),
                    IconButton(
                      icon: const Icon(Icons.chat),
                      onPressed: () => ReceiptService.instance.sendWhatsApp(o),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}
