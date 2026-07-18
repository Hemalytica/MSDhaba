import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import '../models/models.dart';

/// Global real-time feedback store, kept in sync with the `feedback`
/// collection in Firestore so the dashboard's Customer Rating card and
/// the staff-facing Feedback screen always reflect the latest reviews
/// from every device.
class FeedbackService {
  FeedbackService._() {
    _listen();
  }
  static final FeedbackService instance = FeedbackService._();

  final ValueNotifier<List<CustomerFeedback>> feedback =
      ValueNotifier<List<CustomerFeedback>>([]);

  final CollectionReference<Map<String, dynamic>> _col =
      FirebaseFirestore.instance.collection('feedback');

  int _counter = 0;

  void _listen() {
    _col.orderBy('timestamp', descending: true).snapshots().listen((snap) {
      feedback.value =
          snap.docs.map((d) => CustomerFeedback.fromMap(d.data())).toList();
    }, onError: (_) {
      // Offline — keep whatever's already cached locally.
    });
  }

  /// Submits a new piece of feedback. Optimistically updates the local
  /// list so the UI reflects it instantly, even before the Firestore
  /// round trip completes.
  void submit({
    required String tableId,
    required String tableName,
    required int rating,
    String comment = '',
    String customerName = '',
  }) {
    _counter++;
    final fb = CustomerFeedback(
      id: 'FB-${DateTime.now().millisecondsSinceEpoch}-$_counter',
      rating: rating.clamp(1, 5),
      comment: comment.trim(),
      tableId: tableId,
      tableName: tableName,
      customerName: customerName,
      timestamp: DateTime.now(),
    );
    feedback.value = [fb, ...feedback.value];
    _col.doc(fb.id).set(fb.toMap()).catchError((_) {
      // Firestore's offline cache will retry the write automatically.
    });
  }

  /// Average star rating across all feedback (0 if none yet).
  double get averageRating {
    if (feedback.value.isEmpty) return 0;
    final total = feedback.value.fold<int>(0, (s, f) => s + f.rating);
    return total / feedback.value.length;
  }

  int get totalCount => feedback.value.length;

  /// How many of each star value (1-5) have been given — useful for a
  /// breakdown bar chart on the Feedback screen.
  Map<int, int> get ratingBreakdown {
    final map = {1: 0, 2: 0, 3: 0, 4: 0, 5: 0};
    for (final f in feedback.value) {
      map[f.rating] = (map[f.rating] ?? 0) + 1;
    }
    return map;
  }

  /// Feedback left in the last 24 hours, most recent first.
  List<CustomerFeedback> get recent {
    final cutoff = DateTime.now().subtract(const Duration(hours: 24));
    return feedback.value.where((f) => f.timestamp.isAfter(cutoff)).toList();
  }
}
