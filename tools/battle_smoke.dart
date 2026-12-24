// Run directly with the Dart VM to use real loopback sockets.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import '../server/local_battle.dart';

Future<void> check(
  int count, {
  LocalRaceHost? authenticatedHost,
  Future<WebSocket> Function(int port, int index)? connect,
}) async {
  final host = authenticatedHost ?? LocalRaceHost.offlineTest();
  await host.start(manual: true);
  final peers = <WebSocket>[];
  final queued = <Future<void>>[], finished = <Future<String>>[];
  var acks = 0;
  final starts = <Map>[];
  final firstFrame = <String>[];
  try {
    for (var j = 0; j < count; j++) {
      final ws = connect == null
          ? await WebSocket.connect('ws://127.0.0.1:${host.port}/battle')
          : await connect(host.port, j);
      peers.add(ws);
      final wait = Completer<void>(), done = Completer<String>();
      queued.add(wait.future);
      finished.add(done.future);
      var first = true;
      ws.listen((raw) {
        final message = jsonDecode(raw as String) as Map;
        switch (message['type']) {
          case 'queued':
            if (!wait.isCompleted) wait.complete();
          case 'start':
            ws.add('{"type":"loaded"}');
            ws.add(
              jsonEncode({
                'type': 'input',
                'seq': 1,
                'steer': .3,
                'climb': 0,
                'buttons': 0,
              }),
            );
            starts.add(message);
          case 'frame':
            if (first) {
              firstFrame.add(raw);
              first = false;
            }
          case 'finish':
            if ((message['ack'] as List).every((n) => n == 1)) acks++;
            done.complete(raw);
          case 'void':
            done.completeError(StateError('Race voided'));
        }
      });
      ws.add('{"type":"ready","v":1}');
    }
    await Future.wait(queued).timeout(const Duration(seconds: 8));
    for (var i = 0; i < 12000; i++) {
      host.step();
      if (i % 30 == 0) {
        await Future<void>.delayed(const Duration(milliseconds: 2));
      }
    }
    final results = await Future.wait(
      finished,
    ).timeout(const Duration(seconds: 45));
    if (acks != count ||
        starts.length != count ||
        starts.map((m) => m['seat']).toSet().length != count ||
        starts.map((m) => m['seed']).toSet().length != 1 ||
        firstFrame.length != count ||
        firstFrame.toSet().length != 1 ||
        results.toSet().length != 1 ||
        (jsonDecode(results.first)['order'] as List).length != count) {
      throw StateError('Clients disagree');
    }
    stdout.writeln(
      '$count sockets agreed on countdown, seed, controls and final order.',
    );
  } finally {
    for (final p in peers) {
      await p.close();
    }
    await host.stop();
  }
}

Future<void> main() async {
  for (var n = 2; n <= 6; n++) {
    await check(n);
  }
}
