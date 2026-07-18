import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../services/order_service.dart';
import '../services/notification_service.dart';
import '../services/table_service.dart';
import '../services/feedback_service.dart';
import '../models/models.dart';
import 'create_bill_screen.dart';
import 'menu_management_screen.dart';
import 'order_history_screen.dart';
import 'reports_screen.dart';
import 'table_management_screen.dart';
import 'kitchen_screen.dart';
import 'feedback_screen.dart';
import 'settings_screen.dart' show performLogout, SettingsScreen;

// Helper to show a simple bottom sheet for Admin profile
void _showAdminSheet(BuildContext context) {
  showModalBottomSheet(
    context: context,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (_) => Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const CircleAvatar(
            radius: 36,
            backgroundColor: AppColors.primaryOrange,
            child: Text(
              'A',
              style: TextStyle(
                fontSize: 28,
                color: Colors.white,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          const SizedBox(height: 12),
          const Text(
            'Admin',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const Text(
            'Main Restaurant',
            style: TextStyle(color: AppColors.mediumGray),
          ),
          const SizedBox(height: 20),
          ListTile(
            leading: const Icon(Icons.settings_outlined),
            title: const Text('Settings'),
            onTap: () {
              Navigator.pop(context);
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const SettingsScreen()),
              );
            },
          ),
          ListTile(
            leading: const Icon(Icons.logout, color: Colors.red),
            title: const Text('Logout', style: TextStyle(color: Colors.red)),
            onTap: () {
              Navigator.pop(context); // close sheet first
              performLogout(context);
            },
          ),
        ],
      ),
    ),
  );
}

// Helper to show a notifications panel.
// Notifications come live from NotificationService (real app events only),
// and are marked as read as soon as the sheet is opened so the unread
// badge clears and doesn't reappear for already-seen items.
void _showNotificationsSheet(BuildContext context) {
  NotificationService.instance.markAllRead();

  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (_) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.5,
      builder: (_, controller) => Column(
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 16, 20, 8),
            child: Row(
              children: [
                Icon(
                  Icons.notifications_outlined,
                  color: AppColors.primaryOrange,
                ),
                SizedBox(width: 8),
                Text(
                  'Notifications',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
              ],
            ),
          ),
          const Divider(),
          Expanded(
            child: ValueListenableBuilder<List<AppNotification>>(
              valueListenable: NotificationService.instance.notifications,
              builder: (_, allNotifications, __) {
                // Bell only ever shows the important stuff — waiter calls,
                // bill requests, and low-stock alerts. Everything else (new
                // orders, bill settled, kitchen status, etc.) is still
                // recorded by NotificationService, just not surfaced here.
                final notifications =
                    allNotifications.where((n) => n.isImportant).toList();
                if (notifications.isEmpty) {
                  return const Center(
                    child: Padding(
                      padding: EdgeInsets.all(24),
                      child: Text(
                        'No notifications yet',
                        style: TextStyle(color: AppColors.mediumGray),
                      ),
                    ),
                  );
                }
                return ListView.builder(
                  controller: controller,
                  itemCount: notifications.length,
                  itemBuilder: (_, i) {
                    final n = notifications[i];
                    return ListTile(
                      leading: CircleAvatar(
                        backgroundColor: n.color.withOpacity(0.15),
                        child: Icon(
                          n.icon,
                          color: n.color,
                          size: 20,
                        ),
                      ),
                      title: Text(
                        n.title,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      subtitle: Text(
                        n.sub,
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.mediumGray,
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    ),
  );
}

class DashboardScreen extends StatelessWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppDynamic.background(context),
      body: SafeArea(
        child: CustomScrollView(
          slivers: [
            // Top App Bar
            SliverAppBar(
              floating: true,
              backgroundColor: AppDynamic.card(context),
              elevation: 1,
              title: Builder(
                builder: (innerContext) => GestureDetector(
                  onTap: () => _showAdminSheet(innerContext),
                  child: Row(
                    children: [
                      const CircleAvatar(
                        radius: 18,
                        backgroundColor: AppColors.primaryOrange,
                        child: Text(
                          'A',
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Admin',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              color: AppDynamic.textPrimary(context),
                            ),
                          ),
                          const Text(
                            'Main Restaurant',
                            style: TextStyle(
                              fontSize: 11,
                              color: AppColors.mediumGray,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(width: 4),
                      const Icon(
                        Icons.keyboard_arrow_down,
                        size: 16,
                        color: AppColors.mediumGray,
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                ValueListenableBuilder<List<RestaurantTable>>(
                  valueListenable: TableService.instance.tables,
                  builder: (context, tables, _) {
                    final occupied = tables
                        .where((t) => t.status != TableStatus.empty)
                        .length;
                    return InkWell(
                      borderRadius: BorderRadius.circular(20),
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const TableManagementScreen(),
                        ),
                      ),
                      child: Container(
                        margin: const EdgeInsets.only(right: 8),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: AppDynamic.tint(context),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.table_restaurant,
                              size: 16,
                              color: AppColors.primaryOrange,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              '$occupied/${tables.length} Tables',
                              style: const TextStyle(
                                fontSize: 12,
                                color: AppColors.primaryOrange,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
                Builder(
                  builder: (innerContext) =>
                      ValueListenableBuilder<List<AppNotification>>(
                    valueListenable: NotificationService.instance.notifications,
                    builder: (_, notifs, __) {
                      final hasUnread =
                          notifs.any((n) => n.isImportant && !n.isRead);
                      return Stack(
                        children: [
                          IconButton(
                            icon: Icon(
                              Icons.notifications_outlined,
                              color: AppDynamic.textPrimary(context),
                            ),
                            onPressed: () =>
                                _showNotificationsSheet(innerContext),
                          ),
                          if (hasUnread)
                            Positioned(
                              right: 8,
                              top: 8,
                              child: Container(
                                width: 8,
                                height: 8,
                                decoration: const BoxDecoration(
                                  color: Colors.red,
                                  shape: BoxShape.circle,
                                ),
                              ),
                            ),
                        ],
                      );
                    },
                  ),
                ),
              ],
            ),

            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // KPI Grid — real-time from OrderService
                    Text(
                      "Today's Overview",
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: AppDynamic.textPrimary(context),
                      ),
                    ),
                    const SizedBox(height: 12),
                    ValueListenableBuilder<List<Order>>(
                      valueListenable: OrderService.instance.orders,
                      builder: (context, orders, _) {
                        final now = DateTime.now();
                        final todayOrders = orders.where((o) {
                          final d = o.timestamp;
                          return d.year == now.year &&
                              d.month == now.month &&
                              d.day == now.day;
                        }).toList();

                        final todaySales = todayOrders
                            .where((o) => o.status == OrderStatus.paid)
                            .fold(0.0, (s, o) => s + o.amount);

                        final totalOrders = todayOrders
                            .where((o) => o.status != OrderStatus.cancelled)
                            .length;

                        final pendingOrders = todayOrders
                            .where((o) => o.status == OrderStatus.pending)
                            .length;

                        final monthOrders = orders.where((o) {
                          return o.timestamp.year == now.year &&
                              o.timestamp.month == now.month &&
                              o.status == OrderStatus.paid;
                        });
                        final monthRevenue = monthOrders.fold(
                          0.0,
                          (s, o) => s + o.amount,
                        );

                        String formatAmount(double v) {
                          if (v >= 100000) {
                            return '₹${(v / 100000).toStringAsFixed(1)}L';
                          } else if (v >= 1000) {
                            return '₹${v.toStringAsFixed(0).replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+(?!\d))'), (m) => '${m[1]},')}';
                          }
                          return '₹${v.toStringAsFixed(0)}';
                        }

                        return ValueListenableBuilder<List<RestaurantTable>>(
                          valueListenable: TableService.instance.tables,
                          builder: (context, tables, _) {
                            final occupied = tables
                                .where((t) => t.status != TableStatus.empty)
                                .length;
                            // Counts individual rounds, not tables — a
                            // table can have more than one round actively
                            // New/Preparing in the kitchen at once.
                            final activeKitchenOrders = tables.fold<int>(
                              0,
                              (sum, t) =>
                                  sum +
                                  t.activeRounds
                                      .where((r) =>
                                          r.status == KitchenStatus.newOrder ||
                                          r.status == KitchenStatus.preparing)
                                      .length,
                            );

                            return ValueListenableBuilder<
                                List<CustomerFeedback>>(
                              valueListenable:
                                  FeedbackService.instance.feedback,
                              builder: (context, feedbackList, _) {
                                final avgRating =
                                    FeedbackService.instance.averageRating;
                                return GridView.count(
                                  crossAxisCount: 2,
                                  shrinkWrap: true,
                                  physics: const NeverScrollableScrollPhysics(),
                                  crossAxisSpacing: 12,
                                  mainAxisSpacing: 12,
                                  childAspectRatio: 1.7,
                                  children: [
                                    _KpiCard(
                                      title: "Today's Sales",
                                      value: formatAmount(todaySales),
                                      icon: Icons.currency_rupee,
                                      valueColor: AppColors.primaryOrange,
                                      subtitle: todaySales == 0
                                          ? 'No sales yet today'
                                          : '${todayOrders.where((o) => o.status == OrderStatus.paid).length} bills settled',
                                      subtitleColor: AppColors.accentGreen,
                                    ),
                                    _KpiCard(
                                      title: 'Total Orders',
                                      value: '$totalOrders',
                                      icon: Icons.receipt_long_outlined,
                                      valueColor:
                                          AppDynamic.textPrimary(context),
                                      subtitle: totalOrders == 0
                                          ? 'No orders yet'
                                          : 'Orders today',
                                      subtitleColor: AppColors.mediumGray,
                                    ),
                                    _KpiCard(
                                      title: 'Occupied Tables',
                                      value: '$occupied/${tables.length}',
                                      icon: Icons.table_restaurant,
                                      valueColor: occupied == 0
                                          ? AppColors.accentGreen
                                          : AppColors.errorRed,
                                      subtitle: occupied == 0
                                          ? 'All tables free'
                                          : 'In use right now',
                                      subtitleColor: occupied == 0
                                          ? AppColors.accentGreen
                                          : AppColors.errorRed,
                                      onTap: () => Navigator.push(
                                        context,
                                        MaterialPageRoute(
                                          builder: (_) =>
                                              const TableManagementScreen(),
                                        ),
                                      ),
                                    ),
                                    _KpiCard(
                                      title: 'Kitchen Orders',
                                      value: '$activeKitchenOrders',
                                      icon: Icons.soup_kitchen_outlined,
                                      valueColor: AppColors.primaryOrange,
                                      subtitle: activeKitchenOrders == 0
                                          ? 'Kitchen is clear'
                                          : 'Currently cooking',
                                      subtitleColor: activeKitchenOrders == 0
                                          ? AppColors.accentGreen
                                          : AppColors.primaryOrange,
                                      pulse: activeKitchenOrders > 0,
                                      onTap: () => Navigator.push(
                                        context,
                                        MaterialPageRoute(
                                          builder: (_) =>
                                              const KitchenDisplayScreen(),
                                        ),
                                      ),
                                    ),
                                    _KpiCard(
                                      title: 'Pending Orders',
                                      value: '$pendingOrders',
                                      icon: Icons.pending_actions,
                                      valueColor: AppColors.amber,
                                      subtitle: pendingOrders == 0
                                          ? 'All clear!'
                                          : 'Need attention',
                                      subtitleColor: pendingOrders == 0
                                          ? AppColors.accentGreen
                                          : AppColors.amber,
                                      pulse: pendingOrders > 0,
                                    ),
                                    _KpiCard(
                                      title: 'Monthly Revenue',
                                      value: formatAmount(monthRevenue),
                                      icon: Icons.trending_up,
                                      valueColor: AppColors.accentGreen,
                                      subtitle: monthRevenue == 0
                                          ? 'No revenue this month'
                                          : 'This month',
                                      subtitleColor: AppColors.accentGreen,
                                    ),
                                    _KpiCard(
                                      title: 'Customer Rating',
                                      value: feedbackList.isEmpty
                                          ? '—'
                                          : avgRating.toStringAsFixed(1),
                                      icon: Icons.star_rounded,
                                      valueColor: AppColors.amber,
                                      subtitle: feedbackList.isEmpty
                                          ? 'No ratings yet'
                                          : '${feedbackList.length} review${feedbackList.length == 1 ? '' : 's'}',
                                      subtitleColor: AppColors.mediumGray,
                                      onTap: () => Navigator.push(
                                        context,
                                        MaterialPageRoute(
                                          builder: (_) =>
                                              const FeedbackScreen(),
                                        ),
                                      ),
                                    ),
                                  ],
                                );
                              },
                            );
                          },
                        );
                      },
                    ),

                    const SizedBox(height: 24),

                    // Quick Actions
                    Text(
                      'Quick Actions',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: AppDynamic.textPrimary(context),
                      ),
                    ),
                    const SizedBox(height: 12),
                    GridView.count(
                      crossAxisCount: 4,
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      crossAxisSpacing: 10,
                      mainAxisSpacing: 10,
                      children: [
                        _QuickAction(
                          icon: Icons.table_restaurant_outlined,
                          label: 'Tables',
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const TableManagementScreen(),
                            ),
                          ),
                        ),
                        _QuickAction(
                          icon: Icons.soup_kitchen_outlined,
                          label: 'Kitchen',
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const KitchenDisplayScreen(),
                            ),
                          ),
                        ),
                        _QuickAction(
                          icon: Icons.add_circle_outline,
                          label: 'Create Bill',
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const CreateBillScreen(),
                            ),
                          ),
                        ),
                        _QuickAction(
                          icon: Icons.restaurant_menu,
                          label: 'Menu',
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const MenuManagementScreen(),
                            ),
                          ),
                        ),
                        _QuickAction(
                          icon: Icons.bar_chart,
                          label: 'Reports',
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const ReportsScreen(),
                            ),
                          ),
                        ),
                        _QuickAction(
                          icon: Icons.settings_outlined,
                          label: 'Settings',
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const SettingsScreen(),
                            ),
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 24),

                    // Recent Activity
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Recent Activity',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: AppDynamic.textPrimary(context),
                          ),
                        ),
                        TextButton(
                          onPressed: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const OrderHistoryScreen(),
                            ),
                          ),
                          child: const Text(
                            'See All',
                            style: TextStyle(color: AppColors.primaryOrange),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    ValueListenableBuilder<List<Order>>(
                      valueListenable: OrderService.instance.orders,
                      builder: (context, orders, _) {
                        // Only finalized bills belong here — a "pending"
                        // order is just a live kitchen-round document
                        // created the moment a round is sent to the
                        // kitchen (see OrderService.createKitchenOrder),
                        // well before the guest has actually paid and the
                        // table has been emptied. Recent Activity should
                        // only show a bill once it's paid (or later
                        // marked cancelled from Order History) — i.e.
                        // after generateBill()/_resetTable() has run.
                        final settled = orders
                            .where((o) => o.status != OrderStatus.pending)
                            .toList();
                        if (settled.isEmpty) {
                          return const Padding(
                            padding: EdgeInsets.symmetric(vertical: 24),
                            child: Center(
                              child: Text(
                                'No activity yet.\nCreate a bill to see orders here.',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: AppColors.mediumGray,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                          );
                        }
                        final recent = settled.take(4).toList();
                        return Column(
                          children: recent.map((order) {
                            final minutesAgo = DateTime.now()
                                .difference(order.timestamp)
                                .inMinutes;
                            final timeLabel = minutesAgo < 60
                                ? '${minutesAgo}m ago'
                                : '${(minutesAgo / 60).floor()}h ago';
                            final isPaid = order.status == OrderStatus.paid;
                            final isCancelled =
                                order.status == OrderStatus.cancelled;
                            return _RecentActivityItem(
                              billId: order.billId,
                              table: order.tableNo,
                              amount: '₹${order.amount.toStringAsFixed(2)}',
                              time: timeLabel,
                              isPaid: isPaid,
                              isCancelled: isCancelled,
                            );
                          }).toList(),
                        );
                      },
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _KpiCard extends StatelessWidget {
  final String title, value, subtitle;
  final IconData icon;
  final Color valueColor, subtitleColor;
  final bool pulse;
  final VoidCallback? onTap;

  const _KpiCard({
    required this.title,
    required this.value,
    required this.icon,
    required this.valueColor,
    required this.subtitle,
    required this.subtitleColor,
    this.pulse = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      title,
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppColors.mediumGray,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Icon(icon, size: 16, color: valueColor),
                ],
              ),
              Text(
                value,
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: valueColor,
                ),
              ),
              Text(
                subtitle,
                style: TextStyle(fontSize: 10, color: subtitleColor),
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _QuickAction extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _QuickAction({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Card(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: AppDynamic.tint(context),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, color: AppColors.primaryOrange, size: 22),
            ),
            const SizedBox(height: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: AppDynamic.textPrimary(context),
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

class _RecentActivityItem extends StatelessWidget {
  final String billId, table, amount, time;
  final bool isPaid;
  final bool isCancelled;

  const _RecentActivityItem({
    required this.billId,
    required this.table,
    required this.amount,
    required this.time,
    required this.isPaid,
    this.isCancelled = false,
  });

  @override
  Widget build(BuildContext context) {
    final Color statusColor = isPaid
        ? AppColors.accentGreen
        : isCancelled
            ? AppColors.mediumGray
            : AppColors.amber;
    final IconData statusIcon = isPaid
        ? Icons.check_circle_outline
        : isCancelled
            ? Icons.cancel_outlined
            : Icons.pending_outlined;
    final String statusLabel = isPaid
        ? 'Paid'
        : isCancelled
            ? 'Cancelled'
            : 'Pending';

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: statusColor.withOpacity(0.15),
          child: Icon(statusIcon, color: statusColor, size: 20),
        ),
        title: Text(
          billId,
          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
        ),
        subtitle: Text(
          '$table · $time',
          style: const TextStyle(fontSize: 12, color: AppColors.mediumGray),
        ),
        trailing: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(
              amount,
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: statusColor.withOpacity(0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                statusLabel,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                  color: statusColor,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
