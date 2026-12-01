/// Structured push notification payload as sent by the FamilyBoard wall.
///
/// The wall sends `title` / `body` in the FCM *notification* block (so the OS
/// can render it while the app is in the background) and only `url` / `tag`
/// in the data map. [fromData] therefore takes the notification texts as
/// fallbacks; a `title` / `body` in the data map still wins if a wall sends it.
class NotificationPayload {
  const NotificationPayload({
    required this.title,
    required this.body,
    required this.url,
    this.tag,
  });

  factory NotificationPayload.fromData(
    Map<String, String> data, {
    String? notificationTitle,
    String? notificationBody,
  }) {
    return NotificationPayload(
      title: _firstNonEmpty(data['title'], notificationTitle),
      body: _firstNonEmpty(data['body'], notificationBody),
      url: data['url'] ?? '/',
      tag: data['tag'],
    );
  }

  final String title;
  final String body;

  /// In-app route, e.g. "/", "/calendar".
  final String url;

  /// Optional dedup tag passed from the wall.
  final String? tag;
}

String _firstNonEmpty(String? primary, String? fallback) {
  if (primary != null && primary.isNotEmpty) {
    return primary;
  }
  return fallback ?? '';
}
