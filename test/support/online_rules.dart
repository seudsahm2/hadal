import 'package:flutter_test/flutter_test.dart';
import 'package:hadal/core/ui/tap_gate.dart';

/// Answers the question that comes before the first online race.
Future<void> agreeOnline(WidgetTester tester) async {
  await tester.pumpAndSettle();
  TapGate.reset();
  await tester.tap(find.text('I AGREE'));
  await tester.pumpAndSettle();
  TapGate.reset();
}
