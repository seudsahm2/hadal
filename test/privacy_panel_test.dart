import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hadal/core/storage/hadal_storage_service.dart';
import 'package:hadal/core/ui/tap_gate.dart';
import 'package:hadal/features/descent/progress/descent_progress.dart';
import 'package:hadal/features/descent/ui/descent_race_screen.dart';
import 'package:hadal/features/descent/ui/meta_panels.dart';
import 'package:hadal/features/descent/ui/privacy_panel.dart';
import 'package:hadal/features/monetization/ads/ad_consent.dart';
import 'package:hadal/features/multiplayer/data/online_rules.dart';
import 'package:hadal/features/multiplayer/presentation/shelf_battle_screen.dart';
import 'package:material_ui/material_ui.dart';

import 'support/online_rules.dart';

/// Someone who has an answer to change.
class _Europe implements ConsentGateway {
  int changes = 0;
  @override
  Future<bool> update() async => true;
  @override
  Future<bool> questionNeeded() async => false;
  @override
  Future<ConsentQuestion?> loadQuestion() async => null;
  @override
  Future<bool> canRequestAds() async => true;
  @override
  Future<bool> choicesNeeded() async => true;
  @override
  Future<void> showChoices() async => changes++;
  @override
  Future<void> startAds() async {}
}

final _key = GlobalKey();

Future<void> _save(WidgetTester tester, String name) =>
    tester.runAsync(() async {
      final box =
          _key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final png = await (await box.toImage(
        pixelRatio: 1.5,
      )).toByteData(format: ui.ImageByteFormat.png);
      File('build/descent_snapshots/ui_privacy_$name.png')
        ..createSync(recursive: true)
        ..writeAsBytesSync(png!.buffer.asUint8List());
    });

void _phone(WidgetTester tester, Size size) {
  tester.view.physicalSize = size * 2;
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);
}

void main() {
  setUp(() {
    TapGate.reset();
    OnlineRules.restart();
  });

  for (final size in const [Size(640, 320), Size(851, 393)]) {
    testWidgets('Every page fits ${size.width} without scrolling', (
      tester,
    ) async {
      _phone(tester, size);
      final google = _Europe();
      final consent = AdConsent(gateway: google);
      await consent.ask(calm: () => true);
      var back = 0;
      await tester.pumpWidget(
        RepaintBoundary(
          key: _key,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            home: Scaffold(
              backgroundColor: const Color(0xFF041726),
              body: Center(
                child: FitPanel(
                  child: PrivacyPanel(consent: consent, onBack: () => back++),
                ),
              ),
            ),
          ),
        ),
      );
      expect(find.textContaining('Quick messages are not saved'), findsOne);
      expect(find.text('CHANGE MY AD CHOICE'), findsNothing);
      await _save(tester, 'data_${size.width.round()}');

      await tester.tap(find.text('Ads'));
      await tester.pump(const Duration(seconds: 1));
      TapGate.reset();
      await _save(tester, 'ads_${size.width.round()}');
      await tester.tap(find.text('CHANGE MY AD CHOICE'));
      await tester.pump(const Duration(seconds: 1));
      expect(google.changes, 1);
      TapGate.reset();

      await tester.tap(find.text('Online rules'));
      await tester.pump(const Duration(seconds: 1));
      TapGate.reset();
      for (final line in OnlineRules.lines) {
        expect(find.text(line), findsOne);
      }
      await _save(tester, 'rules_${size.width.round()}');
      expect(find.byType(Scrollable), findsNothing);
      await tester.tap(find.bySemanticsLabel('Back'));
      expect(back, 1);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Without the rules there is no name and no account', (
    tester,
  ) async {
    _phone(tester, const Size(640, 320));
    var signIns = 0;
    await tester.pumpWidget(
      ProviderScope(
        child: RepaintBoundary(
          key: _key,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            home: ShelfBattleScreen(
              connect: () async {
                signIns++;
                return null;
              },
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('QUICK BATTLE'));
    await tester.pumpAndSettle();
    expect(find.text('BEFORE YOU RACE ONLINE'), findsWidgets);
    expect(find.text('Choose your pilot name'), findsNothing);
    await _save(tester, 'before_640');
    expect(find.byType(Scrollable), findsNothing);
    TapGate.reset();
    await tester.tap(find.text('NOT NOW'));
    await tester.pumpAndSettle();
    expect(find.text('QUICK BATTLE'), findsOne);
    expect(find.text('Choose your pilot name'), findsNothing);
    expect(signIns, 0);

    TapGate.reset();
    await tester.tap(find.text('QUICK BATTLE'));
    await agreeOnline(tester);
    expect(find.text('Choose your pilot name'), findsOne);
    await tester.enterText(find.byType(TextFormField), 'Rook');
    await tester.tap(find.text('SAVE'));
    await tester.pumpAndSettle();
    expect(signIns, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('A reward says doubled only after it was', (tester) async {
    Future<void> show({required bool doubled, VoidCallback? onDouble}) =>
        tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: RewardStrip(
                reward: const RaceReward(
                  rankDelta: 0,
                  lumenGain: 40,
                  newRank: 0,
                ),
                doubled: doubled,
                onDouble: onDouble,
              ),
            ),
          ),
        );
    await show(doubled: false);
    expect(find.text('+40'), findsOne);
    expect(find.text('DOUBLED'), findsNothing);
    expect(find.text('WATCH AD  ×2'), findsNothing);
    var taps = 0;
    await show(doubled: false, onDouble: () => taps++);
    await tester.tap(find.text('WATCH AD  ×2'));
    expect(taps, 1);
    await show(doubled: true, onDouble: () => taps++);
    expect(find.text('+80'), findsOne);
    expect(find.text('DOUBLED'), findsOne);
    expect(find.text('WATCH AD  ×2'), findsNothing);
  });

  test('An agreement is remembered until the rules change', () async {
    final storage = HadalStorageService.instance;
    await storage.init();
    await storage.clearForTest();
    expect(OnlineRules.accepted, isFalse);
    await OnlineRules.accept();
    OnlineRules.restart();
    expect(OnlineRules.accepted, isTrue);
    await storage.writeMap('online_rules', {
      'version': OnlineRules.version - 1,
    });
    expect(OnlineRules.accepted, isFalse);
  });
}
