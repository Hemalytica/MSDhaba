import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../models/models.dart' as models;
import '../services/order_service.dart';
import '../services/report_engine.dart';
import '../theme/app_theme.dart';

const _categoryPalette = [
  AppColors.primaryOrange,
  AppColors.primaryBlue,
  AppColors.accentGreen,
  AppColors.amber,
  AppColors.errorRed,
  Color(0xFF9C27B0),
  Color(0xFF00BCD4),
  Color(0xFF795548),
];

class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabCtrl;
  DateTimeRange? _customRange;

  static const _periods = [
    ReportPeriod.daily,
    ReportPeriod.weekly,
    ReportPeriod.monthly,
    ReportPeriod.yearly,
  ];

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: _periods.length, vsync: this);
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickCustomRange() async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(now.year - 3),
      lastDate: now,
      initialDateRange: _customRange ??
          DateTimeRange(start: now.subtract(const Duration(days: 6)), end: now),
    );
    if (picked != null) setState(() => _customRange = picked);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Reports',
            style: TextStyle(
                fontWeight: FontWeight.bold,
                color: AppDynamic.textPrimary(context))),
        backgroundColor: AppDynamic.card(context),
        elevation: 1,
        actions: [
          IconButton(
            tooltip: 'Filter by date range',
            icon: Icon(Icons.calendar_month_outlined,
                color: _customRange != null
                    ? AppColors.primaryOrange
                    : AppDynamic.textPrimary(context)),
            onPressed: _pickCustomRange,
          ),
        ],
        bottom: _customRange == null
            ? TabBar(
                controller: _tabCtrl,
                labelColor: AppColors.primaryOrange,
                unselectedLabelColor: AppColors.mediumGray,
                indicatorColor: AppColors.primaryOrange,
                tabs: _periods.map((p) => Tab(text: p.label)).toList(),
              )
            : null,
      ),
      body: ValueListenableBuilder<List<models.Order>>(
        valueListenable: OrderService.instance.orders,
        builder: (context, orders, __) {
          if (_customRange != null) {
            final data = ReportEngine.build(
              orders: orders,
              period: ReportPeriod.daily,
              customRange: _customRange,
            );
            return Column(
              children: [
                _CustomRangeBanner(
                  range: _customRange!,
                  onClear: () => setState(() => _customRange = null),
                ),
                Expanded(child: _ReportBody(data: data)),
              ],
            );
          }
          return TabBarView(
            controller: _tabCtrl,
            children: _periods.map((p) {
              final data = ReportEngine.build(orders: orders, period: p);
              return _ReportBody(data: data);
            }).toList(),
          );
        },
      ),
    );
  }
}

class _CustomRangeBanner extends StatelessWidget {
  final DateTimeRange range;
  final VoidCallback onClear;
  const _CustomRangeBanner({required this.range, required this.onClear});

  String _fmt(DateTime d) => '${d.day}/${d.month}/${d.year}';

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      color: AppColors.primaryOrange.withOpacity(0.08),
      child: Row(
        children: [
          const Icon(Icons.date_range, size: 16, color: AppColors.primaryOrange),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Custom range: ${_fmt(range.start)} \u2013 ${_fmt(range.end)}',
              style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AppColors.primaryOrange),
            ),
          ),
          TextButton(
            onPressed: onClear,
            style: TextButton.styleFrom(
                padding: EdgeInsets.zero, minimumSize: const Size(40, 28)),
            child: const Text('CLEAR', style: TextStyle(fontSize: 11)),
          ),
        ],
      ),
    );
  }
}

class _ReportBody extends StatelessWidget {
  final ReportData data;
  const _ReportBody({required this.data});

  @override
  Widget build(BuildContext context) {
    if (data.totalOrders == 0) {
      return ListView(
        padding: const EdgeInsets.all(32),
        children: const [
          SizedBox(height: 80),
          Icon(Icons.bar_chart, size: 56, color: AppColors.mediumGray),
          SizedBox(height: 16),
          Center(
            child: Text(
              'No settled orders in this period yet.\nSales reports will appear here as bills are paid.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.mediumGray),
            ),
          ),
        ],
      );
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // -- KPIs --------------------------------------------------------
          Row(
            children: [
              Expanded(
                child: _ReportKpiCard(
                  title: 'Total Revenue',
                  value: '\u20b9${data.totalRevenue.toStringAsFixed(0)}',
                  icon: Icons.currency_rupee,
                  color: AppColors.primaryOrange,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _ReportKpiCard(
                  title: 'Orders',
                  value: '${data.totalOrders}',
                  icon: Icons.receipt_long,
                  color: AppColors.primaryBlue,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _ReportKpiCard(
                  title: 'Avg. Order',
                  value: '\u20b9${data.avgOrderValue.toStringAsFixed(0)}',
                  icon: Icons.trending_up,
                  color: AppColors.accentGreen,
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),

          // -- Bar chart: revenue per bucket --------------------------------
          _ChartCard(
            title: 'Revenue Flow',
            child: SizedBox(
              height: 200,
              child: _RevenueBarChart(data: data),
            ),
          ),
          const SizedBox(height: 20),

          // -- Line chart: order count trend --------------------------------
          _ChartCard(
            title: 'Orders Trend',
            child: SizedBox(
              height: 180,
              child: _OrdersLineChart(data: data),
            ),
          ),
          const SizedBox(height: 20),

          // -- Pie chart: revenue by category --------------------------------
          if (data.categories.isNotEmpty)
            _ChartCard(
              title: 'Revenue by Category',
              child: _CategoryPieChart(data: data),
            ),
          const SizedBox(height: 20),

          // -- Payment method split -------------------------------------------
          if (data.payments.isNotEmpty) ...[
            Text('Payment Methods',
                style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: AppDynamic.textPrimary(context))),
            const SizedBox(height: 12),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  children: data.payments
                      .map((p) => Padding(
                            padding: const EdgeInsets.symmetric(vertical: 6),
                            child: Row(
                              children: [
                                Icon(_paymentIcon(p.method),
                                    size: 18, color: AppColors.primaryOrange),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(p.method,
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w600,
                                          fontSize: 13)),
                                ),
                                Text('${p.count} orders',
                                    style: const TextStyle(
                                        fontSize: 11,
                                        color: AppColors.mediumGray)),
                                const SizedBox(width: 10),
                                Text('\u20b9${p.amount.toStringAsFixed(0)}',
                                    style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 13)),
                              ],
                            ),
                          ))
                      .toList(),
                ),
              ),
            ),
            const SizedBox(height: 20),
          ],

          // -- Best Selling Items ----------------------------------------------
          Text('Best Selling Items',
              style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: AppDynamic.textPrimary(context))),
          const SizedBox(height: 12),
          if (data.topItems.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Text('No items sold in this period.',
                  style: TextStyle(color: AppColors.mediumGray)),
            )
          else
            ...List.generate(data.topItems.length, (i) {
              final item = data.topItems[i];
              final maxSold = data.topItems.first.sold.toDouble();
              final progress = maxSold == 0 ? 0.0 : item.sold / maxSold;
              return Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: AppDynamic.tint(context),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Center(
                            child: Text(item.emoji,
                                style: const TextStyle(fontSize: 18))),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment:
                                  MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(
                                  child: Text(item.name,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w600,
                                          fontSize: 13)),
                                ),
                                Text(
                                    '${item.sold} sold \u00b7 \u20b9${item.revenue.toStringAsFixed(0)}',
                                    style: const TextStyle(
                                        fontSize: 11,
                                        color: AppColors.mediumGray)),
                              ],
                            ),
                            const SizedBox(height: 6),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(4),
                              child: LinearProgressIndicator(
                                value: progress,
                                backgroundColor:
                                    AppColors.primaryOrange.withOpacity(0.1),
                                valueColor: AlwaysStoppedAnimation(
                                  i == 0
                                      ? AppColors.primaryOrange
                                      : AppColors.primaryOrange
                                          .withOpacity(0.6 - i * 0.08),
                                ),
                                minHeight: 6,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '#${i + 1}',
                        style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                            color: i == 0
                                ? AppColors.primaryOrange
                                : AppColors.mediumGray),
                      ),
                    ],
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }

  IconData _paymentIcon(String method) {
    final m = method.toLowerCase();
    if (m.contains('upi')) return Icons.qr_code;
    if (m.contains('card')) return Icons.credit_card;
    return Icons.payments_outlined;
  }
}

class _ChartCard extends StatelessWidget {
  final String title;
  final Widget child;
  const _ChartCard({required this.title, required this.child});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title,
            style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: AppDynamic.textPrimary(context))),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 16, 16, 8),
            child: child,
          ),
        ),
      ],
    );
  }
}

class _RevenueBarChart extends StatelessWidget {
  final ReportData data;
  const _RevenueBarChart({required this.data});

  @override
  Widget build(BuildContext context) {
    final maxY = data.maxBucketRevenue == 0 ? 100.0 : data.maxBucketRevenue * 1.2;
    // Avoid an overcrowded x-axis when there are many buckets (e.g. a
    // 60-day custom range bucketed weekly is fine, but daily over 31 days
    // would be too dense) by thinning out labels.
    final labelEvery = (data.buckets.length / 8).ceil().clamp(1, 100);

    return BarChart(
      BarChartData(
        maxY: maxY,
        alignment: BarChartAlignment.spaceAround,
        gridData: const FlGridData(show: true, drawVerticalLine: false),
        borderData: FlBorderData(show: false),
        titlesData: FlTitlesData(
          leftTitles: const AxisTitles(
              sideTitles: SideTitles(showTitles: false)),
          rightTitles: const AxisTitles(
              sideTitles: SideTitles(showTitles: false)),
          topTitles: const AxisTitles(
              sideTitles: SideTitles(showTitles: false)),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 26,
              getTitlesWidget: (value, meta) {
                final i = value.toInt();
                if (i < 0 || i >= data.buckets.length) {
                  return const SizedBox.shrink();
                }
                if (i % labelEvery != 0) return const SizedBox.shrink();
                return Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(data.buckets[i].label,
                      style: const TextStyle(
                          fontSize: 10, color: AppColors.mediumGray)),
                );
              },
            ),
          ),
        ),
        barTouchData: BarTouchData(
          touchTooltipData: BarTouchTooltipData(
            getTooltipItem: (group, _, rod, __) => BarTooltipItem(
              '\u20b9${rod.toY.toStringAsFixed(0)}',
              const TextStyle(color: Colors.white, fontSize: 11),
            ),
          ),
        ),
        barGroups: List.generate(data.buckets.length, (i) {
          final b = data.buckets[i];
          return BarChartGroupData(
            x: i,
            barRods: [
              BarChartRodData(
                toY: b.revenue,
                width: data.buckets.length > 20 ? 6 : 14,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
                gradient: LinearGradient(
                  begin: Alignment.bottomCenter,
                  end: Alignment.topCenter,
                  colors: [
                    AppColors.primaryOrange.withOpacity(0.6),
                    AppColors.primaryOrange,
                  ],
                ),
              ),
            ],
          );
        }),
      ),
    );
  }
}

class _OrdersLineChart extends StatelessWidget {
  final ReportData data;
  const _OrdersLineChart({required this.data});

  @override
  Widget build(BuildContext context) {
    final maxCount = data.buckets.isEmpty
        ? 1.0
        : data.buckets
            .map((b) => b.orderCount)
            .reduce((a, b) => a > b ? a : b)
            .toDouble();
    final labelEvery = (data.buckets.length / 8).ceil().clamp(1, 100);

    return LineChart(
      LineChartData(
        minY: 0,
        maxY: (maxCount * 1.3).clamp(1, double.infinity),
        gridData: const FlGridData(show: true, drawVerticalLine: false),
        borderData: FlBorderData(show: false),
        titlesData: FlTitlesData(
          leftTitles: const AxisTitles(
              sideTitles: SideTitles(showTitles: false)),
          rightTitles: const AxisTitles(
              sideTitles: SideTitles(showTitles: false)),
          topTitles: const AxisTitles(
              sideTitles: SideTitles(showTitles: false)),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 26,
              getTitlesWidget: (value, meta) {
                final i = value.toInt();
                if (i < 0 || i >= data.buckets.length) {
                  return const SizedBox.shrink();
                }
                if (i % labelEvery != 0) return const SizedBox.shrink();
                return Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(data.buckets[i].label,
                      style: const TextStyle(
                          fontSize: 10, color: AppColors.mediumGray)),
                );
              },
            ),
          ),
        ),
        lineTouchData: LineTouchData(
          touchTooltipData: LineTouchTooltipData(
            getTooltipItems: (spots) => spots
                .map((s) => LineTooltipItem(
                      '${s.y.toInt()} orders',
                      const TextStyle(color: Colors.white, fontSize: 11),
                    ))
                .toList(),
          ),
        ),
        lineBarsData: [
          LineChartBarData(
            isCurved: true,
            color: AppColors.primaryBlue,
            barWidth: 3,
            dotData: const FlDotData(show: true),
            belowBarData: BarAreaData(
              show: true,
              color: AppColors.primaryBlue.withOpacity(0.12),
            ),
            spots: List.generate(
              data.buckets.length,
              (i) =>
                  FlSpot(i.toDouble(), data.buckets[i].orderCount.toDouble()),
            ),
          ),
        ],
      ),
    );
  }
}

class _CategoryPieChart extends StatelessWidget {
  final ReportData data;
  const _CategoryPieChart({required this.data});

  @override
  Widget build(BuildContext context) {
    final slices = data.categories.take(8).toList();
    return Row(
      children: [
        SizedBox(
          width: 140,
          height: 140,
          child: PieChart(
            PieChartData(
              sectionsSpace: 2,
              centerSpaceRadius: 32,
              sections: List.generate(slices.length, (i) {
                final s = slices[i];
                return PieChartSectionData(
                  value: s.revenue,
                  color: _categoryPalette[i % _categoryPalette.length],
                  title: '${(s.percent * 100).toStringAsFixed(0)}%',
                  radius: 38,
                  titleStyle: const TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      color: Colors.white),
                );
              }),
            ),
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: List.generate(slices.length, (i) {
              final s = slices[i];
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        color: _categoryPalette[i % _categoryPalette.length],
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(s.category,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12)),
                    ),
                    Text('\u20b9${s.revenue.toStringAsFixed(0)}',
                        style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: AppColors.mediumGray)),
                  ],
                ),
              );
            }),
          ),
        ),
      ],
    );
  }
}

class _ReportKpiCard extends StatelessWidget {
  final String title, value;
  final IconData icon;
  final Color color;

  const _ReportKpiCard(
      {required this.title,
      required this.value,
      required this.icon,
      required this.color});

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(title,
                      style: const TextStyle(
                          fontSize: 11, color: AppColors.mediumGray)),
                ),
                Icon(icon, color: color, size: 16),
              ],
            ),
            const SizedBox(height: 8),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(value,
                  style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: color)),
            ),
          ],
        ),
      ),
    );
  }
}
