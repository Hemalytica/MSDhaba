import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../models/models.dart';
import '../services/order_service.dart';
import '../services/customer_service.dart';
import '../services/receipt_service.dart';
import 'customer_screen.dart';

class OrderHistoryScreen extends StatefulWidget {
  const OrderHistoryScreen({super.key});

  @override
  State<OrderHistoryScreen> createState() => _OrderHistoryScreenState();
}

class _OrderHistoryScreenState extends State<OrderHistoryScreen> {
  String _searchQuery = '';
  OrderStatus? _filterStatus;

  List<Order> _filtered(List<Order> orders) => orders.where((o) {
        final q = _searchQuery.toLowerCase();
        final matchSearch = o.billId.toLowerCase().contains(q) ||
            o.tableNo.toLowerCase().contains(q) ||
            o.customerName.toLowerCase().contains(q) ||
            o.customerPhone.contains(_searchQuery);
        final matchStatus = _filterStatus == null || o.status == _filterStatus;
        return matchSearch && matchStatus;
      }).toList();

  Color _statusColor(OrderStatus s) {
    switch (s) {
      case OrderStatus.paid:
        return AppColors.accentGreen;
      case OrderStatus.pending:
        return AppColors.primaryOrange;
      case OrderStatus.cancelled:
        return AppColors.errorRed;
    }
  }

  String _statusLabel(OrderStatus s) {
    switch (s) {
      case OrderStatus.paid:
        return 'Paid';
      case OrderStatus.pending:
        return 'Pending';
      case OrderStatus.cancelled:
        return 'Cancelled';
    }
  }

  String _formatTime(DateTime dt) {
    final now = DateTime.now();
    final diff = now.difference(dt);
    if (diff.inSeconds < 60) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    return '${dt.day}/${dt.month}/${dt.year}';
  }

  void _showReceiptModal(Order order) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => DraggableScrollableSheet(
        initialChildSize: 0.6,
        maxChildSize: 0.92,
        minChildSize: 0.4,
        expand: false,
        builder: (_, controller) => SingleChildScrollView(
          controller: controller,
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              children: [
                Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 20),
                  decoration: BoxDecoration(
                    color: AppDynamic.divider(context),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                // Receipt header
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: AppDynamic.tint(context),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    children: [
                      const ClipRRect(
                        borderRadius: BorderRadius.all(Radius.circular(9)),
                        child: Image(
                          image: AssetImage('assets/images/logo_icon.png'),
                          width: 36,
                          height: 36,
                        ),
                      ),
                      const SizedBox(height: 8),
                      const Text('MSDhaba',
                          style: TextStyle(
                              fontWeight: FontWeight.bold, fontSize: 18)),
                      const Text('Smart Billing for Smart Restaurants',
                          style: TextStyle(
                              fontSize: 11, color: AppColors.mediumGray)),
                      const Divider(height: 20),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(order.billId,
                              style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.primaryOrange)),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color:
                                  _statusColor(order.status).withOpacity(0.15),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              _statusLabel(order.status),
                              style: TextStyle(
                                  color: _statusColor(order.status),
                                  fontWeight: FontWeight.bold,
                                  fontSize: 12),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(order.tableNo,
                              style: const TextStyle(
                                  color: AppColors.mediumGray, fontSize: 13)),
                          Text(_formatTime(order.timestamp),
                              style: const TextStyle(
                                  color: AppColors.mediumGray, fontSize: 13)),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('${order.customerType} · ${order.paymentMethod}',
                              style: const TextStyle(
                                  color: AppColors.mediumGray, fontSize: 12)),
                        ],
                      ),
                      if (order.customerPhone.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                '${order.customerName} · ${order.customerPhone}',
                                style: const TextStyle(
                                    color: AppColors.mediumGray, fontSize: 12),
                              ),
                            ),
                            if (CustomerService.instance
                                    .byPhone(order.customerPhone) !=
                                null)
                              InkWell(
                                onTap: () {
                                  Navigator.pop(context);
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) => CustomerScreen(
                                          initialSearch: order.customerPhone),
                                    ),
                                  );
                                },
                                child: const Text(
                                  'View Customer',
                                  style: TextStyle(
                                      color: AppColors.primaryOrange,
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                // Actual cart items
                if (order.items.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 8),
                    child: Text('No item details available',
                        style: TextStyle(color: AppColors.mediumGray)),
                  )
                else
                  ...order.items.map((ci) => _ReceiptRow(
                        ci.item.name,
                        'x${ci.quantity}',
                        '₹${ci.total.toStringAsFixed(2)}',
                        bold: false,
                      )),

                const Divider(height: 20),
                _ReceiptRow('Total', '', '₹${order.amount.toStringAsFixed(2)}',
                    bold: true, color: AppColors.primaryOrange),

                const SizedBox(height: 20),

                // Status actions for pending orders
                if (order.status == OrderStatus.pending) ...[
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () {
                            OrderService.instance.updateStatus(
                                order.billId, OrderStatus.cancelled);
                            Navigator.pop(context);
                          },
                          icon: const Icon(Icons.cancel_outlined,
                              color: AppColors.errorRed),
                          label: const Text('Cancel',
                              style: TextStyle(color: AppColors.errorRed)),
                          style: OutlinedButton.styleFrom(
                              side:
                                  const BorderSide(color: AppColors.errorRed)),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: () {
                            OrderService.instance
                                .updateStatus(order.billId, OrderStatus.paid);
                            Navigator.pop(context);
                          },
                          icon: const Icon(Icons.check_circle_outline),
                          label: const Text('Mark Paid'),
                          style: FilledButton.styleFrom(
                              backgroundColor: AppColors.accentGreen,
                              minimumSize: const Size(0, 44)),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                ],

                FilledButton.icon(
                  onPressed: () => ReceiptService.instance.printReceipt(order),
                  icon: const Icon(Icons.print_outlined),
                  label: const Text('Reprint Receipt'),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.primaryOrange,
                    minimumSize: const Size(double.infinity, 48),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<List<Order>>(
      valueListenable: OrderService.instance.orders,
      builder: (context, orders, _) {
        final filtered = _filtered(orders);
        final paidCount =
            orders.where((o) => o.status == OrderStatus.paid).length;
        final pendingCount =
            orders.where((o) => o.status == OrderStatus.pending).length;
        final revenue = OrderService.instance.totalRevenue;

        return Scaffold(
          appBar: AppBar(
            title: Text('Order History',
                style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: AppDynamic.textPrimary(context))),
            backgroundColor: AppDynamic.card(context),
            elevation: 1,
            actions: [
              // Live indicator
              Padding(
                padding: const EdgeInsets.only(right: 16),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: const BoxDecoration(
                        color: AppColors.accentGreen,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 4),
                    const Text('Live',
                        style: TextStyle(
                            color: AppColors.accentGreen,
                            fontSize: 12,
                            fontWeight: FontWeight.w600)),
                  ],
                ),
              ),
            ],
          ),
          body: Column(
            children: [
              // Summary Bar
              Container(
                color: AppDynamic.card(context),
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    _SummaryChip(
                        label: 'Total',
                        value: '${orders.length}',
                        color: AppDynamic.textPrimary(context)),
                    const SizedBox(width: 8),
                    _SummaryChip(
                        label: 'Paid',
                        value: '$paidCount',
                        color: AppColors.accentGreen),
                    const SizedBox(width: 8),
                    _SummaryChip(
                        label: 'Pending',
                        value: '$pendingCount',
                        color: AppColors.primaryOrange),
                    const Spacer(),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        const Text('Revenue',
                            style: TextStyle(
                                fontSize: 11, color: AppColors.mediumGray)),
                        Text('₹${revenue.toStringAsFixed(2)}',
                            style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                color: AppColors.accentGreen,
                                fontSize: 15)),
                      ],
                    ),
                  ],
                ),
              ),

              // Search & Filter
              Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        onChanged: (v) => setState(() => _searchQuery = v),
                        decoration: InputDecoration(
                          hintText: 'Search by Bill ID or Table...',
                          prefixIcon: const Icon(Icons.search, size: 20),
                          contentPadding:
                              const EdgeInsets.symmetric(vertical: 0),
                          border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12)),
                          fillColor: AppDynamic.inputFill(context),
                          filled: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    PopupMenuButton<String>(
                      icon: Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: _filterStatus != null
                              ? AppColors.primaryOrange
                              : AppDynamic.card(context),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                              color: _filterStatus != null
                                  ? AppColors.primaryOrange
                                  : AppDynamic.divider(context)),
                        ),
                        child: Icon(Icons.filter_list,
                            color: _filterStatus != null
                                ? Colors.white
                                : AppDynamic.textPrimary(context)),
                      ),
                      itemBuilder: (_) => [
                        const PopupMenuItem(value: 'all', child: Text('All')),
                        const PopupMenuItem(value: 'paid', child: Text('Paid')),
                        const PopupMenuItem(
                            value: 'pending', child: Text('Pending')),
                        const PopupMenuItem(
                            value: 'cancelled', child: Text('Cancelled')),
                      ],
                      onSelected: (v) => setState(() {
                        switch (v) {
                          case 'all':
                            _filterStatus = null;
                            break;
                          case 'paid':
                            _filterStatus = OrderStatus.paid;
                            break;
                          case 'pending':
                            _filterStatus = OrderStatus.pending;
                            break;
                          case 'cancelled':
                            _filterStatus = OrderStatus.cancelled;
                            break;
                        }
                      }),
                    ),
                  ],
                ),
              ),

              // Order List
              Expanded(
                child: filtered.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.receipt_long_outlined,
                                size: 48, color: AppColors.mediumGray),
                            const SizedBox(height: 8),
                            Text(
                                _searchQuery.isEmpty && _filterStatus == null
                                    ? 'No orders yet'
                                    : 'No matching orders',
                                style: const TextStyle(
                                    color: AppColors.mediumGray)),
                          ],
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        itemCount: filtered.length,
                        itemBuilder: (_, i) {
                          final order = filtered[i];
                          final statusColor = _statusColor(order.status);
                          return AnimatedContainer(
                            duration: const Duration(milliseconds: 400),
                            child: Card(
                              margin: const EdgeInsets.only(bottom: 8),
                              elevation: 1,
                              child: InkWell(
                                borderRadius: BorderRadius.circular(12),
                                onTap: () => _showReceiptModal(order),
                                child: Padding(
                                  padding: const EdgeInsets.all(14),
                                  child: Row(
                                    children: [
                                      Container(
                                        width: 44,
                                        height: 44,
                                        decoration: BoxDecoration(
                                          color: statusColor.withOpacity(0.1),
                                          borderRadius:
                                              BorderRadius.circular(10),
                                        ),
                                        child: Icon(
                                          order.status == OrderStatus.paid
                                              ? Icons.check_circle_outline
                                              : order.status ==
                                                      OrderStatus.pending
                                                  ? Icons.pending_outlined
                                                  : Icons.cancel_outlined,
                                          color: statusColor,
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              children: [
                                                Text(order.billId,
                                                    style: const TextStyle(
                                                        fontWeight:
                                                            FontWeight.bold,
                                                        fontSize: 14)),
                                              ],
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                                '${order.tableNo} · ${order.customerType} · ${_formatTime(order.timestamp)}',
                                                style: const TextStyle(
                                                    fontSize: 12,
                                                    color:
                                                        AppColors.mediumGray)),
                                          ],
                                        ),
                                      ),
                                      Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.end,
                                        children: [
                                          Text(
                                              '₹${order.amount.toStringAsFixed(2)}',
                                              style: const TextStyle(
                                                  fontWeight: FontWeight.bold,
                                                  fontSize: 15)),
                                          const SizedBox(height: 4),
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                                horizontal: 8, vertical: 3),
                                            decoration: BoxDecoration(
                                              color:
                                                  statusColor.withOpacity(0.12),
                                              borderRadius:
                                                  BorderRadius.circular(8),
                                            ),
                                            child: Text(
                                              _statusLabel(order.status),
                                              style: TextStyle(
                                                  color: statusColor,
                                                  fontWeight: FontWeight.bold,
                                                  fontSize: 11),
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(width: 4),
                                      Icon(Icons.chevron_right,
                                          color: AppColors.mediumGray,
                                          size: 18),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _SummaryChip extends StatelessWidget {
  final String label, value;
  final Color color;

  const _SummaryChip(
      {required this.label, required this.value, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        children: [
          Text(value,
              style: TextStyle(
                  color: color, fontWeight: FontWeight.bold, fontSize: 16)),
          Text(label,
              style: TextStyle(color: color.withOpacity(0.8), fontSize: 10)),
        ],
      ),
    );
  }
}

class _ReceiptRow extends StatelessWidget {
  final String label, qty, value;
  final bool bold;
  final Color? color;

  const _ReceiptRow(this.label, this.qty, this.value,
      {this.bold = true, this.color});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(label,
                style: TextStyle(
                    fontWeight: bold ? FontWeight.bold : FontWeight.normal,
                    fontSize: 13,
                    color: color)),
          ),
          if (qty.isNotEmpty)
            Text(qty,
                style:
                    const TextStyle(fontSize: 13, color: AppColors.mediumGray)),
          const SizedBox(width: 16),
          Text(value,
              style: TextStyle(
                  fontWeight: bold ? FontWeight.bold : FontWeight.normal,
                  fontSize: bold ? 15 : 13,
                  color: color ?? AppDynamic.textPrimary(context))),
        ],
      ),
    );
  }
}
