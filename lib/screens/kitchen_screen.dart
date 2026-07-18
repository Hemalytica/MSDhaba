import 'dart:async';
import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../models/models.dart';
import '../services/table_service.dart';
import '../services/order_service.dart';

// ─── Kitchen Display Screen ──────────────────────────────────────────────────
// Renders one card per kitchen *round* (i.e. one card per `orders` document),
// not one card per table. That's what lets a table have several rounds in
// flight at once — an earlier round already "Preparing"/"Ready" keeps its
// own card and status untouched while a brand-new round, sent because the
// customer ordered more, shows up as its own separate card in "New".
class KitchenDisplayScreen extends StatefulWidget {
  const KitchenDisplayScreen({super.key});

  @override
  State<KitchenDisplayScreen> createState() => _KitchenDisplayScreenState();
}

class _KitchenDisplayScreenState extends State<KitchenDisplayScreen> {
  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 4,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Kitchen Display'),
          bottom: TabBar(
            labelColor: AppColors.primaryOrange,
            indicatorColor: AppColors.primaryOrange,
            isScrollable: false,
            tabs: [
              _CountTab(label: 'New', status: KitchenStatus.newOrder),
              _CountTab(label: 'Preparing', status: KitchenStatus.preparing),
              _CountTab(label: 'Ready', status: KitchenStatus.ready),
              _CountTab(label: 'Served', status: KitchenStatus.served),
            ],
          ),
        ),
        body: ValueListenableBuilder<List<Order>>(
          valueListenable: OrderService.instance.orders,
          builder: (context, orders, _) {
            List<Order> byStatus(KitchenStatus s) {
              final list = orders
                  .where((o) =>
                      o.kitchenStatus == s &&
                      (s != KitchenStatus.served || !o.acknowledged))
                  .toList()
                ..sort((a, b) => (a.kitchenStatusAt ?? a.timestamp)
                    .compareTo(b.kitchenStatusAt ?? b.timestamp));
              return list;
            }

            return TabBarView(
              children: [
                _OrderGrid(
                  orders: byStatus(KitchenStatus.newOrder),
                  emptyText: 'No new orders',
                  emptyIcon: Icons.inbox_outlined,
                  cardBuilder: (o) => _KitchenOrderCard(
                    order: o,
                    accent: AppColors.amber,
                    primaryActionLabel: 'Start',
                    primaryActionIcon: Icons.play_arrow,
                    onPrimaryAction: () =>
                        TableService.instance.startCooking(o.billId),
                  ),
                ),
                _OrderGrid(
                  orders: byStatus(KitchenStatus.preparing),
                  emptyText: 'Nothing cooking right now',
                  emptyIcon: Icons.soup_kitchen_outlined,
                  cardBuilder: (o) => _KitchenOrderCard(
                    order: o,
                    accent: AppColors.primaryOrange,
                    primaryActionLabel: 'Ready',
                    primaryActionIcon: Icons.check_circle_outline,
                    onPrimaryAction: () =>
                        TableService.instance.markReady(o.billId),
                  ),
                ),
                _OrderGrid(
                  orders: byStatus(KitchenStatus.ready),
                  emptyText: 'No orders waiting to be served',
                  emptyIcon: Icons.room_service_outlined,
                  cardBuilder: (o) => _KitchenOrderCard(
                    order: o,
                    accent: AppColors.accentGreen,
                    primaryActionLabel: 'Served',
                    primaryActionIcon: Icons.delivery_dining,
                    onPrimaryAction: () =>
                        TableService.instance.markServed(o.billId),
                  ),
                ),
                _OrderGrid(
                  orders: byStatus(KitchenStatus.served),
                  emptyText: 'No recently served orders',
                  emptyIcon: Icons.done_all,
                  cardBuilder: (o) => _KitchenOrderCard(
                    order: o,
                    accent: AppColors.mediumGray,
                    primaryActionLabel: 'Clear',
                    primaryActionIcon: Icons.clear,
                    onPrimaryAction: () =>
                        TableService.instance.clearKitchen(o.billId),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _CountTab extends StatelessWidget {
  final String label;
  final KitchenStatus status;
  const _CountTab({required this.label, required this.status});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<List<Order>>(
      valueListenable: OrderService.instance.orders,
      builder: (context, orders, _) {
        final count = orders
            .where((o) =>
                o.kitchenStatus == status &&
                (status != KitchenStatus.served || !o.acknowledged))
            .length;
        return Tab(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(label),
              if (count > 0) ...[
                const SizedBox(width: 6),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                  decoration: BoxDecoration(
                    color: AppColors.primaryOrange,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    '$count',
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _OrderGrid extends StatelessWidget {
  final List<Order> orders;
  final String emptyText;
  final IconData emptyIcon;
  final Widget Function(Order) cardBuilder;

  const _OrderGrid({
    required this.orders,
    required this.emptyText,
    required this.emptyIcon,
    required this.cardBuilder,
  });

  @override
  Widget build(BuildContext context) {
    if (orders.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(emptyIcon, size: 56, color: AppDynamic.textSecondary(context)),
            const SizedBox(height: 12),
            Text(emptyText,
                style: TextStyle(color: AppDynamic.textSecondary(context))),
          ],
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final crossAxisCount = constraints.maxWidth > 900
            ? 3
            : constraints.maxWidth > 600
                ? 2
                : 1;
        return GridView.builder(
          padding: const EdgeInsets.all(12),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: crossAxisCount,
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
            childAspectRatio: crossAxisCount == 1 ? 1.6 : 1.05,
          ),
          itemCount: orders.length,
          itemBuilder: (context, i) => cardBuilder(orders[i]),
        );
      },
    );
  }
}

// ─── Order Card ───────────────────────────────────────────────────────────
// One card = one kitchen round (one `orders` document). Several cards can
// point at the same table at once when that table has multiple rounds in
// flight — each progresses independently through Start/Ready/Served.
class _KitchenOrderCard extends StatelessWidget {
  final Order order;
  final Color accent;
  final String primaryActionLabel;
  final IconData primaryActionIcon;
  final VoidCallback onPrimaryAction;

  const _KitchenOrderCard({
    required this.order,
    required this.accent,
    required this.primaryActionLabel,
    required this.primaryActionIcon,
    required this.onPrimaryAction,
  });

  @override
  Widget build(BuildContext context) {
    final items = order.items;
    // "+ Add-on" whenever this table already has served history or another
    // round in flight elsewhere — i.e. this round isn't the table's first.
    RestaurantTable? table;
    for (final t in TableService.instance.tables.value) {
      if (t.name == order.tableNo) {
        table = t;
        break;
      }
    }
    final isAddon = table != null &&
        (table.servedItems.isNotEmpty ||
            table.activeRounds.any((r) => r.billId != order.billId));

    return Container(
      decoration: BoxDecoration(
        color: AppDynamic.card(context),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: accent, width: 1.5),
      ),
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.table_restaurant, color: accent, size: 18),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  order.tableNo,
                  style: const TextStyle(
                      fontWeight: FontWeight.bold, fontSize: 16),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (isAddon)
                Container(
                  margin: const EdgeInsets.only(right: 6),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(
                    color: AppColors.primaryBlue.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Text(
                    '+ Add-on',
                    style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        color: AppColors.primaryBlue),
                  ),
                ),
              _ElapsedTimer(
                  since: order.kitchenStatusAt ?? order.timestamp,
                  accent: accent),
            ],
          ),
          if (table?.mergedWithLabel != null)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text('+ ${table!.mergedWithLabel}',
                  style: TextStyle(
                      fontSize: 11,
                      color: AppDynamic.textSecondary(context))),
            ),
          const Divider(height: 16),
          Expanded(
            child: ListView.builder(
              itemCount: items.length,
              itemBuilder: (context, i) {
                final c = items[i];
                return Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 22,
                        height: 22,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: accent.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text('${c.quantity}',
                            style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                color: accent)),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(c.item.name,
                                style: const TextStyle(fontSize: 13)),
                            if (c.notes.isNotEmpty)
                              Text(
                                c.notes,
                                style: const TextStyle(
                                    fontSize: 11,
                                    color: AppColors.primaryOrange,
                                    fontStyle: FontStyle.italic),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: onPrimaryAction,
              icon: Icon(primaryActionIcon, size: 18),
              label: Text(primaryActionLabel),
              style: FilledButton.styleFrom(backgroundColor: accent),
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Live elapsed-time chip (cooking timer) ─────────────────────────────────
class _ElapsedTimer extends StatefulWidget {
  final DateTime? since;
  final Color accent;
  const _ElapsedTimer({required this.since, required this.accent});

  @override
  State<_ElapsedTimer> createState() => _ElapsedTimerState();
}

class _ElapsedTimerState extends State<_ElapsedTimer> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final since = widget.since;
    if (since == null) return const SizedBox.shrink();
    final elapsed = DateTime.now().difference(since);
    final minutes = elapsed.inMinutes;
    final seconds = elapsed.inSeconds % 60;
    final isLate = minutes >= 15;
    final color = isLate ? AppColors.errorRed : widget.accent;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.timer_outlined, size: 12, color: color),
          const SizedBox(width: 3),
          Text(
            '${minutes}m ${seconds.toString().padLeft(2, '0')}s',
            style: TextStyle(
                fontSize: 11, color: color, fontWeight: FontWeight.bold),
          ),
        ],
      ),
    );
  }
}
