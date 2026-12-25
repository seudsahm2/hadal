import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hadal/features/multiplayer/data/online_rules.dart';
import 'package:hadal/core/storage/hadal_storage_service.dart';
import 'package:hadal/core/ui/tap_gate.dart';
import 'package:hadal/features/descent/progress/descent_progress.dart';
import 'package:hadal/features/descent/ui/descent_home_screen.dart';
import 'package:hadal/features/multiplayer/data/friends.dart';
import 'package:hadal/features/multiplayer/data/leaderboard.dart';
import 'package:hadal/features/multiplayer/data/pilot_comparison.dart';
import 'package:hadal/features/multiplayer/data/ranked_standing.dart';
import 'package:hadal/features/multiplayer/data/running_race.dart';
import 'package:hadal/features/multiplayer/presentation/compare_pilots_screen.dart';
import 'package:hadal/features/multiplayer/presentation/friends_screen.dart';
import 'package:hadal/features/multiplayer/presentation/shelf_battle_screen.dart';
import 'package:material_ui/material_ui.dart';

import 'compare_pilots_test.dart' show pair, pilot;

/// The database as far as friends are concerned.
class _Database {
  Map<String, dynamic>? home = page();
  Object? answer = 'sent';

  /// What my_rivals knows about the marked pilots.
  List<Map<String, Object?>> rivals = [];

  /// The function that fails.
  String? noAnswer;
  bool offline = false;
  Duration trip = const Duration(milliseconds: 50);

  /// Answers of friend_home that are given by hand, the oldest first.
  List<Completer<Object?>>? held;
  final calls = <(String, Map<String, Object?>)>[];

  int get looks => calls.where((c) => c.$1 == 'friend_home').length;
  List<(String, Map<String, Object?>)> get acts => [
    for (final c in calls)
      if (c.$1 != 'friend_home') c,
  ];

  Future<Object?> call(
    String function, [
    Map<String, Object?> params = const {},
  ]) async {
    calls.add((function, params));
    if (offline || function == noAnswer) throw TimeoutException('offline');
    if (function == 'my_rivals') return {'at': 'then', 'rivals': rivals};
    if (function != 'friend_home') {
      final now = answer;
      await Future<void>.delayed(trip);
      return now;
    }
    if (held case final held?) {
      final next = Completer<Object?>();
      held.add(next);
      return next.future;
    }
    return home;
  }

  static Map<String, dynamic> page({
    bool named = true,
    List<Map<String, dynamic>> friends = const [],
    List<String> asking = const [],
    List<String> waiting = const [],
    List<String> blocked = const [],
    List<String> recent = const [],
    List<String> rivals = const [],
    List<Map<String, dynamic>> invites = const [],
  }) => {
    'named': named,
    'friends': friends,
    'asking': asking,
    'waiting': waiting,
    'blocked': blocked,
    'recent': recent,
    'rivals': rivals,
    'invites': invites,
  };
}

Map<String, dynamic> friend(String name, [String now = 'here', int? points]) =>
    {'name': name, 'now': now, 'points': points};

Map<String, Object?> rival(
  String name, {
  int me = 0,
  int them = 0,
  double? beaten,
}) => {
  'name': name,
  'races': me + them,
  'me': me,
  'them': them,
  'beaten': beaten,
};

void main() {
  setUpAll(OnlineRules.accept);
  setUpAll(() => HadalStorageService.instance.init());
  var clock = 0;
  late _Database db;
  setUp(() {
    db = _Database();
    TapGate.testClock = () => clock += 1000;
  });
  tearDown(() => TapGate.testClock = null);
  final picture = GlobalKey();

  Future<void> open(
    WidgetTester tester,
    Widget home, {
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
          friendCallProvider.overrideWithValue(db.call),
          rankedStandingProvider.overrideWith((ref) async => null),
          leaderboardProvider.overrideWith(
            (ref, ask) async => const Standings(
              rows: [StandingRow(place: 1, name: 'KELP', value: 2300)],
            ),
          ),
          pilotComparisonProvider.overrideWith(
            (ref, name) async => pair(pilot('Diver'), pilot(name)),
          ),
        ],
        child: MaterialApp(
          home: RepaintBoundary(key: picture, child: home),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
  }

  final invited = <String>[], compared = <String>[];
  Future<void> openFriends(
    WidgetTester tester, {
    Size size = const Size(780, 360),
  }) {
    invited.clear();
    compared.clear();
    return open(
      tester,
      Scaffold(
        backgroundColor: const Color(0xff062538),
        body: FriendsScreen(onInvite: invited.add, onCompare: compared.add),
      ),
      size: size,
    );
  }

  /// The lobby. Signing in never ends, so a session stays as the test sets it.
  Future<dynamic> openLobby(
    WidgetTester tester, {
    Size size = const Size(780, 360),
    String name = 'Diver',
  }) async {
    await open(
      tester,
      ShelfBattleScreen(connect: () => Completer<String?>().future),
      size: size,
    );
    final dynamic state = tester.state(find.byType(ShelfBattleScreen));
    state.pilot = name;
    tester.element(find.byType(ShelfBattleScreen)).markNeedsBuild();
    await tester.pump();
    return state;
  }

  Future<void> settle(WidgetTester tester) async {
    // Longer than any page takes to open.
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> tap(WidgetTester tester, Finder what) async {
    await tester.tap(what);
    await settle(tester);
  }

  Finder labelled(String label) => find.bySemanticsLabel(label);

  void room(dynamic state, {int count = 1, bool host = true}) =>
      state.session.receivePacket({
        'type': 'queued',
        'count': count,
        'names': ['Diver', 'MARLIN'].take(count).toList(),
        'room': 'W8M2X7',
        'host': host ? 0 : 1,
        'you': 0,
        'laps': 1,
        'duel': false,
        'ready': <int>[],
        'away': <int>[],
        'go': false,
        'resume': 'key',
      });

  void race(dynamic state) => state.session.receivePacket({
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
      File('build/fr-$name.png').writeAsBytesSync(png!.buffer.asUint8List());
    });
  }

  const sizes = [Size(568, 320), Size(780, 360), Size(1024, 768)];

  testWidgets('Every list fits every phone', (tester) async {
    for (final size in sizes) {
      final w = size.width.round();
      db.home = _Database.page(
        friends: [
          friend('WWWWWWWWWWWW', 'here', 2204),
          friend('NAUTILUS_123', 'racing', 1030),
          for (var i = 0; i < 8; i++) friend('PILOT_$i', 'away'),
        ],
        asking: ['WWWWWWWWWWWM', 'MARLIN'],
        waiting: ['KELP'],
        recent: ['RAY', 'WWWWWWWWWWMM'],
        blocked: ['PIKE'],
        rivals: ['KELP', 'MARLIN', 'NAUTILUS_123', 'WWWWWWWWWWWW'],
      );
      db.rivals = [
        rival('WWWWWWWWWWWW', me: 3, beaten: 48.5),
        rival('NAUTILUS_123', me: 102, them: 98),
        rival('KELP'),
        rival('MARLIN', them: 1),
      ];
      await openFriends(tester, size: size);
      expect(find.text('In the menus'), findsOneWidget);
      expect(find.text('Racing'), findsOneWidget);
      expect(find.text('Not here'), findsNWidgets(6));
      expect(find.text('PILOT_6'), findsNothing);
      await shot(tester, 'friends-$w');
      await tap(tester, find.textContaining('Requests'));
      expect(find.text('Asks to be friends'), findsNWidgets(2));
      expect(find.text('Waiting for an answer'), findsOneWidget);
      await shot(tester, 'requests-$w');
      await tap(tester, find.text('Rivals  1'));
      expect(find.text('Beat your best time: 48.50 s'), findsOneWidget);
      expect(find.text('You 102  ·  Them 98  ·  200 races'), findsOneWidget);
      expect(find.text('No race together yet'), findsOneWidget);
      expect(find.text('You 0  ·  Them 1  ·  1 race'), findsOneWidget);
      await shot(tester, 'rivals-$w');
      await tap(tester, find.text('Recent pilots'));
      expect(find.text('Raced you lately'), findsNWidgets(2));
      await shot(tester, 'recent-$w');
      await tap(tester, find.text('Blocked').first);
      expect(find.text('PIKE'), findsOneWidget);
      await tap(tester, find.text('ADD FRIEND'));
      await shot(tester, 'add-$w');
      expect(tester.takeException(), isNull);

      db.home = _Database.page();
      await openFriends(tester, size: size);
      expect(find.textContaining('No friends yet'), findsOneWidget);
      await shot(tester, 'nobody-$w');
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('A beaten record is told until the pilot looks', (tester) async {
    db
      ..home = _Database.page(rivals: ['KELP', 'RAY'])
      ..rivals = [rival('KELP', beaten: 48.5), rival('RAY', me: 1)];
    await openLobby(tester);
    Finder badge() =>
        find.byWidgetPredicate((w) => w is Badge && w.isLabelVisible);
    expect(badge(), findsOneWidget);
    await tap(tester, labelled('Friends'));
    expect(find.text('Rivals  1'), findsOneWidget);
    // Only looking at them counts as seen.
    expect(db.acts.map((c) => c.$1), everyElement('my_rivals'));
    await tap(tester, find.text('Rivals  1'));
    expect(db.acts.last.$1, 'see_rivals');
    expect(db.acts.last.$2, {'p_at': 'then'});
    // It can still be read, but does not ask for attention any more.
    expect(find.text('Beat your best time: 48.50 s'), findsOneWidget);
    expect(find.text('Rivals'), findsOneWidget);
    final asked = db.acts.length;
    await tap(tester, labelled('Side by side with KELP'));
    expect(find.byType(ComparePilotsScreen), findsOneWidget);
    await tap(tester, labelled('Back'));
    await tap(tester, labelled('Back'));
    expect(find.byType(FriendsScreen), findsNothing);
    expect(badge(), findsNothing);
    expect(db.acts.skip(asked).where((c) => c.$1 == 'see_rivals'), isEmpty);
  });

  testWidgets('A pilot is marked and taken back in their menu', (tester) async {
    db
      ..home = _Database.page(friends: [friend('MARLIN')])
      ..answer = 'marked';
    await openFriends(tester);
    await tap(tester, labelled('More about MARLIN'));
    db
      ..home = _Database.page(friends: [friend('MARLIN')], rivals: ['MARLIN'])
      ..rivals = [rival('MARLIN', me: 2)];
    // Nobody is marked, so there was nothing to ask.
    expect(db.acts, isEmpty);
    await tap(tester, find.text('MARK AS RIVAL'));
    expect(db.acts.first.$1, 'mark_rival');
    expect(db.acts.first.$2, {'p_name': 'MARLIN', 'p_yes': true});
    expect(find.textContaining('MARLIN is your rival.'), findsOneWidget);
    await tap(tester, find.text('Rivals'));
    expect(find.text('You 2  ·  Them 0  ·  2 races'), findsOneWidget);
    db
      ..home = _Database.page(friends: [friend('MARLIN')])
      ..answer = 'gone';
    await tap(tester, labelled('More about MARLIN'));
    await tap(tester, find.text('NOT A RIVAL'));
    expect(db.acts.last.$2, {'p_name': 'MARLIN', 'p_yes': false});
    expect(find.textContaining('No rivals yet'), findsOneWidget);
  });

  testWidgets('Rivals without their scores, and then with them', (
    tester,
  ) async {
    db
      ..home = _Database.page(rivals: ['KELP', 'RAY'])
      ..rivals = [rival('KELP', me: 1), rival('RAY', me: 2)]
      ..noAnswer = 'my_rivals';
    await openFriends(tester);
    await tap(tester, find.text('Rivals'));
    expect(find.text('KELP'), findsOneWidget);
    // Unknown is not the same as none.
    expect(find.text('No race together yet'), findsNothing);
    db.noAnswer = null;
    await tap(tester, find.text('Friends').last);
    await tap(tester, find.text('Rivals'));
    expect(find.text('You 1  ·  Them 0  ·  1 race'), findsOneWidget);

    // One is taken back, and the connection is gone again.
    db
      ..home = _Database.page(rivals: ['RAY'])
      ..noAnswer = 'my_rivals';
    await tester.pump(FriendsWatch.every);
    await settle(tester);
    expect(find.text('KELP'), findsNothing);
    expect(find.text('You 2  ·  Them 0  ·  2 races'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('More friends than a page, and the page that went away', (
    tester,
  ) async {
    db.home = _Database.page(
      friends: [for (var i = 0; i < 9; i++) friend('PILOT_$i')],
    );
    await openFriends(tester);
    expect(find.text('PILOT_8'), findsNothing);
    await tap(tester, labelled('Next page'));
    expect(find.text('PILOT_8'), findsOneWidget);
    expect(find.text('PILOT_0'), findsNothing);
    db.home = _Database.page(friends: [friend('PILOT_0')]);
    await tester.pump(FriendsWatch.every);
    await tester.pump();
    expect(find.text('PILOT_0'), findsOneWidget);
  });

  testWidgets('A friend is asked by name, and the answer is told', (
    tester,
  ) async {
    await openFriends(tester);
    await tap(tester, find.text('ADD FRIEND'));
    await tester.enterText(find.byType(TextField), 'no');
    await tap(tester, find.text('ASK'));
    expect(find.text('That is not a pilot name'), findsOneWidget);
    expect(db.acts, isEmpty);
    await tester.enterText(find.byType(TextField), ' MARLIN ');
    db.home = _Database.page(waiting: ['MARLIN']);
    await tap(tester, find.text('ASK'));
    expect(db.acts.single.$1, 'ask_friend');
    expect(db.acts.single.$2, {'p_name': 'MARLIN'});
    expect(find.text('Request sent to MARLIN.'), findsOneWidget);
    await tap(tester, find.text('Requests'));
    expect(find.text('MARLIN'), findsOneWidget);

    db.offline = true;
    await tap(tester, labelled('Take back the request to MARLIN'));
    expect(find.textContaining('Check your connection'), findsOneWidget);
    // Nothing changed, so the request is still there.
    expect(find.text('MARLIN'), findsOneWidget);
  });

  testWidgets('An answer does not wait for the lists after it', (tester) async {
    db.home = _Database.page(asking: ['MARLIN', 'KELP']);
    await openFriends(tester);
    await tap(tester, find.textContaining('Requests'));
    db
      ..held = []
      ..answer = 'friends';
    await tester.tap(labelled('Accept MARLIN'));
    await tester.pump();
    // The tap shows at once, and only for this pilot.
    expect(find.text('One moment…'), findsOneWidget);
    expect(find.text('Asks to be friends'), findsOneWidget);
    await tester.tap(labelled('Accept MARLIN'), warnIfMissed: false);
    await settle(tester);
    expect(find.text('You and MARLIN are friends.'), findsOneWidget);
    expect(find.text('One moment…'), findsOneWidget);
    expect(db.acts, hasLength(1));
    db.held!.single.complete(
      _Database.page(friends: [friend('MARLIN')], asking: ['KELP']),
    );
    await settle(tester);
    expect(find.text('One moment…'), findsNothing);
    expect(find.text('MARLIN'), findsNothing);

    // Without a connection the pilot can try again.
    db
      ..held = null
      ..offline = true;
    await tap(tester, labelled('Accept KELP'));
    expect(find.text('One moment…'), findsNothing);
    expect(find.text('Asks to be friends'), findsOneWidget);
  });

  testWidgets('A wrong name is corrected where it was typed', (tester) async {
    db.trip = const Duration(seconds: 3);
    await openFriends(tester);
    await tap(tester, find.text('ADD FRIEND'));
    await tester.enterText(find.byType(TextField), 'MARLLIN');
    db.answer = 'unknown';
    await tap(tester, find.text('ASK'));
    expect(find.text('SENDING…'), findsOneWidget);
    await tap(tester, find.text('SENDING…'));
    expect(db.acts, hasLength(1));
    await tester.pump(db.trip);
    await settle(tester);
    expect(find.text('There is no pilot called MARLLIN.'), findsOneWidget);
    expect(find.text('ASK'), findsOneWidget);

    // Closed before the answer came.
    db.answer = 'sent';
    await tester.enterText(find.byType(TextField), 'MARLIN');
    await tap(tester, find.text('ASK'));
    await tap(tester, find.text('CANCEL'));
    expect(find.byType(TextField), findsNothing);
    await tester.pump(db.trip);
    await settle(tester);
    expect(find.text('Request sent to MARLIN.'), findsOneWidget);
  });

  test('every answer has its own words', () {
    final asked = {
      for (final a in [
        'sent',
        'friends',
        'unknown',
        'self',
        'blocked',
        'slow',
        'full',
        'gone',
        'unnamed',
      ])
        askedText('KELP', a),
    };
    expect(asked, hasLength(9));
    expect({
      for (final a in ['sent', 'slow', 'gone']) invitedText('KELP', a),
    }, hasLength(3));
  });

  testWidgets('Requests are accepted, declined and blocked', (tester) async {
    db.home = _Database.page(asking: ['MARLIN', 'KELP']);
    await openFriends(tester);
    await tap(tester, find.textContaining('Requests'));
    db.answer = 'friends';
    await tap(tester, labelled('Accept MARLIN'));
    expect(find.text('You and MARLIN are friends.'), findsOneWidget);
    db.answer = 'declined';
    await tap(tester, labelled('Decline KELP'));
    db.answer = null;
    await tap(tester, labelled('More about KELP'));
    expect(find.text('REMOVE FRIEND'), findsNothing);
    await tap(tester, find.text('BLOCK'));
    expect(db.acts.map((a) => a.$1), [
      'answer_friend',
      'answer_friend',
      'block_pilot',
    ]);
    expect(db.acts.map((a) => a.$2), [
      {'p_name': 'MARLIN', 'p_yes': true},
      {'p_name': 'KELP', 'p_yes': false},
      {'p_name': 'KELP', 'p_block': true},
    ]);
    db.home = _Database.page(blocked: ['KELP']);
    await tester.pump(FriendsWatch.every);
    // The last message has to leave.
    await settle(tester);
    await settle(tester);
    await tap(tester, find.text('Blocked'));
    await tap(tester, labelled('Unblock KELP'));
    expect(db.acts.last.$2, {'p_name': 'KELP', 'p_block': false});
  });

  testWidgets('A friend is invited, compared and removed', (tester) async {
    db.home = _Database.page(friends: [friend('MARLIN')]);
    await openFriends(tester);
    await tap(tester, labelled('Invite MARLIN'));
    expect(invited, ['MARLIN']);
    await tap(tester, labelled('More about MARLIN'));
    await tap(tester, find.text('SIDE BY SIDE'));
    expect(compared, ['MARLIN']);
    db.answer = null;
    await tap(tester, labelled('More about MARLIN'));
    await tap(tester, find.text('REMOVE FRIEND'));
    expect(db.acts.single.$1, 'drop_friend');
  });

  testWidgets('Without a connection, then with one', (tester) async {
    db.offline = true;
    await openFriends(tester);
    expect(find.textContaining('could not be loaded'), findsOneWidget);
    db
      ..offline = false
      ..home = _Database.page(friends: [friend('MARLIN')]);
    await tap(tester, find.text('TRY AGAIN'));
    expect(find.text('MARLIN'), findsOneWidget);
    // Lost again: the friends stay.
    db.offline = true;
    await tester.pump(FriendsWatch.every);
    await tester.pump();
    expect(find.text('MARLIN'), findsOneWidget);
  });

  testWidgets('A pilot without an online name learns what to do', (
    tester,
  ) async {
    db.home = _Database.page(named: false);
    await openFriends(tester);
    expect(find.textContaining('Quick Battle first'), findsOneWidget);
    expect(find.text('ADD FRIEND'), findsNothing);
    // Not even signed in.
    db.home = null;
    await openFriends(tester);
    expect(find.textContaining('Quick Battle first'), findsOneWidget);
  });

  testWidgets('A slow answer does not undo a newer one', (tester) async {
    db.held = [];
    await openFriends(tester);
    await tester.pump(FriendsWatch.every);
    expect(db.held, hasLength(2));
    db.held![1].complete(_Database.page(friends: [friend('NEW')]));
    await tester.pump();
    await tester.pump();
    expect(find.text('NEW'), findsOneWidget);
    db.held![0].complete(_Database.page(friends: [friend('OLD')]));
    await tester.pump();
    await tester.pump();
    expect(find.text('NEW'), findsOneWidget);
    expect(find.text('OLD'), findsNothing);
  });

  testWidgets('Late answers in the wrong order leave the newest', (
    tester,
  ) async {
    await openFriends(tester);
    db.held = [];
    await tester.pump(FriendsWatch.every);
    await tester.pump(FriendsWatch.every);
    db.held![1].complete(_Database.page(friends: [friend('NEW')]));
    await tester.pump();
    db.held![0].complete(_Database.page(friends: [friend('OLD')]));
    await tester.pump();
    await tester.pump();
    expect(find.text('NEW'), findsOneWidget);
    expect(find.text('OLD'), findsNothing);
  });

  testWidgets('Nothing asks while covered, hidden or closed', (tester) async {
    await openLobby(tester);
    expect(db.looks, 1);
    await tester.pump(FriendsWatch.every);
    expect(db.looks, 2);

    // As a race covers the lobby.
    final nav = tester.state<NavigatorState>(find.byType(Navigator));
    unawaited(
      nav.push(MaterialPageRoute<void>(builder: (_) => const Scaffold())),
    );
    await settle(tester);
    var before = db.looks;
    await tester.pump(FriendsWatch.every * 3);
    expect(db.looks, before);
    nav.pop();
    await settle(tester);
    expect(db.looks, before + 1);

    for (final s in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(s);
    }
    before = db.looks;
    await tester.pump(FriendsWatch.every * 3);
    expect(db.looks, before);
    for (final s in [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(s);
    }
    await tester.pump();
    expect(db.looks, before + 1);
    await tester.pump(FriendsWatch.every);
    expect(db.looks, before + 2);
  });

  testWidgets('An invite takes the place of the room buttons', (tester) async {
    for (final size in sizes) {
      db.home = _Database.page(
        asking: ['KELP'],
        invites: [
          {'name': 'WWWWWWWWWWWW', 'code': 'W8M2X7'},
        ],
      );
      await openLobby(tester, size: size);
      expect(find.textContaining('WWWWWWWWWWWW INVITES YOU'), findsOneWidget);
      expect(find.text('CREATE ROOM'), findsNothing);
      await shot(tester, 'invited-${size.width.round()}');
      expect(tester.takeException(), isNull);
    }
    db.answer = null;
    db.home = _Database.page();
    db.trip = const Duration(seconds: 3);
    await tester.tap(find.text('NOT NOW'));
    await tester.pump();
    // Gone at once, whatever the connection does.
    expect(find.text('CREATE ROOM'), findsOneWidget);
    await tester.pump(db.trip);
    await settle(tester);
    expect(db.acts.single.$1, 'dismiss_invite');
    expect(find.text('CREATE ROOM'), findsOneWidget);
  });

  testWidgets('Joining an invite enters that room, even if the note about it '
      'gets lost', (tester) async {
    db.home = _Database.page(
      invites: [
        {'name': 'MARLIN', 'code': 'W8M2X7'},
      ],
    );
    final state = await openLobby(tester);
    db.offline = true;
    await tap(tester, find.text('JOIN'));
    expect(state.session.invite, 'W8M2X7');
    expect(db.acts.single.$2, {'p_name': 'MARLIN'});
    expect(tester.takeException(), isNull);
  });

  testWidgets('A friend gets the code once there is a room', (tester) async {
    db.home = _Database.page(friends: [friend('MARLIN')]);
    final state = await openLobby(tester);
    await tap(tester, labelled('Friends'));
    await tap(tester, labelled('Invite MARLIN'));
    expect(find.byType(FriendsScreen), findsNothing);
    expect(state.session.invite, 'create');
    expect(db.acts, isEmpty);
    room(state);
    await tester.pump();
    await settle(tester);
    expect(db.acts.single.$1, 'invite_friend');
    expect(db.acts.single.$2, {'p_name': 'MARLIN', 'p_code': 'W8M2X7'});
    expect(find.text('Invite sent to MARLIN.'), findsOneWidget);
    // Said once, however often the room changes.
    room(state, count: 2);
    await settle(tester);
    expect(db.acts, hasLength(1));

    // Another one into the same room.
    db.home = _Database.page(friends: [friend('KELP')]);
    await tester.pump(FriendsWatch.every);
    await tap(tester, labelled('Invite friends'));
    await tap(tester, labelled('Invite KELP'));
    expect(db.acts.last.$2, {'p_name': 'KELP', 'p_code': 'W8M2X7'});
  });

  testWidgets('Nobody is invited into a later room by surprise', (
    tester,
  ) async {
    db.home = _Database.page(friends: [friend('MARLIN')]);
    var state = await openLobby(tester);
    await tap(tester, labelled('Friends'));
    await tap(tester, labelled('Invite MARLIN'));
    state.session.fail('The connection is gone.');
    await tester.pump();
    await tap(tester, labelled('Back'));
    expect(state.session, isNull);
    await tap(tester, find.text('CREATE ROOM'));
    room(state);
    await tester.pump();
    await settle(tester);
    expect(db.acts, isEmpty);

    // No pilot name, no room.
    state = await openLobby(tester, name: '');
    await tap(tester, labelled('Friends'));
    await tap(tester, labelled('Invite MARLIN'));
    await tap(tester, find.text('CANCEL'));
    expect(state.session, isNull);
    state.pilot = 'Diver';
    await tap(tester, find.text('CREATE ROOM'));
    room(state);
    await tester.pump();
    await settle(tester);
    expect(db.acts, isEmpty);
  });

  testWidgets('The pair page has room for what comes next', (tester) async {
    for (final size in sizes) {
      for (final (name, home) in [
        ('friend', _Database.page(friends: [friend('WWWWWWWWWWWW')])),
        ('stranger', _Database.page()),
        ('waiting', _Database.page(waiting: ['WWWWWWWWWWWW'])),
      ]) {
        db.home = home;
        await open(
          tester,
          Scaffold(
            backgroundColor: const Color(0xff062538),
            body: ComparePilotsScreen(name: 'WWWWWWWWWWWW', onChallenge: () {}),
          ),
          size: size,
        );
        expect(tester.takeException(), isNull);
        await shot(tester, 'pair-$name-${size.width.round()}');
      }
    }
  });

  testWidgets('The pair page asks, accepts, waits and challenges', (
    tester,
  ) async {
    Future<dynamic> pairWith(Map<String, dynamic> home) async {
      db.home = home;
      final state = await openLobby(tester);
      await tap(tester, labelled('Leaderboards'));
      await tap(tester, find.text('KELP'));
      return state;
    }

    await pairWith(_Database.page());
    db.home = _Database.page(waiting: ['KELP']);
    await tap(tester, find.text('ADD FRIEND'));
    expect(db.acts.single.$1, 'ask_friend');
    expect(find.text('Friend request sent'), findsOneWidget);
    expect(find.text('ADD FRIEND'), findsNothing);

    await pairWith(_Database.page(asking: ['KELP']));
    expect(find.text('ACCEPT'), findsOneWidget);
    await pairWith(_Database.page(blocked: ['KELP']));
    expect(find.text('ADD FRIEND'), findsNothing);
    await pairWith(_Database.page(named: false));
    expect(find.text('ADD FRIEND'), findsNothing);

    db.calls.clear();
    final state = await pairWith(_Database.page(friends: [friend('KELP')]));
    await tap(tester, find.text('CHALLENGE'));
    expect(find.text('SIDE BY SIDE'), findsNothing);
    expect(state.session.invite, 'create');
    room(state);
    await tester.pump();
    await settle(tester);
    expect(db.acts.single.$2, {'p_name': 'KELP', 'p_code': 'W8M2X7'});
  });

  testWidgets('No message over a race that started meanwhile', (tester) async {
    db.home = _Database.page(friends: [friend('KELP')]);
    final state = await openLobby(tester);
    await tap(tester, find.text('CREATE ROOM'));
    room(state, count: 2);
    await tester.pump();
    await tap(tester, labelled('Invite friends'));
    await tester.tap(labelled('Invite KELP'));
    await tester.pump(const Duration(milliseconds: 20));
    expect(db.acts, hasLength(1));
    race(state);
    await settle(tester);
    expect(find.textContaining('Invite sent'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Friends see a race, told once', (tester) async {
    RunningRace.over();
    final state = await openLobby(tester);
    await tap(tester, find.text('CREATE ROOM'));
    room(state, count: 2);
    await settle(tester);
    db.calls.clear();
    db.offline = true;
    race(state);
    state.session.changed?.call();
    await tester.pump();
    expect(
      [
        for (final c in db.calls)
          if (c.$2.isNotEmpty) c.$2,
      ],
      [
        {'p_racing': true},
      ],
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('The home screen tells of requests and invites', (tester) async {
    // Nothing else opens by itself.
    final pilot = ProviderContainer();
    pilot.read(descentProgressProvider.notifier)
      ..markIntroSeen()
      ..claimGift();
    pilot.dispose();
    for (final size in sizes) {
      db.home = _Database.page(asking: ['KELP', 'RAY']);
      await open(tester, const DescentHomeScreen(), size: size);
      expect(find.text('FRIEND REQUEST'), findsOneWidget);
      await shot(tester, 'home-${size.width.round()}');
      expect(tester.takeException(), isNull);
    }
    Future<void> later(Map<String, dynamic> home) async {
      db.home = home;
      await tester.pump(FriendsWatch.every);
      await tester.pump();
    }

    await later(
      _Database.page(
        asking: ['KELP'],
        invites: [
          {'name': 'MARLIN', 'code': 'W8M2X7'},
        ],
      ),
    );
    expect(find.text('RACE INVITE'), findsOneWidget);
    db.rivals = [rival('KELP', beaten: 48.5)];
    await later(_Database.page(asking: ['RAY'], rivals: ['KELP']));
    expect(find.text('FRIEND REQUEST'), findsOneWidget);
    await later(_Database.page(rivals: ['KELP']));
    expect(find.text('RECORD BEATEN'), findsOneWidget);
    await shot(tester, 'home-record');
    await later(_Database.page());
    expect(find.text('2–6 PILOTS'), findsOneWidget);
  });
}
