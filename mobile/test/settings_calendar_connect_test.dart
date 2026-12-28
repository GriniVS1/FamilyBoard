// "Connect Google / Outlook" in Settings: the sign-in ends on the wall's LAN
// address, so a session pinned to the relay must move back to the LAN first
// or be told why it can't connect.

import 'package:familyboard_mobile/app.dart';
import 'package:familyboard_mobile/features/settings/settings_screen.dart';
import 'package:familyboard_mobile/l10n/generated/app_localizations.dart';
import 'package:familyboard_mobile/models/calendar_setup.dart';
import 'package:familyboard_mobile/models/family_member.dart';
import 'package:familyboard_mobile/models/session.dart';
import 'package:familyboard_mobile/services/calendar_setup_service.dart';
import 'package:familyboard_mobile/services/connection_recovery_service.dart';
import 'package:familyboard_mobile/services/secure_storage.dart';
import 'package:familyboard_mobile/state/calendar_setup_provider.dart';
import 'package:familyboard_mobile/state/members_provider.dart';
import 'package:familyboard_mobile/state/session_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

const String _lan = 'http://192.168.1.50:3000';
const String _relay = 'https://relay.familyboard.ch/f/inst_1';

const Session _atHome = Session(
  serverUrl: _lan,
  remoteUrl: _relay,
  token: 'tok',
  deviceId: 'device_1',
  member: Member(id: 'mia', name: 'Mia', color: 'lilac', emoji: '🦄'),
  family: Family(id: 'f', name: 'Muster'),
  installationId: 'inst_1',
);
final Session _onRelay = _atHome.copyWith(activeUrl: _relay);

class _Notifier extends SessionNotifier {
  _Notifier(this.initial);

  final Session initial;

  @override
  SessionState build() => SessionState.signedIn(initial);
}

class _Store implements SecureSessionStore {
  @override
  Future<Session?> read() async => null;

  @override
  Future<void> write(Session session) async {}

  @override
  Future<void> clear() async {}
}

class _Recovery implements ConnectionRecoveryService {
  _Recovery({this.lan});

  final RecoveredConnection? lan;
  int lookups = 0;

  @override
  Future<RecoveredConnection?> findLan(Session session) async {
    lookups++;
    return lan;
  }

  @override
  Future<RecoveredConnection?> probeLan(Session session) async => null;

  @override
  Future<RecoveredConnection?> recover(Session session) async => null;
}

class _Calendar implements CalendarSetupService {
  _Calendar({this.onConnect});

  final Future<void> Function()? onConnect;
  final List<String> dialled = <String>[];

  Future<String> _connect(String provider, Session session) async {
    dialled.add('$provider ${session.effectiveUrl}');
    await onConnect?.call();
    return 'https://accounts.example/$provider';
  }

  @override
  Future<String> connectGoogle(Session session) => _connect('google', session);

  @override
  Future<String> connectMicrosoft(Session session) =>
      _connect('microsoft', session);

  @override
  // ignore: no_such_method
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late List<String> opened;

  setUp(() {
    opened = <String>[];
  });

  Future<AppL10n> pump(
    WidgetTester tester, {
    required Session session,
    required _Recovery recovery,
    required _Calendar calendar,
  }) async {
    for (final String channel in <String>[
      'plugins.flutter.io/url_launcher',
      'plugins.flutter.io/url_launcher_ios',
    ]) {
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        MethodChannel(channel),
        (MethodCall call) async {
          opened.add(
            (call.arguments as Map<Object?, Object?>)['url']! as String,
          );
          return true;
        },
      );
    }
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(500, 2400);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        retry: (int retryCount, Object error) => null,
        overrides: <Override>[
          membersProvider.overrideWith(
            (Ref ref) async => const MembersResult(
              members: <FamilyMember>[],
              me: CurrentMember(memberId: 'mia', role: MemberRole.member),
            ),
          ),
          sessionProvider.overrideWith(() => _Notifier(session)),
          sessionStoreProvider.overrideWithValue(_Store()),
          connectionRecoveryServiceProvider.overrideWithValue(recovery),
          calendarSetupServiceProvider.overrideWithValue(calendar),
          calendarStatusProvider.overrideWith(
            (Ref ref) async => const CalendarStatus(
              provider: null,
              connected: false,
              accountLabel: null,
            ),
          ),
        ],
        child: MaterialApp(
          scaffoldMessengerKey: scaffoldMessengerKey,
          locale: const Locale('de'),
          localizationsDelegates: AppL10n.localizationsDelegates,
          supportedLocales: AppL10n.supportedLocales,
          home: const SettingsScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return AppL10n.of(tester.element(find.byType(SettingsScreen)));
  }

  Session current(WidgetTester tester) => ProviderScope.containerOf(
    tester.element(find.byType(SettingsScreen)),
  ).read(sessionProvider).session!;

  testWidgets('away from home: explains it and sends nothing', (
    WidgetTester tester,
  ) async {
    final _Calendar calendar = _Calendar();
    final AppL10n l10n = await pump(
      tester,
      session: _onRelay,
      recovery: _Recovery(),
      calendar: calendar,
    );

    for (final String label in <String>[
      l10n.calendarSetupConnectGoogle,
      l10n.calendarSetupConnectMicrosoft,
    ]) {
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
      expect(find.text(l10n.calendarSetupErrorLanRequired), findsOneWidget);
      scaffoldMessengerKey.currentState!.clearSnackBars();
      await tester.pumpAndSettle();
    }
    expect(calendar.dialled, isEmpty);
    expect(opened, isEmpty);
  });

  testWidgets('stuck on the relay at home: moves to the LAN and connects', (
    WidgetTester tester,
  ) async {
    final _Calendar calendar = _Calendar();
    final AppL10n l10n = await pump(
      tester,
      session: _onRelay,
      recovery: _Recovery(
        lan: const RecoveredConnection(
          serverUrl: 'http://192.168.1.77:3000',
          installationId: 'inst_1',
        ),
      ),
      calendar: calendar,
    );

    await tester.tap(find.text(l10n.calendarSetupConnectGoogle));
    await tester.pumpAndSettle();
    expect(calendar.dialled, <String>['google http://192.168.1.77:3000']);
    expect(current(tester).isOnRelay, isFalse);
    expect(current(tester).serverUrl, 'http://192.168.1.77:3000');
    expect(find.byType(SnackBar), findsNothing);
    expect(opened, <String>['https://accounts.example/google']);
  });

  testWidgets('already on the LAN: connects without a lookup', (
    WidgetTester tester,
  ) async {
    final _Calendar calendar = _Calendar();
    final _Recovery recovery = _Recovery();
    final AppL10n l10n = await pump(
      tester,
      session: _atHome,
      recovery: recovery,
      calendar: calendar,
    );

    await tester.tap(find.text(l10n.calendarSetupConnectMicrosoft));
    await tester.pumpAndSettle();
    expect(recovery.lookups, 0);
    expect(calendar.dialled, <String>['microsoft $_lan']);
    expect(opened, <String>['https://accounts.example/microsoft']);
  });

  testWidgets('the request itself slipped onto the relay: same explanation', (
    WidgetTester tester,
  ) async {
    late WidgetTester t;
    final _Calendar calendar = _Calendar(
      onConnect: () async {
        await ProviderScope.containerOf(t.element(find.byType(SettingsScreen)))
            .read(sessionProvider.notifier)
            .applyRecoveredConnection(
              const RecoveredConnection(
                serverUrl: _relay,
                installationId: 'inst_1',
                isRemote: true,
              ),
            );
        throw const CalendarSetupException(
          CalendarSetupErrorCode.brokerUnreachable,
        );
      },
    );
    t = tester;
    final AppL10n l10n = await pump(
      tester,
      session: _atHome,
      recovery: _Recovery(),
      calendar: calendar,
    );

    await tester.tap(find.text(l10n.calendarSetupConnectGoogle));
    await tester.pumpAndSettle();
    expect(find.text(l10n.calendarSetupErrorLanRequired), findsOneWidget);
  });

  testWidgets('broker really down at home keeps its own message', (
    WidgetTester tester,
  ) async {
    final AppL10n l10n = await pump(
      tester,
      session: _atHome,
      recovery: _Recovery(),
      calendar: _Calendar(
        onConnect: () async => throw const CalendarSetupException(
          CalendarSetupErrorCode.brokerUnreachable,
        ),
      ),
    );

    await tester.tap(find.text(l10n.calendarSetupConnectGoogle));
    await tester.pumpAndSettle();
    expect(find.text(l10n.calendarSetupErrorBrokerUnreachable), findsOneWidget);
  });
}
