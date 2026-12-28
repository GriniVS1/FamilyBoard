// Error mapping of the calendar connect calls against a real local HTTP
// server. The wall answers BROKER_UNREACHABLE with a 502, which Dio throws on,
// so the code has to be read from the thrown response too.

import 'dart:convert';
import 'dart:io';

import 'package:familyboard_mobile/models/session.dart';
import 'package:familyboard_mobile/services/calendar_setup_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late HttpServer server;
  late int status;
  late Object body;

  setUp(() async {
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((HttpRequest request) async {
      await request.drain<void>();
      request.response
        ..statusCode = status
        ..headers.contentType = ContentType.json
        ..write(jsonEncode(body));
      await request.response.close();
    });
  });
  tearDown(() => server.close(force: true));

  Session session() => Session(
    serverUrl: 'http://127.0.0.1:${server.port}',
    token: 'tok',
    deviceId: 'device_1',
    member: const Member(id: 'm', name: 'Alex', color: 'sky', emoji: '🧑'),
    family: const Family(id: 'f', name: 'The Family'),
  );

  Object error(String code) => <String, Object?>{
    'error': <String, Object?>{'code': code, 'message': 'x'},
  };

  Matcher throwsCode(CalendarSetupErrorCode code) => throwsA(
    isA<CalendarSetupException>().having(
      (CalendarSetupException e) => e.code,
      'code',
      code,
    ),
  );

  test('returns the authorize URL', () async {
    status = 200;
    body = <String, Object?>{'authorizeUrl': 'https://accounts.example/x'};
    expect(
      await CalendarSetupService().connectGoogle(session()),
      'https://accounts.example/x',
    );
  });

  test('reads the error code from a 502', () async {
    status = 502;
    body = error('BROKER_UNREACHABLE');
    await expectLater(
      CalendarSetupService().connectGoogle(session()),
      throwsCode(CalendarSetupErrorCode.brokerUnreachable),
    );
  });

  test('maps LAN_REQUIRED for Google and Microsoft', () async {
    status = 409;
    body = error('LAN_REQUIRED');
    final CalendarSetupService service = CalendarSetupService();
    await expectLater(
      service.connectGoogle(session()),
      throwsCode(CalendarSetupErrorCode.lanRequired),
    );
    await expectLater(
      service.connectMicrosoft(session()),
      throwsCode(CalendarSetupErrorCode.lanRequired),
    );
  });

  test('a relay envelope without a code stays unknown', () async {
    status = 503;
    body = <String, Object?>{'error': 'device_offline'};
    await expectLater(
      CalendarSetupService().connectGoogle(session()),
      throwsCode(CalendarSetupErrorCode.unknown),
    );
  });
}
