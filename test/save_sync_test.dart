import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hadal/core/dev/dev_mode.dart';
import 'package:hadal/core/storage/hadal_storage_service.dart';
import 'package:hadal/features/descent/progress/descent_progress.dart';
import 'package:hadal/features/descent/progress/save_link.dart';
import 'package:hadal/features/descent/progress/save_sync.dart';
import 'package:hadal/features/descent/sim/ship_spec.dart';

/// Follows load_progress and save_progress in the cloud_saves migration.
class _Server {
  int revision = 0;
  String? id;
  Map<String, dynamic>? data, replaced;
  final delivered = <String, String>{};
  int lumen = 0, saves = 0;

  int save(String phone, PendingSave s) {
    if (s.revision != revision) return s.id == id ? revision : 0;
    if (s.replace) replaced = data;
    revision++;
    saves++;
    id = s.id;
    data = jsonDecode(jsonEncode(s.data)) as Map<String, dynamic>;
    delivered[phone] = s.id;
    return revision;
  }
}

class _Phone implements SaveGateway {
  _Phone(this.server);
  _Server server;
  final _changes = StreamController<void>.broadcast();
  @override
  String? account = 'pilot';
  bool offline = false, loseReply = false;
  Future<void> Function()? onSave;

  @override
  Stream<void> get changes => _changes.stream;

  @override
  Future<({CloudSave? save, int lumen})> load(String phone) async {
    if (offline) throw TimeoutException('offline');
    return (
      save: server.data == null
          ? null
          : (
              revision: server.revision,
              data: jsonDecode(jsonEncode(server.data)) as Map<String, dynamic>,
              delivered: server.delivered[phone],
            ),
      lumen: server.lumen,
    );
  }

  @override
  Future<int> save(String phone, PendingSave save) async {
    if (offline) throw TimeoutException('offline');
    await onSave?.call();
    final revision = server.save(phone, save);
    if (loseReply) throw TimeoutException('reply lost');
    return revision;
  }
}

/// One installed app. Storage is shared by the test process, so each phone
/// keeps its own copy of the entry and puts it back when it is used.
class _App {
  _App(_Server server) : net = _Phone(server);
  final _Phone net;
  Map<String, dynamic>? _disk;
  late ProviderContainer _box;

  Future<T> use<T>(FutureOr<T> Function() action) async {
    final store = HadalStorageService.instance;
    await store.clearForTest();
    if (_disk case final d?) await store.writeMap('descent_v2', d);
    _box = ProviderContainer(
      overrides: [saveGatewayProvider.overrideWithValue(net)],
    );
    _box.read(saveSyncProvider);
    final result = await action();
    if (store.readMap('descent_v2') case final d?) _disk = jsonMap(d);
    _box.dispose();
    return result;
  }

  DescentProgressController get game =>
      _box.read(descentProgressProvider.notifier);
  DescentProgress get progress => _box.read(descentProgressProvider);
  SaveSync get sync => _box.read(saveSyncProvider.notifier);
  SaveState get state => _box.read(saveSyncProvider);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => HadalStorageService.instance.init());

  late _Server server;
  late _App a, b;
  setUp(() async {
    await HadalStorageService.instance.clearForTest();
    server = _Server();
    a = _App(server);
    b = _App(server);
  });

  Future<void> earn(_App app, int lumen) => app.use(() async {
    app.game.grantLumen(lumen);
    await app.sync.sync();
    expect(app.state.status, SaveStatus.saved);
  });

  test('without an account nothing leaves the phone', () async {
    a.net.account = null;
    await a.use(() async {
      a.game.grantLumen(5);
      await a.sync.sync();
      expect(a.state.status, SaveStatus.local);
      expect(a.progress.lumen, 305);
    });
    expect(server.saves, 0);
  });

  test('first save, then only real changes are sent', () async {
    await earn(a, 100);
    expect(server.data!['lumen'], 400);
    expect(server.data, isNot(contains('developer')));
    expect(server.data, isNot(contains('onlineLumen')));
    await a.use(() => a.sync.sync());
    expect(server.saves, 1);
  });

  test('a new phone takes the account save', () async {
    await earn(a, 100);
    await b.use(() async {
      await b.sync.sync();
      expect(b.state.status, SaveStatus.saved);
      expect(b.progress.lumen, 400);
    });
  });

  test('two phones apart add up, whoever connects first', () async {
    await earn(a, 100);
    await b.use(() => b.sync.sync());
    await earn(b, 7);
    await earn(a, 30);
    await b.use(() async {
      await b.sync.sync();
      expect(b.progress.lumen, 437);
    });
    expect(server.data!['lumen'], 437);
  });

  test('a lost reply never counts twice', () async {
    await earn(a, 100);
    await b.use(() => b.sync.sync());
    a.net.loseReply = true;
    await a.use(() async {
      a.game.grantLumen(50);
      await a.sync.sync();
      expect(a.state.status, SaveStatus.waiting);
    });
    expect(server.data!['lumen'], 450);
    // Another phone builds on it before the first one hears back.
    await earn(b, 5);
    a.net.loseReply = false;
    await a.use(() async {
      a.game.grantLumen(1);
      await a.sync.sync();
      expect(a.progress.lumen, 456);
    });
    expect(server.data!['lumen'], 456);
  });

  test('a save that never arrived is sent again', () async {
    await earn(a, 100);
    a.net.offline = true;
    await a.use(() async {
      a.game.grantLumen(50);
      await a.sync.sync();
      expect(a.state.status, SaveStatus.waiting);
      expect(a.progress.lumen, 450);
    });
    a.net.offline = false;
    await a.use(() async {
      await a.sync.sync();
      expect(a.state.status, SaveStatus.saved);
    });
    expect(server.data!['lumen'], 450);
    expect(server.saves, 2);
  });

  test('another phone saving in between is combined, not overwritten', () async {
    await earn(a, 100);
    await b.use(() => b.sync.sync());
    final other = jsonMap(server.data!)..['lumen'] = 420;
    a.net.onSave = () async {
      a.net.onSave = null;
      server.save('b', (
        id: 'other',
        revision: server.revision,
        data: other,
        replace: false,
      ));
    };
    await earn(a, 3);
    expect(server.data!['lumen'], 423);
  });

  test('play while a save is on its way is kept and sent next', () async {
    a.net.onSave = () async {
      a.net.onSave = null;
      a.game.grantLumen(9);
    };
    await earn(a, 100);
    await a.use(() async {
      expect(a.progress.lumen, 409);
      await a.sync.sync();
    });
    expect(server.data!['lumen'], 409);
  });

  group('two different saves', () {
    setUp(() async {
      await earn(a, 100);
      await b.use(() async {
        b.game.grantLumen(5000);
        await b.sync.sync();
        expect(b.state.status, SaveStatus.choose);
        expect(b.state.cloud!.data['lumen'], 400);
      });
      expect(server.data!['lumen'], 400);
    });

    test('keeping the account save puts the phone aside', () async {
      await b.use(() async {
        await b.sync.sync();
        await b.sync.useCloud();
        expect(b.state.status, SaveStatus.saved);
        expect(b.progress.lumen, 400);
        expect(
          HadalStorageService.instance.readMap('descent_v2_replaced')!['lumen'],
          5300,
        );
      });
    });

    test('keeping this phone puts the account save aside', () async {
      await b.use(() async {
        await b.sync.sync();
        b.net.loseReply = true;
        await b.sync.usePhone();
        expect(b.state.status, SaveStatus.waiting);
        b.net.loseReply = false;
        await b.sync.sync();
        expect(b.state.status, SaveStatus.saved);
      });
      expect(server.data!['lumen'], 5300);
      expect(server.replaced!['lumen'], 400);
      expect(server.saves, 2);
    });

    test('the pilot is asked again if the account save moved on', () async {
      await b.use(() async {
        await b.sync.sync();
        server.save('a', (
          id: 'newer',
          revision: server.revision,
          data: {...server.data!, 'lumen': 401},
          replace: false,
        ));
        await b.sync.usePhone();
        expect(b.state.status, SaveStatus.choose);
        expect(b.state.cloud!.data['lumen'], 401);
      });
    });
  });

  test('online winnings are one balance and never uploaded', () async {
    server.lumen = 1300;
    final ship = ShipSpec.all.firstWhere(
      (s) => s.unlock == ShipUnlockKind.lumen,
    );
    await a.use(() async {
      await a.sync.sync();
      expect(a.progress.lumen, 1600);
      expect(a.game.buyShip(ship.id), isTrue);
      await a.sync.sync();
      expect(a.progress.lumen, 1600 - ship.price);
    });
    expect(server.data!['lumen'], 300 - ship.price);
    await b.use(() async {
      await b.sync.sync();
      expect(b.progress.lumen, 1600 - ship.price);
      expect(b.progress.ownedShips, contains(ship.id));
    });
    // Another account without winnings never starts in debt.
    a.net
      ..account = 'other'
      ..server = _Server();
    await a.use(() async {
      await a.sync.sync();
      expect(a.progress.lumen, 0);
    });
  });

  test('a save from a newer game is left alone', () async {
    await earn(a, 100);
    server.data!['v'] = DescentProgress.version + 1;
    await a.use(() async {
      a.game.grantLumen(1);
      await a.sync.sync();
      expect(a.state.status, SaveStatus.update);
      expect(a.progress.lumen, 401);
    });
    expect(server.saves, 1);
  });

  test('developer saves stay on the phone until made real', () async {
    await earn(a, 100);
    addTearDown(() => DevMode.instance.enabled = false);
    await a.use(() async {
      DevMode.instance.enabled = true;
      a.game.devGrantEverything();
      server.lumen = 60;
      await a.sync.sync();
      expect(a.state.status, SaveStatus.developer);
      expect(a.progress.onlineLumen, 60);
      a.game.devReset();
      await a.sync.sync();
      expect(a.state.status, SaveStatus.developer);
      expect(server.saves, 1);
      a.game.grantLumen(1);
      a.game.devMakeReal();
      await a.sync.sync();
      expect(a.state.status, SaveStatus.choose);
    });
  });

  test('an old save on a developer phone counts as developer', () async {
    addTearDown(() => DevMode.instance.enabled = false);
    DevMode.instance.enabled = true;
    a._disk = const DescentProgress(offlineLumen: 99999).toMap()
      ..remove('developer');
    await a.use(() => expect(a.progress.developer, isTrue));
    DevMode.instance.enabled = false;
    await a.use(() => expect(a.progress.developer, isTrue));
  });

  testWidgets('a failed save waits longer each time, a change waits a moment', (
    tester,
  ) async {
    a.net.offline = true;
    var tries = 0;
    final box = ProviderContainer(
      overrides: [
        saveGatewayProvider.overrideWithValue(
          _Counting(server, () => tries++)..offline = true,
        ),
      ],
    );
    final sync = box.read(saveSyncProvider.notifier);
    box.read(descentProgressProvider.notifier).setOnlineLumen(1);
    await tester.pump(const Duration(seconds: 19));
    expect(tries, 0);
    await tester.pump(const Duration(seconds: 2));
    expect(tries, 1);
    await tester.pump(const Duration(minutes: 1));
    expect(tries, 2);
    await tester.pump(const Duration(minutes: 1));
    expect(tries, 2);
    await tester.pump(const Duration(minutes: 1));
    expect(tries, 3);
    await tester.runAsync(sync.sync);
    box.dispose();
  });
}

class _Counting extends _Phone {
  _Counting(super.server, this.count);
  final void Function() count;
  @override
  Future<({CloudSave? save, int lumen})> load(String phone) {
    count();
    return super.load(phone);
  }
}
