import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hadal/core/storage/hadal_storage_service.dart';
import 'package:hadal/core/ui/tap_gate.dart';
import 'package:hadal/features/multiplayer/data/battle_session.dart';
import 'package:hadal/features/multiplayer/data/friends.dart';
import 'package:hadal/features/multiplayer/data/muted_pilots.dart';
import 'package:hadal/features/multiplayer/data/ranked_standing.dart';
import 'package:hadal/features/multiplayer/domain/quick_message.dart';
import 'package:hadal/features/multiplayer/presentation/choice_dialog.dart';
import 'package:hadal/features/multiplayer/presentation/friends_screen.dart';
import 'package:hadal/features/multiplayer/presentation/shelf_battle_screen.dart';
import 'package:material_ui/material_ui.dart';

/// Pilots who wait together, on a host that passes on messages.
class _Waiting extends BattleSession {
  _Waiting({this.room = '', this.pilots = 6, bool talks = true})
    : super(pilotName: 'Diver') {
    receivePacket({'type': 'hello', 'v': 1, 'lobby': 1, if (talks) 'say': 1});
    update();
  }
  final String room;
  final int pilots;
  final told = <QuickMessage>[];

  @override
  void say(QuickMessage message) => told.add(message);

  void update() => receivePacket({
    'type': 'queued',
    'count': pilots,
    'names': [
      'Diver',
      'MARLIN',
      'WWWWWWWWWWWW',
      'KELP',
      'RAY',
      'ORCA_77',
    ].take(pilots).toList(),
    if (room.isEmpty) ...{
      'wait': 0,
      'votes': 0,
      'voted': false,
    } else ...{
      'room': room,
      'host': 1,
      'you': 0,
      'laps': 1,
      'duel': false,
      'ready': [2],
      'away': <int>[],
      'go': false,
      'resume': 'key',
    },
  });

  void hear(String by, QuickMessage m) =>
      receivePacket({'type': 'said', 'by': by, 'm': m.name});
}

void main() {
  setUpAll(() => HadalStorageService.instance.init());
  var clock = 0;
  final calls = <(String, Map<String, Object?>)>[];
  var blocked = <String>[];
  Object? answer;
  setUp(() {
    TapGate.testClock = () => clock += 1000;
    calls.clear();
    blocked = [];
    answer = null;
  });
  tearDown(() => TapGate.testClock = null);
  final picture = GlobalKey();

  Future<dynamic> open(
    WidgetTester tester,
    BattleSession session, {
    Size size = const Size(780, 360),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    // The key of the picture would keep the last screen alive.
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          rankedStandingProvider.overrideWith((ref) async => null),
          friendCallProvider.overrideWithValue((
            function, [
            params = const {},
          ]) async {
            if (function != 'friend_home') {
              calls.add((function, params));
              return answer;
            }
            return {
              'named': true,
              'friends': [
                {'name': 'MARLIN', 'now': 'here', 'points': null},
              ],
              for (final list in ['asking', 'waiting', 'recent', 'invites'])
                list: <Object>[],
              'blocked': blocked,
            };
          }),
        ],
        child: RepaintBoundary(
          key: picture,
          child: MaterialApp(
            home: ShelfBattleScreen(connect: () => Completer<String?>().future),
          ),
        ),
      ),
    );
    final dynamic state = tester.state(find.byType(ShelfBattleScreen));
    state.pilot = 'Diver';
    state.follow(session);
    await tester.pump();
    await tester.pump();
    return state;
  }

  Future<void> tap(WidgetTester tester, Finder what) async {
    await tester.tap(what);
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  // Look at the pictures with HADAL_SHOTS=1.
  Future<void> shot(WidgetTester tester, String name) async {
    if (Platform.environment['HADAL_SHOTS'] != '1') return;
    await tester.runAsync(() async {
      for (final e in find.byType(Image).evaluate()) {
        await precacheImage((e.widget as Image).image, e);
      }
    });
    await tester.pump();
    final box =
        picture.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    await tester.runAsync(() async {
      final image = await box.toImage(pixelRatio: 2);
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      File('build/talk-$name.png').writeAsBytesSync(png!.buffer.asUint8List());
    });
  }

  // Read out together with the name and state of the pilot.
  Finder about(String name) =>
      find.bySemanticsLabel(RegExp('^More about $name'));

  const sizes = [Size(568, 320), Size(780, 360), Size(1024, 768)];

  testWidgets('Everybody talks at once on every phone', (tester) async {
    for (final size in sizes) {
      final w = size.width.round();
      for (final room in ['', 'W8M2X7']) {
        final session = _Waiting(room: room);
        await open(tester, session, size: size);
        for (final (i, name) in [...session.names].indexed) {
          session.hear(name, QuickMessage.values[(i + 5) % 8]);
        }
        await tester.pump();
        expect(find.text(QuickMessage.close.text), findsOneWidget);
        expect(find.text('WWWWWWWWWWWW'), findsOneWidget);
        await shot(tester, '${room.isEmpty ? 'search' : 'room'}-$w');
        expect(tester.takeException(), isNull);
      }
      await tap(tester, find.bySemanticsLabel('Quick messages'));
      await shot(tester, 'say-$w');
      expect(tester.takeException(), isNull);
      // Nothing on the dialog is out of sight.
      for (final m in QuickMessage.values) {
        expect(find.text(m.text.toUpperCase()).hitTestable(), findsOneWidget);
      }
      await tap(tester, find.bySemanticsLabel('Close'));
      await tap(tester, about('KELP'));
      await shot(tester, 'menu-$w');
      expect(find.text('REPORT').hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tap(tester, find.text('REPORT'));
      await shot(tester, 'report-$w');
      expect(find.text('UNFAIR FLYING').hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('A message is chosen, and leaves after a while', (tester) async {
    final session = _Waiting(pilots: 2);
    await open(tester, session);
    await tap(tester, find.bySemanticsLabel('Quick messages'));
    await tap(tester, find.text('GOOD LUCK'));
    expect(session.told, [QuickMessage.luck]);
    expect(find.text('Say something'), findsNothing);
    session.hear('MARLIN', QuickMessage.ahoy);
    await tester.pump();
    expect(find.text('Ahoy!'), findsOneWidget);
    // The message lives on a real clock.
    await tester.runAsync(
      () => Future<void>.delayed(
        BattleSession.messageTime + const Duration(milliseconds: 50),
      ),
    );
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Ahoy!'), findsNothing);
  });

  testWidgets('No button where nobody would hear', (tester) async {
    await open(tester, _Waiting(pilots: 1));
    expect(find.bySemanticsLabel('Quick messages'), findsNothing);
    await open(tester, _Waiting(pilots: 2, talks: false));
    expect(find.bySemanticsLabel('Quick messages'), findsNothing);
  });

  testWidgets('Muted, blocked, and everybody', (tester) async {
    final session = _Waiting(room: 'W8M2X7', pilots: 4);
    blocked = ['KELP'];
    await open(tester, session);
    session
      ..hear('MARLIN', QuickMessage.ahoy)
      ..hear('KELP', QuickMessage.luck)
      ..hear('Diver', QuickMessage.blub);
    await tester.pump();
    expect(find.text('Ahoy!'), findsOneWidget);
    expect(find.text('Good luck'), findsNothing);

    await tap(tester, about('MARLIN'));
    expect(find.text('REMOVE FRIEND'), findsOneWidget);
    await tap(tester, find.text('MUTE'));
    expect(find.text('Ahoy!'), findsNothing);
    expect(find.text('Blub…'), findsOneWidget);
    // Kept for the next start of the app, and taken back.
    final next = ProviderContainer();
    addTearDown(next.dispose);
    expect(next.read(mutedProvider).names, {'MARLIN'});
    session.hear('MARLIN', QuickMessage.close);
    await tap(tester, about('MARLIN'));
    await tap(tester, find.text('SHOW MESSAGES'));
    expect(find.text('That was close'), findsOneWidget);

    await tap(tester, find.bySemanticsLabel('Quick messages'));
    await tap(tester, find.bySemanticsLabel('Hide all messages'));
    session
      ..hear('MARLIN', QuickMessage.close)
      ..hear('Diver', QuickMessage.blub);
    await tester.pump();
    expect(find.text('That was close'), findsNothing);
    // The own one still shows that it arrived.
    expect(find.text('Blub…'), findsOneWidget);
    await tap(tester, find.bySemanticsLabel('Quick messages'));
    await tap(tester, find.bySemanticsLabel('Show all messages'));
    session.hear('MARLIN', QuickMessage.close);
    await tester.pump();
    expect(find.text('That was close'), findsOneWidget);
    // Everything is taken back, also for the next test. A write under the
    // clock of a test never ends, so nothing may wait for the storage here.
    final last = ProviderContainer();
    addTearDown(last.dispose);
    expect(last.read(mutedProvider).names, isEmpty);
    expect(last.read(mutedProvider).everybody, isFalse);
    // Nothing of this is anybody else's business.
    expect(calls, isEmpty);
  });

  testWidgets('A pilot is reported, blocked and asked', (tester) async {
    await open(tester, _Waiting(room: 'W8M2X7', pilots: 4));
    await tap(tester, about('KELP'));
    await tap(tester, find.text('REPORT'));
    answer = 'unmet';
    await tap(tester, find.text('CHEATING'));
    expect(calls.single.$1, 'report_pilot');
    expect(calls.single.$2, {'p_name': 'KELP', 'p_reason': 'cheating'});
    expect(
      find.text('You can report that after a race with KELP.'),
      findsOneWidget,
    );
    answer = null;
    await tap(tester, about('KELP'));
    await tap(tester, find.text('BLOCK'));
    expect(calls.last.$2, {'p_name': 'KELP', 'p_block': true});
    answer = 'sent';
    await tap(tester, about('KELP'));
    await tap(tester, find.text('ADD FRIEND'));
    expect(calls.last.$1, 'ask_friend');
    // Nobody reports themselves.
    expect(about('Diver'), findsNothing);
  });

  test('every answer to a report has its own words', () {
    expect({
      for (final a in ['sent', 'again', 'unmet', 'slow', 'unknown'])
        reportedText('KELP', a),
    }, hasLength(5));
  });

  testWidgets('A race that starts closes what is open above it', (
    tester,
  ) async {
    for (final open0 in ['Invite friends', 'Quick messages']) {
      final session = _Waiting(room: 'W8M2X7', pilots: 2);
      await open(tester, session);
      await tap(tester, find.bySemanticsLabel(open0));
      expect(
        find.byType(FriendsScreen).evaluate().length +
            find.byType(Dialog).evaluate().length,
        1,
      );
      session.receivePacket({
        'type': 'start',
        'v': 1,
        'hz': 60,
        'seat': 0,
        'size': 2,
        'seed': 5,
        'names': ['Diver', 'MARLIN'],
        'ships': ['rov7', 'shadowRay'],
        'dnf': 1,
        'combat': 1,
      });
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.byType(FriendsScreen), findsNothing);
      expect(find.byType(Dialog), findsNothing);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('Choices come back, or nothing', (tester) async {
    final got = <int?>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async => got.add(
              await choose(context, 'Which', const [
                Choice(1, 'one'),
                Choice(2, 'two'),
                Choice(3, 'three'),
              ]),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tap(tester, find.text('open'));
    await tap(tester, find.text('THREE'));
    await tap(tester, find.text('open'));
    await tap(tester, find.bySemanticsLabel('Close'));
    expect(got, [3, null]);
  });
}
