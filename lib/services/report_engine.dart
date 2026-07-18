import 'package:flutter/material.dart' show DateTimeRange;

import '../models/models.dart';

enum ReportPeriod { daily, weekly, monthly, yearly }

extension ReportPeriodX on ReportPeriod {
  String get label => switch (this) {
        ReportPeriod.daily => 'Daily',
        ReportPeriod.weekly => 'Weekly',
        ReportPeriod.monthly => 'Monthly',
        ReportPeriod.yearly => 'Yearly',
      };
}

class ReportBucket {
  final String label;
  final DateTime start;
  final DateTime endExclusive;
  final double revenue;
  final int orderCount;
  ReportBucket({
    required this.label,
    required this.start,
    required this.endExclusive,
    required this.revenue,
    required this.orderCount,
  });
}

class CategorySlice {
  final String category;
  final double revenue;
  final double percent; // 0..1 of total revenue
  CategorySlice(
      {required this.category, required this.revenue, required this.percent});
}

class TopItem {
  final String name;
  final String emoji;
  final int sold;
  final double revenue;
  TopItem(
      {required this.name,
      required this.emoji,
      required this.sold,
      required this.revenue});
}

class PaymentSplit {
  final String method;
  final double amount;
  final int count;
  PaymentSplit(
      {required this.method, required this.amount, required this.count});
}

class ReportData {
  final List<ReportBucket> buckets;
  final List<CategorySlice> categories;
  final List<TopItem> topItems;
  final List<PaymentSplit> payments;
  final double totalRevenue;
  final int totalOrders;
  final double avgOrderValue;
  final DateTime rangeStart;
  final DateTime rangeEndExclusive;

  ReportData({
    required this.buckets,
    required this.categories,
    required this.topItems,
    required this.payments,
    required this.totalRevenue,
    required this.totalOrders,
    required this.avgOrderValue,
    required this.rangeStart,
    required this.rangeEndExclusive,
  });

  double get maxBucketRevenue => buckets.isEmpty
      ? 0
      : buckets.map((b) => b.revenue).reduce((a, b) => a > b ? a : b);
}

const _weekdayAbbr = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const _monthAbbr = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

class ReportEngine {
  /// Builds every chart/KPI a report tab needs from raw paid order history.
  /// Pass [customRange] to override the period preset with an exact date
  /// range (used by the Filters → date range picker).
  static ReportData build({
    required List<Order> orders,
    required ReportPeriod period,
    DateTimeRange? customRange,
  }) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    late DateTime rangeStart;
    late DateTime rangeEndExclusive;
    late List<_BucketDef> bucketDefs;

    if (customRange != null) {
      rangeStart =
          DateTime(customRange.start.year, customRange.start.month, customRange.start.day);
      final endDay = DateTime(
          customRange.end.year, customRange.end.month, customRange.end.day);
      rangeEndExclusive = endDay.add(const Duration(days: 1));
      final spanDays = rangeEndExclusive.difference(rangeStart).inDays;
      bucketDefs = spanDays <= 31
          ? _dailyBuckets(rangeStart, spanDays, useWeekdayLabel: spanDays <= 7)
          : _weeklyBuckets(rangeStart, rangeEndExclusive);
    } else {
      switch (period) {
        case ReportPeriod.daily:
          rangeStart = today.subtract(const Duration(days: 6));
          rangeEndExclusive = today.add(const Duration(days: 1));
          bucketDefs = _dailyBuckets(rangeStart, 7, useWeekdayLabel: true);
          break;
        case ReportPeriod.weekly:
          // Last 8 calendar weeks (Mon–Sun), most recent week ending today.
          final mondayThisWeek =
              today.subtract(Duration(days: today.weekday - 1));
          rangeStart = mondayThisWeek.subtract(const Duration(days: 7 * 7));
          rangeEndExclusive = mondayThisWeek.add(const Duration(days: 7));
          bucketDefs = _weeklyBuckets(rangeStart, rangeEndExclusive);
          break;
        case ReportPeriod.monthly:
          final firstOfThisMonth = DateTime(today.year, today.month, 1);
          rangeStart = DateTime(firstOfThisMonth.year, firstOfThisMonth.month - 11, 1);
          rangeEndExclusive = DateTime(firstOfThisMonth.year, firstOfThisMonth.month + 1, 1);
          bucketDefs = _monthlyBuckets(rangeStart, 12);
          break;
        case ReportPeriod.yearly:
          rangeStart = DateTime(today.year - 4, 1, 1);
          rangeEndExclusive = DateTime(today.year + 1, 1, 1);
          bucketDefs = _yearlyBuckets(rangeStart, 5);
          break;
      }
    }

    final paidInRange = orders.where((o) =>
        o.status == OrderStatus.paid &&
        !o.timestamp.isBefore(rangeStart) &&
        o.timestamp.isBefore(rangeEndExclusive));

    final buckets = bucketDefs.map((def) {
      final inBucket = paidInRange.where((o) =>
          !o.timestamp.isBefore(def.start) && o.timestamp.isBefore(def.endExclusive));
      final rev = inBucket.fold(0.0, (s, o) => s + o.amount);
      return ReportBucket(
        label: def.label,
        start: def.start,
        endExclusive: def.endExclusive,
        revenue: rev,
        orderCount: inBucket.length,
      );
    }).toList();

    // ── Category breakdown ────────────────────────────────────────────
    final categoryTotals = <String, double>{};
    for (final o in paidInRange) {
      for (final c in o.items) {
        categoryTotals.update(c.item.category, (v) => v + c.total,
            ifAbsent: () => c.total);
      }
    }
    final totalRevenue = paidInRange.fold(0.0, (s, o) => s + o.amount);
    final categories = categoryTotals.entries
        .map((e) => CategorySlice(
              category: e.key,
              revenue: e.value,
              percent: totalRevenue == 0 ? 0 : e.value / totalRevenue,
            ))
        .toList()
      ..sort((a, b) => b.revenue.compareTo(a.revenue));

    // ── Best-selling items ───────────────────────────────────────────
    final itemSold = <String, int>{};
    final itemRevenue = <String, double>{};
    final itemEmoji = <String, String>{};
    for (final o in paidInRange) {
      for (final c in o.items) {
        itemSold.update(c.item.name, (v) => v + c.quantity,
            ifAbsent: () => c.quantity);
        itemRevenue.update(c.item.name, (v) => v + c.total,
            ifAbsent: () => c.total);
        itemEmoji[c.item.name] = c.item.emoji;
      }
    }
    final topItems = itemSold.keys
        .map((name) => TopItem(
              name: name,
              emoji: itemEmoji[name] ?? '🍽️',
              sold: itemSold[name]!,
              revenue: itemRevenue[name]!,
            ))
        .toList()
      ..sort((a, b) => b.sold.compareTo(a.sold));

    // ── Payment method split ─────────────────────────────────────────
    final paymentAmount = <String, double>{};
    final paymentCount = <String, int>{};
    for (final o in paidInRange) {
      paymentAmount.update(o.paymentMethod, (v) => v + o.amount,
          ifAbsent: () => o.amount);
      paymentCount.update(o.paymentMethod, (v) => v + 1, ifAbsent: () => 1);
    }
    final payments = paymentAmount.keys
        .map((m) => PaymentSplit(
            method: m, amount: paymentAmount[m]!, count: paymentCount[m]!))
        .toList()
      ..sort((a, b) => b.amount.compareTo(a.amount));

    final totalOrders = paidInRange.length;

    return ReportData(
      buckets: buckets,
      categories: categories,
      topItems: topItems.take(5).toList(),
      payments: payments,
      totalRevenue: totalRevenue,
      totalOrders: totalOrders,
      avgOrderValue: totalOrders == 0 ? 0 : totalRevenue / totalOrders,
      rangeStart: rangeStart,
      rangeEndExclusive: rangeEndExclusive,
    );
  }

  static List<_BucketDef> _dailyBuckets(DateTime start, int count,
      {required bool useWeekdayLabel}) {
    return List.generate(count, (i) {
      final day = start.add(Duration(days: i));
      final next = day.add(const Duration(days: 1));
      final label = useWeekdayLabel
          ? _weekdayAbbr[day.weekday - 1]
          : '${day.day}/${day.month}';
      return _BucketDef(label: label, start: day, endExclusive: next);
    });
  }

  static List<_BucketDef> _weeklyBuckets(DateTime start, DateTime endExclusive) {
    final defs = <_BucketDef>[];
    var cursor = start;
    while (cursor.isBefore(endExclusive)) {
      final next = cursor.add(const Duration(days: 7));
      defs.add(_BucketDef(
        label: '${cursor.day}/${cursor.month}',
        start: cursor,
        endExclusive: next.isAfter(endExclusive) ? endExclusive : next,
      ));
      cursor = next;
    }
    return defs;
  }

  static List<_BucketDef> _monthlyBuckets(DateTime start, int count) {
    return List.generate(count, (i) {
      final monthStart = DateTime(start.year, start.month + i, 1);
      final monthEnd = DateTime(start.year, start.month + i + 1, 1);
      return _BucketDef(
        label: _monthAbbr[monthStart.month - 1],
        start: monthStart,
        endExclusive: monthEnd,
      );
    });
  }

  static List<_BucketDef> _yearlyBuckets(DateTime start, int count) {
    return List.generate(count, (i) {
      final yearStart = DateTime(start.year + i, 1, 1);
      final yearEnd = DateTime(start.year + i + 1, 1, 1);
      return _BucketDef(
        label: '${yearStart.year}',
        start: yearStart,
        endExclusive: yearEnd,
      );
    });
  }
}

class _BucketDef {
  final String label;
  final DateTime start;
  final DateTime endExclusive;
  _BucketDef(
      {required this.label, required this.start, required this.endExclusive});
}
