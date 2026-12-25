import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:hadal/core/audio/audio_backend.dart';
import 'package:hadal/core/audio/hadal_audio_engine.dart';
import 'package:hadal/features/multiplayer/data/battle_session.dart';
import 'package:hadal/features/multiplayer/data/battle_transport.dart';

import 'rematch_test.dart' show Wire;

/// Connections in memory. The other end of each is a host the test plays.
class _Memory extends BattleTransport {
  _Memory() : super(0);
  final hosts = <Wire>[];
  final keys = <String>[];
  WebSocket _connect() {
    final (near, far) = Wire.pair();
    hosts.add(far..listen(null));
    return near;
  }

  @override
  Future<void> wake() async {}
  @override
  Future<String> ticket(
    String session, {
    String version = BattleTransport.build,
    String pilotName = '',
  }) async => 'local';
  @override
  Future<WebSocket> open(String ticket) async => _connect();
  @override
  Future<WebSocket> resume(String key) async {
    keys.add(key);
    return _connect();
  }
}

class SlowAudio extends FakeAudioBackend {
  final started = Completer<void>();
  final release = Completer<void>();
  @override
  Future<AudioClip> load(String path, {required bool stream}) async {
    if (stream && !started.isCompleted) {
      started.complete();
      await release.future;
    }
    return super.load(path, stream: stream);
  }
}

void main() {
  test(
    'Home during loading and crossfade leaves one resumable voice',
    () async {
      final mixer = SlowAudio();
      final audio = HadalAudioEngine(
        backend: SoLoudHadalAudioBackend(mixer),
        enableHaptics: false,
      );
      final menu = audio.playMusic(HadalMusic.menu);
      await mixer.started.future;
      await audio.handleLifecycleState(AppLifecycleState.inactive);
      mixer.release.complete();
      await menu;
      expect(mixer.voices, isEmpty);
      await audio.playMusic(HadalMusic.raceA);
      await audio.handleLifecycleState(AppLifecycleState.resumed);
      expect(mixer.voices.values.single.path, HadalMusic.raceA.assetPath);
      await audio.preloadAll();
      audio.playSfx(HadalSfx.sonarPing);
      await audio.playMusic(HadalMusic.raceB);
      await audio.handleLifecycleState(AppLifecycleState.hidden);
      await audio.handleLifecycleState(AppLifecycleState.paused);
      audio.playSfx(HadalSfx.sonarPing);
      expect(mixer.voices.values.single.paused, isTrue);
      await audio.handleLifecycleState(AppLifecycleState.resumed);
      await audio.handleLifecycleState(AppLifecycleState.resumed);
      expect(mixer.voices.values.single.paused, isFalse);
      await audio.toggleMute();
      await audio.handleLifecycleState(AppLifecycleState.paused);
      await audio.handleLifecycleState(AppLifecycleState.resumed);
      expect(mixer.voices.values.single.paused, isTrue);
    },
  );

  testWidgets('Sharing a code keeps the room, then the place in it', (
    tester,
  ) async {
    final line = _Memory();
    final s = BattleSession(transport: line);
    addTearDown(s.dispose);
    await s.join('');
    void room(Wire host) => host.add(
      jsonEncode({
        'type': 'queued',
        'count': 1,
        'names': ['MAKO'],
        'room': 'M8K2X7',
        'you': 0,
        'host': 0,
        'resume': 'key',
        'hold': 300,
      }),
    );
    room(line.hosts.single);
    await tester.pump();
    expect(s.roomCode, 'M8K2X7');
    Future<void> away(int seconds) async {
      s.setActivity(focused: false, hidden: true);
      await tester.pump(Duration(seconds: seconds));
    }

    await away(40);
    s.setActivity(focused: true, hidden: false);
    await tester.pump(const Duration(seconds: 60));
    expect(line.hosts.single.readyState, WebSocket.open);

    await away(91);
    expect(s.stage, BattleStage.queued);
    expect(s.reconnecting, isTrue);
    // The codes for leaving would make the host give the place away.
    expect(line.hosts.single.closeCode, isNull);
    expect(line.hosts, hasLength(1), reason: 'no attempts while hidden');
    s.setActivity(focused: true, hidden: false);
    await tester.pump();
    room(line.hosts.last);
    await tester.pump();
    expect(line.keys, ['key']);
    expect(s.reconnecting, isFalse);
    expect(s.stage, BattleStage.queued);

    await away(91 + 301);
    expect(s.stage, BattleStage.failed);
    expect(s.error, contains('Your place in the room is gone'));
  });

  testWidgets('A hidden app leaves the public search and returns to it', (
    tester,
  ) async {
    final line = _Memory();
    final s = BattleSession(transport: line);
    addTearDown(s.dispose);
    await s.join('');
    void search(Wire host) => host.add(
      jsonEncode({
        'type': 'queued',
        'count': 1,
        'names': ['MAKO'],
        'resume': 'key',
        'hold': 60,
      }),
    );
    search(line.hosts.single);
    await tester.pump();
    s.setActivity(focused: false, hidden: true);
    await tester.pump(const Duration(seconds: 4));
    expect(s.reconnecting, isFalse, reason: 'a glance at a message');
    await tester.pump(const Duration(seconds: 2));
    expect(s.reconnecting, isTrue, reason: 'nobody races against a pocket');
    s.setActivity(focused: true, hidden: false);
    await tester.pump();
    search(line.hosts.last);
    await tester.pump();
    expect(line.keys, ['key']);
    expect(s.stage, BattleStage.queued);
    expect(s.reconnecting, isFalse);

    s.setActivity(focused: false, hidden: true);
    await tester.pump(const Duration(seconds: 6));
    await tester.pump(const Duration(seconds: 61));
    expect(s.stage, BattleStage.failed);
    expect(s.error, contains('Search again'));
  });

  // Without a seat key there is nothing to come back to. The other case is in
  // reconnect_test.dart.
  testWidgets('Held input clears and short background transitions recover', (
    tester,
  ) async {
    final s = BattleSession()
      ..stage = BattleStage.racing
      ..steer = 1
      ..knife = true
      ..taps = 4;
    s.setActivity(focused: true, hidden: false);
    s.setActivity(focused: false, hidden: true);
    expect(s.steer, 0);
    expect(s.knife, isFalse);
    expect(s.taps, 0);
    await tester.pump(const Duration(seconds: 2));
    s.setActivity(focused: true, hidden: false);
    await tester.pump(const Duration(seconds: 6));
    expect(s.stage, BattleStage.racing);
    s.setActivity(focused: false, hidden: true);
    await tester.pump(const Duration(seconds: 5));
    expect(s.stage, BattleStage.failed);
    s.dispose();
  });
}
