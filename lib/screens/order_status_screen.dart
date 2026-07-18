import 'package:flutter/material.dart';
import '../models/models.dart';
import '../services/order_service.dart';
import '../theme/app_theme.dart';

/// Real-time order tracking screen shown to the customer right after they
/// place an order from the QR menu. It listens to the *same* `orders`
/// Firestore document the Kitchen Display System updates (via
/// [OrderService.watchOrder]/StreamBuilder), so the progress tracker below
/// updates instantly — no manual refresh — whenever kitchen staff move the
/// order from New -> Preparing -> Ready -> Served.
class OrderStatusScreen extends StatelessWidget {
  final String billId;
  final String tableId;

  const OrderStatusScreen({
    super.key,
    required this.billId,
    required this.tableId,
  });

  static const _stages = [
    (KitchenStatus.newOrder, 'New', Icons.receipt_long),
    (KitchenStatus.preparing, 'Preparing', Icons.soup_kitchen),
    (KitchenStatus.ready, 'Ready', Icons.notifications_active),
    (KitchenStatus.served, 'Served', Icons.delivery_dining),
  ];

  static Color _stageColor(KitchenStatus s) {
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppDynamic.background(context),
      appBar: AppBar(
        title: const Text('Order Status'),
        automaticallyImplyLeading: false,
        actions: [
          IconButton(
            icon: const Icon(Icons.restaurant_menu),
            tooltip: 'Back to menu',
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      ),
      body: StreamBuilder<Order?>(
        // StreamBuilder + Firestore snapshots() gives us automatic,
        // real-time UI updates the instant the kitchen changes the
        // document's `kitchenStatus` field — no polling, no manual refresh.
        stream: OrderService.instance.watchOrder(billId),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          final order = snapshot.data;
          if (order == null) {
            return Center(
              child: Text(
                'Order not found.',
                style: TextStyle(color: AppDynamic.textSecondary(context)),
              ),
            );
          }
          final stage = order.kitchenStatus ?? KitchenStatus.newOrder;
          final color = _stageColor(stage);

          return SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: color.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: color, width: 1.5),
                  ),
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 26,
                        backgroundColor: color,
                        child: const Icon(Icons.receipt_long,
                            color: Colors.white),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Order #${order.billId}',
                                style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 16)),
                            const SizedBox(height: 2),
                            Text('Table ${order.tableNo}',
                                style: TextStyle(
                                    color:
                                        AppDynamic.textSecondary(context))),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),
                Container(
                  padding: const EdgeInsets.symmetric(
                      vertical: 20, horizontal: 12),
                  decoration: BoxDecoration(
                    color: AppDynamic.card(context),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: _ProgressTracker(currentStage: stage),
                ),
                const SizedBox(height: 24),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: AppDynamic.card(context),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Ordered Items',
                          style: TextStyle(
                              fontWeight: FontWeight.bold, fontSize: 15)),
                      const Divider(height: 20),
                      ...order.items.map(
                        (c) => Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Row(
                            children: [
                              Container(
                                width: 26,
                                height: 26,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: color.withOpacity(0.15),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text('${c.quantity}',
                                    style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.bold,
                                        color: color)),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.start,
                                  children: [
                                    Text(c.item.name),
                                    if (c.notes.isNotEmpty)
                                      Text(c.notes,
                                          style: const TextStyle(
                                              fontSize: 11,
                                              fontStyle: FontStyle.italic,
                                              color:
                                                  AppColors.primaryOrange)),
                                  ],
                                ),
                              ),
                              Text('₹${c.total.toStringAsFixed(0)}'),
                            ],
                          ),
                        ),
                      ),
                      const Divider(height: 24),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text('Total Amount',
                              style: TextStyle(
                                  fontWeight: FontWeight.bold, fontSize: 15)),
                          Text('₹${order.amount.toStringAsFixed(2)}',
                              style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 18,
                                  color: AppColors.primaryOrange)),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),
                OutlinedButton.icon(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.restaurant_menu),
                  label: const Text('Back to Menu'),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _ProgressTracker extends StatelessWidget {
  final KitchenStatus currentStage;
  const _ProgressTracker({required this.currentStage});

  @override
  Widget build(BuildContext context) {
    final currentIndex = OrderStatusScreen._stages
        .indexWhere((s) => s.$1 == currentStage)
        .clamp(0, OrderStatusScreen._stages.length - 1);

    return Row(
      children: List.generate(OrderStatusScreen._stages.length * 2 - 1, (i) {
        if (i.isOdd) {
          // connector line between two stages
          final leftDone = (i - 1) ~/ 2 <= currentIndex;
          return Expanded(
            child: Container(
              height: 3,
              color: leftDone
                  ? OrderStatusScreen._stageColor(currentStage)
                      .withOpacity(0.5)
                  : AppColors.mediumGray.withOpacity(0.25),
            ),
          );
        }
        final idx = i ~/ 2;
        final (stageEnum, label, icon) = OrderStatusScreen._stages[idx];
        final isDone = idx <= currentIndex;
        final isCurrent = idx == currentIndex;
        final color = isDone
            ? OrderStatusScreen._stageColor(stageEnum)
            : AppColors.mediumGray;
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircleAvatar(
              radius: isCurrent ? 22 : 18,
              backgroundColor: isDone ? color : color.withOpacity(0.15),
              child: Icon(icon,
                  size: isCurrent ? 22 : 18,
                  color: isDone ? Colors.white : color),
            ),
            const SizedBox(height: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: isCurrent ? FontWeight.bold : FontWeight.normal,
                color: isDone
                    ? AppDynamic.textPrimary(context)
                    : AppColors.mediumGray,
              ),
            ),
          ],
        );
      }),
    );
  }
}
