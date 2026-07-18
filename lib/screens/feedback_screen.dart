import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../models/models.dart';
import '../services/feedback_service.dart';

/// Staff-facing view of every rating and comment guests have left through
/// the QR menu's post-meal feedback prompt. Shows an at-a-glance average
/// plus a star breakdown, and a scrollable list of individual reviews.
class FeedbackScreen extends StatelessWidget {
  const FeedbackScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppDynamic.background(context),
      appBar: AppBar(
        title: Text('Customer Feedback',
            style: TextStyle(
                fontWeight: FontWeight.bold,
                color: AppDynamic.textPrimary(context))),
        backgroundColor: AppDynamic.card(context),
        elevation: 1,
      ),
      body: ValueListenableBuilder<List<CustomerFeedback>>(
        valueListenable: FeedbackService.instance.feedback,
        builder: (context, items, _) {
          if (items.isEmpty) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.star_border,
                      size: 56, color: AppColors.mediumGray),
                  const SizedBox(height: 12),
                  Text('No feedback yet',
                      style: TextStyle(color: AppDynamic.textSecondary(context))),
                ],
              ),
            );
          }

          final avg = FeedbackService.instance.averageRating;
          final breakdown = FeedbackService.instance.ratingBreakdown;
          final maxCount = breakdown.values.fold<int>(
              1, (m, c) => c > m ? c : m);

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: AppDynamic.card(context),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppDynamic.divider(context)),
                ),
                child: Row(
                  children: [
                    Column(
                      children: [
                        Text(avg.toStringAsFixed(1),
                            style: const TextStyle(
                                fontSize: 36,
                                fontWeight: FontWeight.bold,
                                color: AppColors.amber)),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: List.generate(
                            5,
                            (i) => Icon(
                              i < avg.round()
                                  ? Icons.star
                                  : Icons.star_border,
                              size: 16,
                              color: AppColors.amber,
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text('${items.length} review(s)',
                            style: const TextStyle(
                                fontSize: 11, color: AppColors.mediumGray)),
                      ],
                    ),
                    const SizedBox(width: 20),
                    Expanded(
                      child: Column(
                        children: [
                          for (var star = 5; star >= 1; star--)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 2),
                              child: Row(
                                children: [
                                  Text('$star',
                                      style: const TextStyle(fontSize: 11)),
                                  const SizedBox(width: 4),
                                  const Icon(Icons.star,
                                      size: 11, color: AppColors.amber),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: ClipRRect(
                                      borderRadius: BorderRadius.circular(4),
                                      child: LinearProgressIndicator(
                                        value: (breakdown[star] ?? 0) /
                                            maxCount,
                                        minHeight: 6,
                                        backgroundColor:
                                            AppDynamic.divider(context),
                                        valueColor:
                                            const AlwaysStoppedAnimation(
                                                AppColors.amber),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  SizedBox(
                                    width: 18,
                                    child: Text('${breakdown[star] ?? 0}',
                                        style:
                                            const TextStyle(fontSize: 11)),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              Text('Recent Reviews',
                  style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      color: AppDynamic.textPrimary(context))),
              const SizedBox(height: 10),
              for (final f in items) _FeedbackTile(feedback: f),
            ],
          );
        },
      ),
    );
  }
}

class _FeedbackTile extends StatelessWidget {
  final CustomerFeedback feedback;
  const _FeedbackTile({required this.feedback});

  String _timeAgo(DateTime t) {
    final diff = DateTime.now().difference(t);
    if (diff.inMinutes < 1) return 'just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    return '${diff.inDays}d ago';
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Row(
                  children: List.generate(
                    5,
                    (i) => Icon(
                      i < feedback.rating ? Icons.star : Icons.star_border,
                      size: 16,
                      color: AppColors.amber,
                    ),
                  ),
                ),
                const Spacer(),
                Text(feedback.tableName,
                    style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: AppColors.mediumGray)),
                const SizedBox(width: 8),
                Text(_timeAgo(feedback.timestamp),
                    style: const TextStyle(
                        fontSize: 11, color: AppColors.mediumGray)),
              ],
            ),
            if (feedback.comment.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(feedback.comment,
                  style: TextStyle(
                      fontSize: 13, color: AppDynamic.textPrimary(context))),
            ],
            if (feedback.customerName.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text('— ${feedback.customerName}',
                  style: const TextStyle(
                      fontSize: 11,
                      fontStyle: FontStyle.italic,
                      color: AppColors.mediumGray)),
            ],
          ],
        ),
      ),
    );
  }
}
