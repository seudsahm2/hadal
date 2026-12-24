import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:pointycastle/export.dart';
import 'package:hadal/features/multiplayer/data/preview_auth.dart';
import 'local_battle.dart';
import 'seat_tickets.dart';

Future<void> main() async {
  final dir = Platform.environment['LOCALAPPDATA']!;
  final config = jsonDecode(
    File('$dir/HadalPreview/internet.json').readAsStringSync(),
  );
  final access = config['access'] as String;
  if (access.length != 64) throw StateError('Missing preview configuration');
  BigInt number(String name) => previewNumber(config[name] as String);
  final key = RSAPrivateKey(number('n'), number('d'), number('p'), number('q'));
  final project = ProjectAuth.local();
  final used = <String, int>{};
  final attempts = <int>[];
  Future<String?> verify(String value, [String name = '']) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    attempts.removeWhere((t) => now - t > 60000);
    used.removeWhere((_, expires) => now > expires);
    if (attempts.length >= 40) return null;
    attempts.add(now);
    try {
      final data = base64Url.decode(value);
      if (data.length < 285) return null;
      final id = base64UrlEncode(data.sublist(0, 256));
      if (used.containsKey(id)) return null;
      final rsa = OAEPEncoding.withSHA256(RSAEngine())
        ..init(false, PrivateKeyParameter<RSAPrivateKey>(key));
      final sessionKey = rsa.process(data.sublist(0, 256));
      final cipher = GCMBlockCipher(AESEngine())
        ..init(
          false,
          AEADParameters(
            KeyParameter(sessionKey),
            128,
            data.sublist(256, 268),
            Uint8List(0),
          ),
        );
      final decoded = jsonDecode(
        utf8.decode(cipher.process(data.sublist(268))),
      );
      final time = decoded[0] as int;
      if ((time - now).abs() > 120000) return null;
      used[id] = time + 120000;
      return await project.reserve(decoded[1] as String, name);
    } on NameTaken {
      rethrow;
    } catch (_) {
      return null;
    }
  }

  final host = LocalRaceHost.authenticated(
    SeatTickets(verify, reserve: verify),
    access: access,
  );
  if (Platform.environment['HADAL_RECOVERY_TRACE'] == '1') {
    host.recoveryTrace = stdout.writeln;
  }
  if (Platform.environment['HADAL_RACE_TIMING'] != '0') {
    // Appended beside the ignored build output. Seats and numbers only.
    final log = File('build/race-timing.log');
    host.timingTrace = (line) {
      stdout.writeln(line);
      try {
        log.writeAsStringSync(
          '${DateTime.now().toIso8601String()} $line\n',
          mode: FileMode.append,
        );
      } on FileSystemException {
        // Diagnostics must never interrupt a race.
      }
    };
  }
  await host.start(port: 18789);
  host.stopOnSignal();
  stdout.writeln('Internet preview ready on loopback port 18789');
}
