import 'dart:async';
import 'package:hadal/features/descent/render/descent_game.dart';
import 'package:material_ui/material_ui.dart';
import 'package:hadal/app/router.dart';
import 'package:hadal/core/ui/tap_gate.dart';
import 'package:hadal/app/theme/hadal_theme.dart';
import 'package:hadal/core/audio/hadal_audio_engine.dart';

/// Root application widget for HADAL: The Trench Protocol.
class HadalApp extends StatefulWidget {
  const HadalApp({super.key});

  @override
  State<HadalApp> createState() => _HadalAppState();
}

class _HadalAppState extends State<HadalApp> with WidgetsBindingObserver {
  Timer? _trim;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final state = WidgetsBinding.instance.lifecycleState;
    if (state != null) didChangeAppLifecycleState(state);
  }

  @override
  void didHaveMemoryPressure() {
    DescentGame.releaseCourseCache();
  }

  @override
  void dispose() {
    _trim?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    unawaited(HadalAudioEngine.instance.handleLifecycleState(state));
    if (state == AppLifecycleState.resumed) {
      _trim?.cancel();
      _trim = null;
    } else if (state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused) {
      _trim ??= Timer(const Duration(seconds: 30), () {
        DescentGame.releaseCourseCache();
        PaintingBinding.instance.imageCache.clear();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'HADAL',
      debugShowCheckedModeBanner: false,
      theme: HadalTheme.darkTheme,
      initialRoute: AppRoutes.splash,
      onGenerateRoute: AppRouter.onGenerateRoute,
      navigatorObservers: [TapGateObserver()],
    );
  }
}
