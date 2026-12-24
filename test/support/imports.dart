import 'dart:io';

/// Every project file that [entry] pulls in, itself included.
Set<String> projectImports(String entry) {
  final found = <String>{};
  final import = RegExp('^(?:import|export|part) [\'"]([^\'"]+)[\'"]');
  void visit(String file) {
    if (!found.add(file)) return;
    for (final line in File(file).readAsLinesSync()) {
      final target = import.firstMatch(line.trim())?.group(1);
      if (target == null) continue;
      if (target.startsWith('package:hadal/')) {
        visit(target.replaceFirst('package:hadal/', 'lib/'));
      } else if (!target.contains(':')) {
        visit(Uri.parse(file).resolve(target).path);
      }
    }
  }

  visit(entry);
  return found;
}
