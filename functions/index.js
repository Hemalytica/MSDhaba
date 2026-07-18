/**
 * Sends a real push notification (works while the app is backgrounded or
 * fully closed) every time a doc is written to the `notifications`
 * collection. The Flutter app already writes there for in-app alerts
 * (see lib/services/notification_service.dart); this function is what
 * turns those into actual OS-level pushes.
 *
 * Deploy with:
 *   cd functions && npm install && firebase deploy --only functions
 */
const { initializeApp } = require('firebase-admin/app');
const { getMessaging } = require('firebase-admin/messaging');
const { onDocumentCreated } = require('firebase-functions/v2/firestore');

initializeApp();

// Which topic should receive each kind of alert. Falls back to "all_staff"
// (every signed-in device) if the title doesn't match a known pattern.
function topicFor(title) {
  if (title.startsWith('New Order')) return 'role_kitchen';
  if (title.startsWith('Kitchen')) return 'role_waiter';
  if (title.startsWith('Bill Settled') || title.startsWith('Bill Requested')) {
    return 'role_cashier';
  }
  if (title.startsWith('Low Stock')) return 'role_inventory';
  return 'all_staff';
}

exports.sendPushOnNotification = onDocumentCreated(
  'notifications/{notificationId}',
  async (event) => {
    const data = event.data?.data();
    if (!data) return;

    const title = data.title || 'HotelPOS';
    const body = data.sub || '';
    const topic = topicFor(title);

    await getMessaging().send({
      topic,
      notification: { title, body },
      android: { priority: 'high' },
      apns: { payload: { aps: { sound: 'default' } } },
    });

    // Owners get everything, in addition to whichever role-specific topic
    // was targeted above, so they never miss an alert.
    if (topic !== 'role_owner') {
      await getMessaging().send({
        topic: 'role_owner',
        notification: { title, body },
        android: { priority: 'high' },
        apns: { payload: { aps: { sound: 'default' } } },
      });
    }
  }
);
