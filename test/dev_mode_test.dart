import 'package:flutter_test/flutter_test.dart';
import 'package:hadal/core/dev/dev_mode.dart';
import 'package:hadal/features/descent/career/career_data.dart';
import 'package:hadal/features/descent/progress/descent_progress.dart';
import 'package:hadal/features/descent/sim/ocean_course.dart';
import 'package:hadal/features/descent/ui/race_factory.dart';

/// Developer tools: unlock-all opens every event and ocean for a brand-new
/// player without faking stars, and switching it off restores normal rules.
void main() {
  tearDown(() {
    DevMode.instance
      ..unlockAll = false
      ..ocean = -1
      ..enabled = false;
  });

  test('unlock-all opens every career event and ocean, stars stay real', () {
    const p = DescentProgress();
    final last = Career.series.last.events.last;
    expect(p.eventUnlocked(last), isFalse);
    expect(RaceFactory.oceansFor(0), [OceanId.sunlitShelf]);
    DevMode.instance
      ..enabled = true
      ..unlockAll = true;
    expect(p.eventUnlocked(last), isTrue);
    expect(Career.series.every(p.seriesUnlocked), isTrue);
    expect(RaceFactory.oceansFor(0), OceanId.values);
    expect(p.totalStars, 0, reason: 'no fake stars');
  });

  test('quick race honours the dev ocean pick', () {
    DevMode.instance
      ..enabled = true
      ..ocean = OceanId.midnightVoid.index;
    expect(RaceFactory.descent(const DescentProgress(), seed: 5).ocean, OceanId.midnightVoid);
    DevMode.instance.enabled = false;
    expect(RaceFactory.descent(const DescentProgress(), seed: 5).ocean, OceanId.sunlitShelf);
  });
}
