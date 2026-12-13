import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hadal/features/descent/render/descent_game.dart';
import 'package:hadal/features/descent/sim/pilot_spec.dart';
import 'package:hadal/features/descent/sim/race_sim.dart';
import 'package:hadal/features/descent/ui/descent_race_screen.dart';
import 'package:hadal/features/descent/ui/underwater_lens.dart';
import 'package:integration_test/integration_test.dart';

/// On-device: a real race screen runs (countdown → racing) and the
/// underwater lens either works or reports why it can't.
/// Run: flutter test integration_test/race_lens_test.dart -d DEVICE
/// WARNING: installs a debug build - Flutter uninstalls a differently-signed
/// release app first, wiping its saved progress. Never run on a phone whose
/// save data matters.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  for (final lens in [false, true]) {
    testWidgets('race screen runs (lens $lens)', (tester) async {
      UnderwaterLens.enabled = lens;
      final errors = <String>[];
      final old = FlutterError.onError;
      FlutterError.onError = (d) => errors.add(d.exceptionAsString());
      await tester.pumpWidget(ProviderScope(
        child: MaterialApp(
          home: DescentRaceScreen(
            config: const RaceConfig(seed: 99, setups: [
              RacerSetup(pilot: PilotSpec.nami, callsign: 'YOU', isHuman: true),
              RacerSetup(pilot: PilotSpec.ozias, callsign: 'A', botTier: 1),
            ]),
          ),
        ),
      ));
      for (var i = 0; i < 360; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      FlutterError.onError = old;
      // ignore: avoid_print
      print('LENS=$lens errors=${errors.length} ${errors.toSet().take(3).join(' || ')}');
      expect(errors, isEmpty);
    });
  }
}
