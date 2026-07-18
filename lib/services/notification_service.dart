import 'package:cloud_firestore/cloud_firestore.dart' hide Order;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../models/models.dart';
import '../theme/app_theme.dart';
import 'order_service.dart';
import 'sound_service.dart';

/// What kind of event a notification represents. The notification bell only
/// surfaces [waiterCall], [billRequested], and [lowStock] — everything else
/// is still recorded (so the underlying event stream/history stays intact
/// for anything that wants it later) but is filtered out of the bell
/// icon/badge/list. See `dashboard_screen.dart`.
enum AppNotificationCategory { waiterCall, billRequested, lowStock, other }

class AppNotification {
  final String id;
  final IconData icon;
  final Color color;
  final String title;
  final String sub;
  final DateTime time;
  final AppNotificationCategory category;
  bool isRead;

  AppNotification({
    required this.id,
    required this.icon,
    required this.color,
    required this.title,
    required this.sub,
    required this.time,
    this.category = AppNotificationCategory.other,
    this.isRead = false,
  });

  bool get isImportant =>
      category == AppNotificationCategory.waiterCall ||
      category == AppNotificationCategory.billRequested ||
      category == AppNotificationCategory.lowStock;

  // Icons/colors aren't natively serializable, so we persist a small key
  // and look it up against a fixed palette understood by every device.
  Map<String, dynamic> toMap() => {
        'id': id,
        'iconKey': _iconToKey(icon),
        'colorKey': _colorToKey(color),
        'title': title,
        'sub': sub,
        'time': Timestamp.fromDate(time),
        'categoryKey': _categoryToKey(category),
        'isRead': isRead,
      };

  factory AppNotification.fromMap(Map<String, dynamic> map) => AppNotification(
        id: map['id'] as String,
        icon: _keyToIcon(map['iconKey'] as String? ?? ''),
        color: _keyToColor(map['colorKey'] as String? ?? ''),
        title: map['title'] as String? ?? '',
        sub: map['sub'] as String? ?? '',
        time: (map['time'] as Timestamp?)?.toDate() ?? DateTime.now(),
        // Older/unrecognized docs (saved before categories existed) fall
        // back to 'other' — they simply won't appear in the bell, same as
        // any other non-important event.
        category: _keyToCategory(map['categoryKey'] as String? ?? ''),
        isRead: map['isRead'] as bool? ?? false,
      );

  static String _categoryToKey(AppNotificationCategory c) {
    switch (c) {
      case AppNotificationCategory.waiterCall:
        return 'waiterCall';
      case AppNotificationCategory.billRequested:
        return 'billRequested';
      case AppNotificationCategory.lowStock:
        return 'lowStock';
      case AppNotificationCategory.other:
        return 'other';
    }
  }

  static AppNotificationCategory _keyToCategory(String key) {
    switch (key) {
      case 'waiterCall':
        return AppNotificationCategory.waiterCall;
      case 'billRequested':
        return AppNotificationCategory.billRequested;
      case 'lowStock':
        return AppNotificationCategory.lowStock;
      default:
        return AppNotificationCategory.other;
    }
  }

  static String _iconToKey(IconData icon) {
    if (icon == Icons.pending_actions) return 'pending_actions';
    if (icon == Icons.check_circle_outline) return 'check_circle_outline';
    if (icon == Icons.soup_kitchen_outlined) return 'soup_kitchen_outlined';
    if (icon == Icons.notifications_active_outlined) {
      return 'notifications_active_outlined';
    }
    if (icon == Icons.receipt_long_outlined) return 'receipt_long_outlined';
    if (icon == Icons.front_hand_outlined) return 'front_hand_outlined';
    if (icon == Icons.inventory_2_outlined) return 'inventory_2_outlined';
    return 'info_outline';
  }

  static IconData _keyToIcon(String key) {
    switch (key) {
      case 'pending_actions':
        return Icons.pending_actions;
      case 'check_circle_outline':
        return Icons.check_circle_outline;
      case 'soup_kitchen_outlined':
        return Icons.soup_kitchen_outlined;
      case 'notifications_active_outlined':
        return Icons.notifications_active_outlined;
      case 'receipt_long_outlined':
        return Icons.receipt_long_outlined;
      case 'front_hand_outlined':
        return Icons.front_hand_outlined;
      case 'inventory_2_outlined':
        return Icons.inventory_2_outlined;
      default:
        return Icons.info_outline;
    }
  }

  static String _colorToKey(Color c) {
    if (c == AppColors.amber) return 'amber';
    if (c == AppColors.accentGreen) return 'accentGreen';
    if (c == AppColors.primaryOrange) return 'primaryOrange';
    if (c == AppColors.primaryBlue) return 'primaryBlue';
    if (c == AppColors.errorRed) return 'errorRed';
    return 'mediumGray';
  }

  static Color _keyToColor(String key) {
    switch (key) {
      case 'amber':
        return AppColors.amber;
      case 'accentGreen':
        return AppColors.accentGreen;
      case 'primaryOrange':
        return AppColors.primaryOrange;
      case 'primaryBlue':
        return AppColors.primaryBlue;
      case 'errorRed':
        return AppColors.errorRed;
      default:
        return AppColors.mediumGray;
    }
  }
}

/// Global real-time notification store. Notifications are generated live
/// from actual app events (new orders, settled bills, kitchen updates,
/// guests calling a waiter from the QR menu, etc.) and persisted to the
/// `notifications` Firestore collection, so every staff device — kitchen
/// tablet, cashier till, owner's phone — sees the same alerts the moment
/// they happen, regardless of which device triggered them.
class NotificationService {
  NotificationService._() {
    // Listen for real order events and turn them into notifications.
    OrderService.instance.orders.addListener(_onOrdersChanged);
    _knownBillIds =
        OrderService.instance.orders.value.map((o) => o.billId).toSet();
    _listenRemote();
  }
  static final NotificationService instance = NotificationService._();

  final ValueNotifier<List<AppNotification>> notifications =
      ValueNotifier<List<AppNotification>>([]);

  final CollectionReference<Map<String, dynamic>> _col =
      FirebaseFirestore.instance.collection('notifications');

  late Set<String> _knownBillIds;
  int _idCounter = 0;

  // Id of the last notification pushed *from this device*, so the remote
  // listener (which sees the same doc come back from Firestore a moment
  // later) knows not to sound the chime a second time for it.
  String? _lastLocalPushId;

  bool get hasUnread => notifications.value.any((n) => !n.isRead);

  /// The subset the notification bell actually displays — waiter calls and
  /// low-stock alerts only. Every other event (new order, bill settled,
  /// kitchen status changes, etc.) is still recorded in [notifications] for
  /// any other consumer, it just isn't "important" enough for the bell.
  List<AppNotification> get importantNotifications =>
      notifications.value.where((n) => n.isImportant).toList();

  bool get hasUnreadImportant =>
      notifications.value.any((n) => n.isImportant && !n.isRead);

  // Tracks doc ids already seen via the remote listener, so we can tell a
  // genuinely new notification (arrived from another device — e.g. a guest
  // calling a waiter from the QR menu, or another till flagging low stock)
  // apart from the same 50-doc snapshot simply re-syncing. `null` means the
  // very first snapshot hasn't landed yet, which we treat specially so app
  // startup doesn't play a chime for every already-existing unread alert.
  Set<String>? _knownRemoteIds;

  void _listenRemote() {
    _col.orderBy('time', descending: true).limit(50).snapshots().listen((snap) {
      final docs = snap.docs;
      final ids = docs.map((d) => d.id).toSet();
      final knownIds = _knownRemoteIds;
      if (knownIds != null) {
        for (final d in docs) {
          if (knownIds.contains(d.id)) continue;
          final n = AppNotification.fromMap(d.data());
          // The device that originated this notification already played
          // the chime optimistically in `_push`; only sound the alert here
          // for events some *other* device triggered.
          if (n.isImportant && n.id != _lastLocalPushId) {
            SoundService.playNotification();
          }
        }
      }
      _knownRemoteIds = ids;
      notifications.value = docs.map((d) => AppNotification.fromMap(d.data())).toList();
    }, onError: (e) {
      // Was silently swallowed — if this is a permission-denied error
      // (rules not deployed / too strict) rather than just "offline",
      // this device will never receive notifications from any other
      // device and this print is the only way to know why.
      debugPrint('NotificationService: notifications listener error — $e');
    });
  }

  void _onOrdersChanged() {
    final orders = OrderService.instance.orders.value;

    for (final order in orders) {
      if (!_knownBillIds.contains(order.billId)) {
        // Brand new order placed.
        _knownBillIds.add(order.billId);
        _push(
          icon: Icons.pending_actions,
          color: AppColors.amber,
          title: 'New Order — Table ${order.tableNo}',
          sub: '${order.billId} • ₹${order.amount.toStringAsFixed(0)}',
        );
      } else if (order.status == OrderStatus.paid) {
        _maybeNotifySettled(order);
      }
    }
  }

  final Set<String> _settledNotified = {};

  void _maybeNotifySettled(Order order) {
    if (_settledNotified.contains(order.billId)) return;
    _settledNotified.add(order.billId);
    _push(
      icon: Icons.check_circle_outline,
      color: AppColors.accentGreen,
      title: 'Bill Settled',
      sub:
          'Table ${order.tableNo} — ₹${order.amount.toStringAsFixed(0)} received',
    );
  }

  void _push({
    required IconData icon,
    required Color color,
    required String title,
    required String sub,
    AppNotificationCategory category = AppNotificationCategory.other,
  }) {
    _idCounter++;
    final n = AppNotification(
      id: 'N${DateTime.now().millisecondsSinceEpoch}_$_idCounter',
      icon: icon,
      color: color,
      title: title,
      sub: sub,
      time: DateTime.now(),
      category: category,
    );
    // Optimistic local update so the device that triggered the event sees
    // it instantly; the Firestore listener will then sync it (and this
    // same event) out to every other device.
    notifications.value = [n, ...notifications.value];
    if (n.isImportant) {
      // Only the events that actually surface in the notification bell
      // (waiter call, bill requested, low stock) get an audible chime —
      // everything else (new order, bill settled, ...) stays silent so
      // staff aren't hearing a beep every time any event happens.
      _lastLocalPushId = n.id;
      SoundService.playNotification();
    }
    _col.doc(n.id).set(n.toMap()).catchError((e) {
      // Previously swallowed silently — this write failing is exactly
      // why a notification can show locally (optimistic update above)
      // on the device that triggered it, yet never reach any other
      // device: the doc simply never made it to Firestore. Surface it.
      debugPrint('NotificationService: failed to persist "$title" — $e');
    });
  }

  /// Push a notification for an arbitrary real-time event elsewhere in the
  /// app (e.g. low stock detected, guest called a waiter) rather than
  /// relying on fixed demo data. [category] defaults to [other] — pass
  /// [AppNotificationCategory.waiterCall] or [AppNotificationCategory.lowStock]
  /// for events that should also surface in the notification bell.
  void notify({
    required IconData icon,
    required Color color,
    required String title,
    required String sub,
    AppNotificationCategory category = AppNotificationCategory.other,
  }) {
    _push(icon: icon, color: color, title: title, sub: sub, category: category);
  }

  void markAllRead() {
    if (!hasUnread) return;
    final batch = FirebaseFirestore.instance.batch();
    for (final n in notifications.value) {
      if (!n.isRead) batch.update(_col.doc(n.id), {'isRead': true});
    }
    batch.commit().catchError((_) {});
    notifications.value = notifications.value
        .map((n) => AppNotification(
              id: n.id,
              icon: n.icon,
              color: n.color,
              title: n.title,
              sub: n.sub,
              time: n.time,
              category: n.category,
              isRead: true,
            ))
        .toList();
  }
}
