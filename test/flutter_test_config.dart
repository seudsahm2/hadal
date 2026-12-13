import 'dart:async';

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  TestWidgetsFlutterBinding.ensureInitialized();
  GoogleFonts.config.allowRuntimeFetching = false;
  // Fonts are bundled in assets/google_fonts. Load them once up front so no
  // test sees an async "system fonts changed" relayout after it finishes.
  // Exactly the bundled set: Exo 2 (display), JetBrains Mono (live numbers),
  // Inter (body).
  for (final w in const [FontWeight.w400, FontWeight.w500, FontWeight.w600, FontWeight.w700, FontWeight.w800]) {
    GoogleFonts.jetBrainsMono(fontWeight: w);
    if (w != FontWeight.w800) GoogleFonts.inter(fontWeight: w);
  }
  GoogleFonts.exo2(fontWeight: FontWeight.w600);
  GoogleFonts.exo2(fontWeight: FontWeight.w700);
  GoogleFonts.exo2(fontWeight: FontWeight.w800, fontStyle: FontStyle.italic);
  GoogleFonts.exo2(fontWeight: FontWeight.w900, fontStyle: FontStyle.italic);
  await GoogleFonts.pendingFonts();
  await testMain();
}
