import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../models/models.dart';
import '../services/customer_service.dart';
import '../services/order_service.dart';
import 'create_bill_screen.dart';

class CustomerScreen extends StatefulWidget {
  final String initialSearch;
  const CustomerScreen({super.key, this.initialSearch = ''});

  @override
  State<CustomerScreen> createState() => _CustomerScreenState();
}

class _CustomerScreenState extends State<CustomerScreen> {
  late String _search = widget.initialSearch;

  List<Customer> get _filtered =>
      CustomerService.instance.customers.value.where((c) {
        return c.name.toLowerCase().contains(_search.toLowerCase()) ||
            c.phone.contains(_search);
      }).toList()
        ..sort((a, b) => b.totalSpent.compareTo(a.totalSpent));

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Customers',
            style: TextStyle(
                fontWeight: FontWeight.bold,
                color: AppDynamic.textPrimary(context))),
        backgroundColor: AppDynamic.card(context),
        elevation: 1,
        actions: [
          IconButton(
            icon: const Icon(Icons.person_add_outlined,
                color: AppColors.primaryOrange),
            onPressed: () {},
          ),
        ],
      ),
      body: ValueListenableBuilder<List<Customer>>(
        valueListenable: CustomerService.instance.customers,
        builder: (context, customers, _) {
          final svc = CustomerService.instance;
          return Column(
            children: [
              // Summary Header
              Container(
                color: AppDynamic.card(context),
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    _CustomerStat(
                      icon: Icons.people_outline,
                      label: 'Total Customers',
                      value: '${customers.length}',
                      color: AppColors.primaryOrange,
                    ),
                    const SizedBox(width: 12),
                    _CustomerStat(
                      icon: Icons.currency_rupee,
                      label: 'Total Revenue',
                      value: '₹${svc.totalRevenue.toStringAsFixed(0)}',
                      color: AppColors.accentGreen,
                    ),
                    const SizedBox(width: 12),
                    _CustomerStat(
                      icon: Icons.star_outline,
                      label: 'Avg Points',
                      value: svc.avgPoints.toStringAsFixed(0),
                      color: AppColors.amber,
                    ),
                  ],
                ),
              ),

              // Search
              Padding(
                padding: const EdgeInsets.all(12),
                child: TextField(
                  controller: TextEditingController(text: _search)
                    ..selection =
                        TextSelection.collapsed(offset: _search.length),
                  onChanged: (v) => setState(() => _search = v),
                  decoration: InputDecoration(
                    hintText: 'Search customers...',
                    prefixIcon: const Icon(Icons.search),
                    contentPadding: const EdgeInsets.symmetric(vertical: 0),
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12)),
                    fillColor: AppDynamic.inputFill(context),
                    filled: true,
                  ),
                ),
              ),

              if (customers.isEmpty)
                const Expanded(
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.people_outline,
                            size: 56, color: AppColors.mediumGray),
                        SizedBox(height: 12),
                        Text(
                          'No customers yet.',
                          style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                              color: AppColors.mediumGray),
                        ),
                        SizedBox(height: 4),
                        Text(
                          'Customers will appear here\nonce bills are created.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                              fontSize: 13, color: AppColors.mediumGray),
                        ),
                      ],
                    ),
                  ),
                )
              else ...[
                // Sort label
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    children: const [
                      Icon(Icons.sort, size: 16, color: AppColors.mediumGray),
                      SizedBox(width: 4),
                      Text('Sorted by Total Spent',
                          style: TextStyle(
                              fontSize: 12, color: AppColors.mediumGray)),
                    ],
                  ),
                ),
                const SizedBox(height: 8),

                // Customer List
                Expanded(
                  child: ListView.builder(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    itemCount: _filtered.length,
                    itemBuilder: (_, i) {
                      final customer = _filtered[i];
                      final isTop = i == 0;
                      return Card(
                        margin: const EdgeInsets.only(bottom: 8),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                          side: isTop
                              ? const BorderSide(
                                  color: AppColors.primaryOrange, width: 1.5)
                              : BorderSide.none,
                        ),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () => _showCustomerDetail(customer),
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Row(
                              children: [
                                Stack(
                                  children: [
                                    CircleAvatar(
                                      radius: 24,
                                      backgroundColor: isTop
                                          ? AppColors.primaryOrange
                                          : AppDynamic.inputFill(context),
                                      child: Text(
                                        customer.name == 'Walk-in Guest'
                                            ? '👤'
                                            : customer.name
                                                .substring(0, 1)
                                                .toUpperCase(),
                                        style: TextStyle(
                                          color: isTop
                                              ? Colors.white
                                              : AppDynamic.textPrimary(context),
                                          fontSize:
                                              customer.name == 'Walk-in Guest'
                                                  ? 20
                                                  : 18,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ),
                                    if (isTop)
                                      Positioned(
                                        top: 0,
                                        right: 0,
                                        child: Container(
                                          width: 16,
                                          height: 16,
                                          decoration: const BoxDecoration(
                                            color: AppColors.amber,
                                            shape: BoxShape.circle,
                                          ),
                                          child: const Center(
                                            child: Text('👑',
                                                style: TextStyle(fontSize: 9)),
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Text(customer.name,
                                              style: const TextStyle(
                                                  fontWeight: FontWeight.bold,
                                                  fontSize: 14)),
                                          if (isTop) ...[
                                            const SizedBox(width: 4),
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                      horizontal: 6,
                                                      vertical: 1),
                                              decoration: BoxDecoration(
                                                color: AppColors.primaryOrange
                                                    .withOpacity(0.1),
                                                borderRadius:
                                                    BorderRadius.circular(6),
                                              ),
                                              child: const Text('Top',
                                                  style: TextStyle(
                                                      fontSize: 9,
                                                      color: AppColors
                                                          .primaryOrange,
                                                      fontWeight:
                                                          FontWeight.bold)),
                                            ),
                                          ],
                                        ],
                                      ),
                                      const SizedBox(height: 2),
                                      Text(customer.phone,
                                          style: const TextStyle(
                                              fontSize: 12,
                                              color: AppColors.mediumGray)),
                                      const SizedBox(height: 4),
                                      Row(
                                        children: [
                                          const Icon(Icons.star,
                                              size: 12, color: AppColors.amber),
                                          const SizedBox(width: 2),
                                          Text(
                                              '${customer.loyaltyPoints} pts · ${customer.visits} visits',
                                              style: const TextStyle(
                                                  fontSize: 11,
                                                  color: AppColors.mediumGray)),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    Text(
                                      '₹${customer.totalSpent.toStringAsFixed(0)}',
                                      style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 15,
                                          color: AppColors.accentGreen),
                                    ),
                                    const Text('total spent',
                                        style: TextStyle(
                                            fontSize: 10,
                                            color: AppColors.mediumGray)),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ], // end else
            ],
          );
        }, // end ValueListenableBuilder builder
      ),
    );
  }

  void _showCustomerDetail(Customer customer) {
    final history = OrderService.instance.ordersForPhone(customer.phone)
      ..sort((a, b) => b.timestamp.compareTo(a.timestamp));

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (_) => DraggableScrollableSheet(
        initialChildSize: 0.65,
        maxChildSize: 0.92,
        minChildSize: 0.4,
        expand: false,
        builder: (_, controller) => SingleChildScrollView(
          controller: controller,
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                    color: AppDynamic.divider(context),
                    borderRadius: BorderRadius.circular(2)),
              ),
              const SizedBox(height: 20),
              CircleAvatar(
                radius: 36,
                backgroundColor: AppDynamic.tint(context),
                child: Text(
                  customer.name == 'Walk-in Guest'
                      ? '👤'
                      : customer.name.substring(0, 1),
                  style: const TextStyle(
                      fontSize: 28, fontWeight: FontWeight.bold),
                ),
              ),
              const SizedBox(height: 12),
              Text(customer.name,
                  style: const TextStyle(
                      fontSize: 20, fontWeight: FontWeight.bold)),
              Text(customer.phone,
                  style: const TextStyle(
                      color: AppColors.mediumGray, fontSize: 14)),
              const SizedBox(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  _DetailStat(
                      'Total Spent',
                      '₹${customer.totalSpent.toStringAsFixed(0)}',
                      AppColors.accentGreen),
                  _DetailStat('Visits', '${customer.visits}',
                      AppColors.primaryOrange),
                  _DetailStat(
                      'Points', '${customer.loyaltyPoints}', AppColors.amber),
                ],
              ),
              const SizedBox(height: 20),
              FilledButton.icon(
                onPressed: () {
                  Navigator.pop(context);
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => const CreateBillScreen()),
                  );
                },
                icon: const Icon(Icons.add),
                label: const Text('Create New Bill'),
                style: FilledButton.styleFrom(
                    backgroundColor: AppColors.primaryOrange,
                    minimumSize: const Size(double.infinity, 48)),
              ),
              const SizedBox(height: 24),
              Align(
                alignment: Alignment.centerLeft,
                child: Text('Order History',
                    style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: AppDynamic.textPrimary(context))),
              ),
              const SizedBox(height: 10),
              if (history.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 16),
                  child: Text('No past orders for this customer yet.',
                      style: TextStyle(
                          color: AppColors.mediumGray, fontSize: 13)),
                )
              else
                ...history.map((o) => Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10)),
                      child: ListTile(
                        dense: true,
                        leading: const Icon(Icons.receipt_long,
                            color: AppColors.primaryOrange, size: 20),
                        title: Text(o.billId,
                            style:
                                const TextStyle(fontWeight: FontWeight.bold)),
                        subtitle: Text(
                            '${o.tableNo} · ${o.timestamp.day}/${o.timestamp.month}/${o.timestamp.year}'),
                        trailing: Text(
                          '₹${o.amount.toStringAsFixed(0)}',
                          style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              color: AppColors.accentGreen),
                        ),
                      ),
                    )),
            ],
          ),
        ),
      ),
    );
  }
}

class _CustomerStat extends StatelessWidget {
  final IconData icon;
  final String label, value;
  final Color color;

  const _CustomerStat(
      {required this.icon,
      required this.label,
      required this.value,
      required this.color});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: color.withOpacity(0.08),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(
          children: [
            Icon(icon, color: color, size: 18),
            const SizedBox(height: 4),
            Text(value,
                style: TextStyle(
                    fontWeight: FontWeight.bold, color: color, fontSize: 14)),
            Text(label,
                style:
                    const TextStyle(fontSize: 9, color: AppColors.mediumGray),
                textAlign: TextAlign.center),
          ],
        ),
      ),
    );
  }
}

class _DetailStat extends StatelessWidget {
  final String label, value;
  final Color color;

  const _DetailStat(this.label, this.value, this.color);

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(value,
            style: TextStyle(
                fontSize: 18, fontWeight: FontWeight.bold, color: color)),
        Text(label,
            style: const TextStyle(fontSize: 12, color: AppColors.mediumGray)),
      ],
    );
  }
}
