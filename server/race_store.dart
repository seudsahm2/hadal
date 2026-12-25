import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:hadal/features/multiplayer/domain/ranked_rules.dart';

import 'race_record.dart';

/// The database refused this race for good. Sending it again cannot help.
class RaceRejected implements Exception {
  RaceRejected(this.code);
  final String code;
}

abstract interface class RaceStore {
  /// Completes once the race is durable. Must be safe to repeat. Throws
  /// [RaceRejected] for a permanent refusal and anything else to be retried.
  Future<void> save(RaceRecord record);
}

/// What the saved races say about a pilot.
abstract interface class PilotRecords {
  /// Quick Battles this pilot finished. Counts to [rankedAfter] at most.
  Future<int> finishedRaces(String pilot);

  Future<double> rating(String pilot);
}

/// Calls `record_race`, the only way to write a result.
class SupabaseRaceStore implements RaceStore, PilotRecords {
  SupabaseRaceStore(this._project, this._key) {
    if (_project.scheme != 'https' || !_key.startsWith('sb_secret_')) {
      throw ArgumentError('Expected a project URL and a secret key');
    }
  }
  final Uri _project;
  final String _key;

  @override
  Future<void> save(RaceRecord record) => _call(
    'POST',
    _project.resolve('/rest/v1/rpc/record_race'),
    {'p_race_id': record.id, 'p_race': record.race, 'p_inputs': record.inputs},
  );

  @override
  Future<int> finishedRaces(String pilot) async {
    final rows = await _call(
      'GET',
      _project.replace(
        path: '/rest/v1/race_seats',
        queryParameters: {
          'select': 'race_id,races!inner(mode)',
          'pilot_id': 'eq.$pilot',
          'status': 'eq.finished',
          'races.mode': 'eq.quick',
          'limit': '$rankedAfter',
        },
      ),
    );
    return (jsonDecode(rows) as List).length;
  }

  @override
  Future<double> rating(String pilot) async {
    final rows = jsonDecode(
      await _call(
        'GET',
        _project.replace(
          path: '/rest/v1/pilot_ratings',
          queryParameters: {'select': 'rating', 'pilot_id': 'eq.$pilot'},
        ),
      ),
    );
    // Nobody has a row before the first ranked race.
    return (rows as List).isEmpty
        ? startRating
        : (rows.single['rating'] as num).toDouble();
  }

  Future<String> _call(String method, Uri url, [Object? body]) async {
    final http = HttpClient()..connectionTimeout = const Duration(seconds: 5);
    try {
      final req = await http.openUrl(method, url);
      req.followRedirects = false;
      req.headers.set('apikey', _key);
      if (body != null) {
        req.headers.contentType = ContentType.json;
        req.add(utf8.encode(jsonEncode(body)));
      }
      final res = await req.close().timeout(const Duration(seconds: 10));
      final answer = await utf8.decoder
          .bind(res)
          .join()
          .timeout(const Duration(seconds: 5));
      if (res.statusCode != 200) throw failure(res.statusCode, answer);
      return answer;
    } finally {
      // Also cancels a request that timed out.
      http.close(force: true);
    }
  }

  /// Bad data (class 22) and broken rules (class 23) are permanent. A foreign
  /// key error is not. It means an account was deleted during the save, and
  /// the next attempt stores that seat without an owner.
  static Exception failure(int status, String body) {
    var code = '';
    try {
      final parsed = jsonDecode(body);
      if (parsed is Map && parsed['code'] is String) code = parsed['code'];
    } on FormatException {
      // A gateway error page is temporary.
    }
    return RegExp(r'^2[23]\w{3}$').hasMatch(code) && code != '23503'
        ? RaceRejected(code)
        : HttpException('Race store unavailable ($status $code)');
  }
}

/// Holds finished races until the store confirms them, oldest first. Memory
/// only. A crash before confirmation loses the race, so clients must not
/// present a reward as saved until the database shows it.
class RaceOutbox {
  RaceOutbox(this._store, {this.trace, Future<void> Function(Duration)? pause})
    : _pause = pause;

  static const capacity = 500;
  final RaceStore _store;

  /// Race IDs and error codes only. Never pilots or keys.
  final void Function(String)? trace;
  final Future<void> Function(Duration)? _pause;
  final _waiting = Queue<RaceRecord>();
  final _random = Random();
  Completer<void>? _wake;
  Future<void>? _worker;
  bool _closing = false;
  int get length => _waiting.length;

  void add(RaceRecord record) {
    if (_waiting.length >= capacity) {
      trace?.call('race store full, dropped ${record.id}');
      return;
    }
    _waiting.add(record);
    _worker ??= _run().whenComplete(() => _worker = null);
  }

  /// Gives a stopping host one last chance to deliver without waiting out
  /// the current retry delay.
  Future<void> close(Duration limit) async {
    _closing = true;
    _wake?.complete();
    _wake = null;
    await _worker?.timeout(limit, onTimeout: () {});
    for (final record in _waiting) {
      trace?.call('race not saved before shutdown ${record.id}');
    }
  }

  Future<void> _run() async {
    var failures = 0;
    while (_waiting.isNotEmpty) {
      final record = _waiting.first;
      try {
        await _store.save(record);
        _waiting.removeFirst();
        failures = 0;
      } on RaceRejected catch (e) {
        trace?.call('race rejected ${record.id} ${e.code}');
        _waiting.removeFirst();
        failures = 0;
      } catch (e) {
        failures++;
        trace?.call('race save retry $failures ${record.id} ${e.runtimeType}');
        await _delay(failures);
      }
    }
  }

  /// 1, 2, 4 … 60 s, spread out so hosts do not return in step after an
  /// outage. A closing host retries every quarter second.
  Future<void> _delay(int failures) {
    final Duration wait;
    if (_closing) {
      wait = const Duration(milliseconds: 250);
    } else {
      final seconds = min(60, 1 << min(failures - 1, 6));
      wait = Duration(
        milliseconds: (seconds * 1000 * (.75 + _random.nextDouble() / 2))
            .round(),
      );
    }
    if (_pause != null) return _pause(wait);
    final wake = _wake = Completer<void>();
    final timer = Timer(wait, () {
      if (!wake.isCompleted) wake.complete();
    });
    return wake.future.whenComplete(() {
      timer.cancel();
      if (identical(_wake, wake)) _wake = null;
    });
  }
}
