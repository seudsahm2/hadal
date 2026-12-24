import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'support/imports.dart';

/// The cloud builds the race host from the files in the Dockerfile, minus what
/// .dockerignore hides. A file missing from either only fails over there.
void main() {
  List<String> lines(String file) =>
      File(file).readAsLinesSync().map((l) => l.trim()).toList();
  bool covers(Iterable<String> paths, String file) =>
      paths.any((p) => file == p || file.startsWith('$p/'));

  test('the host image contains every file the host needs', () {
    final needed = projectImports('server/cloud/main.dart');
    expect(needed.length, greaterThan(10));

    final copied = [
      for (final l in lines('Dockerfile'))
        if (l.startsWith('COPY ') && !l.contains('--from'))
          ...l.split(RegExp(' +')).skip(1).toList()..removeLast(),
    ];
    final sent = [
      for (final l in lines('.dockerignore'))
        if (l.startsWith('!')) l.substring(1),
    ];
    for (final file in needed) {
      expect(covers(copied, file), isTrue, reason: 'Dockerfile misses $file');
    }
    for (final path in copied) {
      expect(covers(sent, path), isTrue, reason: '.dockerignore hides $path');
    }
  });
}
