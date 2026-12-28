// `ConnectionRecoveryService.findLan` decides whether "connect Google /
// Outlook" may start: the wall must be reachable on its own network, and a
// background probe moments earlier must not produce a false "not at home".

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:familyboard_mobile/models/session.dart';
import 'package:familyboard_mobile/services/connection_recovery_service.dart';
import 'package:familyboard_mobile/services/identity_service.dart';
import 'package:familyboard_mobile/services/mdns_discovery_service.dart';
import 'package:flutter_test/flutter_test.dart';

const String _lan = 'http://192.168.1.50:3000';
const String _alt = 'http://familyboard.local:3000';
const String _relay = 'https://relay.familyboard.ch/f/inst_1';

const Session _onRelay = Session(
  serverUrl: _lan,
  altUrl: _alt,
  remoteUrl: _relay,
  activeUrl: _relay,
  token: 'tok',
  deviceId: 'device_1',
  member: Member(id: 'm', name: 'Alex', color: 'sky', emoji: '🧑'),
  family: Family(id: 'f', name: 'The Family'),
  installationId: 'inst_1',
);

class _FakeIdentity implements IdentityService {
  _FakeIdentity(this.walls);

  /// Base URL → installationId answering there.
  final Map<String, String> walls;
  final List<String> asked = <String>[];

  @override
  Future<IdentityResult?> fetch(String baseUrl) async {
    asked.add(baseUrl);
    final String? id = walls[baseUrl];
    return id == null ? null : IdentityResult(installationId: id);
  }
}

class _FakeDiscovery implements MdnsDiscoveryService {
  _FakeDiscovery([this.hosts = const <DiscoveredHost>[]]);

  final List<DiscoveredHost> hosts;
  int scans = 0;

  @override
  Future<List<DiscoveredHost>> discover() async {
    scans++;
    return hosts;
  }
}

class _FakeConnectivity implements Connectivity {
  _FakeConnectivity(this.active);

  final List<ConnectivityResult> active;

  @override
  Future<List<ConnectivityResult>> checkConnectivity() async => active;

  @override
  Stream<List<ConnectivityResult>> get onConnectivityChanged =>
      const Stream<List<ConnectivityResult>>.empty();
}

void main() {
  late _FakeIdentity identity;
  late _FakeDiscovery discovery;

  ConnectionRecoveryService service({
    Map<String, String> walls = const <String, String>{},
    List<DiscoveredHost> hosts = const <DiscoveredHost>[],
    List<ConnectivityResult> active = const <ConnectivityResult>[
      ConnectivityResult.wifi,
    ],
  }) {
    identity = _FakeIdentity(walls);
    discovery = _FakeDiscovery(hosts);
    return ConnectionRecoveryService(
      identityService: identity,
      discoveryService: discovery,
      connectivity: _FakeConnectivity(active),
    );
  }

  test('finds the wall right after a throttled background probe', () async {
    final ConnectionRecoveryService s = service(
      walls: <String, String>{_lan: 'inst_1'},
    );
    expect(await s.probeLan(_onRelay), isNotNull);
    expect(await s.probeLan(_onRelay), isNull, reason: 'throttled');

    final RecoveredConnection? found = await s.findLan(_onRelay);
    expect(found?.serverUrl, _lan);
    expect(found?.isRemote, isFalse);
    expect(discovery.scans, 0);
  });

  test('falls back to the alt URL, then to mDNS after an IP change', () async {
    expect(
      (await service(
        walls: <String, String>{_alt: 'inst_1'},
      ).findLan(_onRelay))?.serverUrl,
      _alt,
    );

    final RecoveredConnection? viaMdns = await service(
      walls: <String, String>{'http://192.168.1.77:3000': 'inst_1'},
      hosts: const <DiscoveredHost>[
        DiscoveredHost(address: '192.168.1.77', port: 3000),
      ],
    ).findLan(_onRelay);
    expect(viaMdns?.serverUrl, 'http://192.168.1.77:3000');
  });

  test('never accepts another wall and never asks the relay', () async {
    final ConnectionRecoveryService s = service(
      walls: <String, String>{
        _lan: 'someone_else',
        _alt: 'someone_else',
        'http://192.168.1.77:3000': 'someone_else',
        _relay: 'inst_1',
      },
      hosts: const <DiscoveredHost>[
        DiscoveredHost(address: '192.168.1.77', port: 3000),
      ],
    );
    expect(await s.findLan(_onRelay), isNull);
    expect(identity.asked, isNot(contains(_relay)));
  });

  test('on plain cellular it answers without probing', () async {
    final ConnectionRecoveryService s = service(
      active: const <ConnectivityResult>[ConnectivityResult.mobile],
    );
    expect(await s.findLan(_onRelay), isNull);
    expect(identity.asked, isEmpty);
    expect(discovery.scans, 0);
  });

  test('cellular plus VPN still probes the home network', () async {
    final RecoveredConnection? found = await service(
      walls: <String, String>{_lan: 'inst_1'},
      active: const <ConnectivityResult>[
        ConnectivityResult.mobile,
        ConnectivityResult.vpn,
      ],
    ).findLan(_onRelay);
    expect(found?.serverUrl, _lan);
  });
}
