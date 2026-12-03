// Regression test for the push payload contract with the wall
// (src/lib/fcm.ts): title/body arrive in the FCM notification block, the data
// map only carries url/tag. Before the fallback, foreground pushes showed an
// empty snackbar.

import 'package:familyboard_mobile/models/notification_payload.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('takes title and body from the notification block (wall shape)', () {
    final NotificationPayload payload = NotificationPayload.fromData(
      <String, String>{'url': '/calendar', 'tag': 'test'},
      notificationTitle: 'FamilyBoard',
      notificationBody: 'Zahnarzt in 30 Minuten',
    );

    expect(payload.title, 'FamilyBoard');
    expect(payload.body, 'Zahnarzt in 30 Minuten');
    expect(payload.url, '/calendar');
    expect(payload.tag, 'test');
  });

  test('prefers title and body from the data map when present', () {
    final NotificationPayload payload = NotificationPayload.fromData(
      <String, String>{'title': 'Data title', 'body': 'Data body'},
      notificationTitle: 'Notification title',
      notificationBody: 'Notification body',
    );

    expect(payload.title, 'Data title');
    expect(payload.body, 'Data body');
  });

  test('empty data strings fall back to the notification block', () {
    final NotificationPayload payload = NotificationPayload.fromData(
      <String, String>{'title': '', 'body': ''},
      notificationTitle: 'Fallback title',
      notificationBody: 'Fallback body',
    );

    expect(payload.title, 'Fallback title');
    expect(payload.body, 'Fallback body');
  });

  test('defaults when neither source has texts', () {
    final NotificationPayload payload = NotificationPayload.fromData(
      <String, String>{},
    );

    expect(payload.title, '');
    expect(payload.body, '');
    expect(payload.url, '/');
    expect(payload.tag, isNull);
  });
}
