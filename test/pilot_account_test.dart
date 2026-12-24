import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hadal/core/storage/hadal_storage_service.dart';
import 'package:hadal/core/ui/tap_gate.dart';
import 'package:hadal/features/descent/progress/save_sync.dart';
import 'package:hadal/features/descent/ui/account_panel.dart';
import 'package:hadal/features/descent/ui/meta_panels.dart';
import 'package:hadal/features/multiplayer/data/pilot_account.dart';
import 'package:hadal/features/multiplayer/domain/pilot_name.dart';
import 'package:material_ui/material_ui.dart';

/// Accounts by Google token, as the server would hold them.
class _Accounts implements AccountGateway {
  _Accounts([this.pilot]);
  @override
  Pilot? pilot;
  final google = <String, Pilot>{};
  final names = <String, String>{};
  final deleted = <String>[];
  bool offline = false, gone = false;
  final _changes = StreamController<void>.broadcast(sync: true);
  @override
  Stream<void> get changes => _changes.stream;

  void _online() {
    if (offline) throw TimeoutException('offline');
  }

  @override
  Future<void> link(String idToken) async {
    _online();
    if (gone) throw AccountGone();
    if (google.containsKey(idToken)) throw GoogleTaken();
    google[idToken] = pilot = (
      id: pilot!.id,
      guest: false,
      email: 'pilot@example.com',
    );
    _changes.add(null);
  }

  @override
  Future<void> signIn(String idToken) async {
    _online();
    pilot = google[idToken] ??= (
      id: 'new-$idToken',
      guest: false,
      email: 'pilot@example.com',
    );
    _changes.add(null);
  }

  @override
  Future<void> delete() async {
    _online();
    deleted.add(pilot!.id);
  }

  @override
  Future<void> signOut() async {
    pilot = null;
    _changes.add(null);
  }

  @override
  Future<String?> name() async => names[pilot!.id];
}

class _Google implements GooglePicker {
  String? token = 'g1';
  final forgotten = <bool>[];
  @override
  Future<String?> pick() async => token;
  @override
  Future<void> forget({bool revoke = false}) async => forgotten.add(revoke);
}

class _Sync extends SaveSync {
  int calls = 0;
  @override
  SaveState build() => const SaveState(SaveStatus.saved);
  @override
  Future<void> sync() async => calls++;
}

const Pilot _guest = (id: 'guest', guest: true, email: null);
const Pilot _owner = (id: 'owner', guest: false, email: 'pilot@example.com');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  var now = 0;
  setUpAll(() => HadalStorageService.instance.init());
  setUp(() async {
    TapGate.testClock = () => now += 1000;
    await HadalStorageService.instance.writeMap(onlinePilotKey, {
      'name': 'Reef',
    });
  });
  tearDown(() => TapGate.testClock = null);

  late _Accounts accounts;
  late _Google google;
  late _Sync sync;
  late ProviderContainer box;
  PilotAccount start([Pilot? pilot]) {
    accounts = _Accounts(pilot);
    google = _Google();
    sync = _Sync();
    box = ProviderContainer(
      overrides: [
        accountGatewayProvider.overrideWithValue(accounts),
        googlePickerProvider.overrideWithValue(google),
        saveSyncProvider.overrideWith(() => sync),
      ],
    );
    addTearDown(box.dispose);
    return box.read(pilotAccountProvider.notifier);
  }

  AccountState current() => box.read(pilotAccountProvider);
  String? name() =>
      HadalStorageService.instance.readMap(onlinePilotKey)?['name'] as String?;

  test('a guest keeps the same pilot and name', () async {
    await start(_guest).connectGoogle();
    expect(current().pilot, (
      id: 'guest',
      guest: false,
      email: 'pilot@example.com',
    ));
    expect((current().busy, current().message, name()), (false, '', 'Reef'));
    expect(accounts.deleted, isEmpty);
  });

  test('after a reinstall the pilot and its name come back', () async {
    final account = start();
    accounts.google['g1'] = _owner;
    accounts.names['owner'] = 'Tide';
    await account.connectGoogle();
    expect(current().pilot, _owner);
    expect(name(), 'Tide');
  });

  test('a taken Google account switches only after a yes', () async {
    final account = start(_guest);
    accounts.google['g1'] = _owner;
    accounts.names['owner'] = 'Tide';
    await account.connectGoogle();
    expect((current().taken, current().pilot), (true, _guest));
    await account.cancelSwitch();
    expect((current().taken, current().pilot), (false, _guest));
    expect(accounts.deleted, isEmpty);
    // Without a question on screen there is nothing to say yes to.
    await account.switchPilot();
    expect(current().pilot, _guest);

    await account.connectGoogle();
    await account.switchPilot();
    expect(current().pilot, _owner);
    expect(accounts.deleted, ['guest']);
    expect(name(), 'Tide');
  });

  test('an offline switch deletes nothing', () async {
    final account = start(_guest);
    accounts.google['g1'] = _owner;
    await account.connectGoogle();
    accounts.offline = true;
    await account.switchPilot();
    expect(current().pilot, _guest);
    expect(current().message, isNotEmpty);
    expect(accounts.deleted, isEmpty);
  });

  test('a pilot with Google is never deleted by switching', () async {
    final account = start(_guest);
    accounts.google['g1'] = _owner;
    await account.connectGoogle();
    accounts.pilot = _owner;
    await account.switchPilot();
    expect(accounts.deleted, isEmpty);
    expect(current().pilot, _owner);
  });

  test('a session whose account is gone opens Google instead', () async {
    final account = start(_guest);
    accounts.gone = true;
    await account.connectGoogle();
    expect(current().pilot!.id, 'new-g1');
  });

  test('closing the Google sheet changes nothing', () async {
    final account = start(_guest);
    google.token = null;
    await account.connectGoogle();
    expect((current().pilot, current().busy), (_guest, false));
    expect(accounts.google, isEmpty);
  });

  test('sign out saves first and frees the name for a guest', () async {
    await start(_owner).signOut();
    expect(sync.calls, 1);
    expect((current().pilot, name()), (null, null));
    expect(google.forgotten, [false]);
  });

  test('deleting removes the account, or says that it did not', () async {
    final account = start(_owner);
    accounts.offline = true;
    await account.deleteAccount();
    expect(current().pilot, _owner);
    expect(current().message, startsWith('Nothing was deleted'));
    accounts.offline = false;
    await account.deleteAccount();
    expect((current().pilot, name()), (null, null));
    expect(accounts.deleted, ['owner']);
    expect(google.forgotten, [true]);
  });

  for (final (shot, pilot, texts) in <(String, Pilot?, List<String>)>[
    ('none', null, ['PLAYING OFFLINE', 'Continue with Google']),
    ('guest', _guest, ['GUEST PILOT', 'Continue with Google']),
    ('google', _owner, ['SIGNED IN WITH GOOGLE', 'SIGN OUT']),
  ]) {
    testWidgets('account panel, $shot', (tester) async {
      tester.view.physicalSize = const Size(2340, 1080);
      tester.view.devicePixelRatio = 2.75;
      addTearDown(tester.view.reset);
      start(pilot);
      final key = GlobalKey();
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: box,
          child: RepaintBoundary(
            key: key,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              home: const Scaffold(
                backgroundColor: Color(0xFF041726),
                body: Center(child: FitPanel(child: AccountPanel())),
              ),
            ),
          ),
        ),
      );
      Future<void> save(String name) => tester.runAsync(() async {
        await precacheImage(
          const AssetImage('assets/images/google_g.png'),
          key.currentContext!,
        );
        await tester.pump();
        final box =
            key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final png = await (await box.toImage(
          pixelRatio: 1.5,
        )).toByteData(format: ui.ImageByteFormat.png);
        File('build/descent_snapshots/ui_account_$name.png')
          ..createSync(recursive: true)
          ..writeAsBytesSync(png!.buffer.asUint8List());
      });
      await save(shot);
      for (final t in texts) {
        expect(find.text(t), findsOneWidget);
      }
      expect(find.byType(Scrollable), findsNothing);
      if (pilot == null) {
        expect(find.text('Delete account'), findsNothing);
      } else {
        await tester.tap(find.text('Delete account'));
        await tester.pump();
        expect(find.text('DELETE THIS ACCOUNT?'), findsOneWidget);
        await save('${shot}_delete');
        await tester.tap(find.text('KEEP ACCOUNT'));
        await tester.pump();
        expect(accounts.deleted, isEmpty);
        expect(find.text('Delete account'), findsOneWidget);
      }
      expect(tester.takeException(), isNull);
    });
  }
}
