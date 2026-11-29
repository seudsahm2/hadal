import 'package:material_ui/material_ui.dart';
import 'package:hadal/app/router.dart';
import 'package:hadal/app/theme/hadal_theme.dart';
import 'package:hadal/core/audio/hadal_audio_engine.dart';

/// Root application widget for HADAL: The Trench Protocol.
class HadalApp extends StatefulWidget {
  const HadalApp({super.key});

  @override
  State<HadalApp> createState() => _HadalAppState();
}

class _HadalAppState extends State<HadalApp> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    HadalAudioEngine.instance.handleLifecycleState(state);
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'HADAL',
      debugShowCheckedModeBanner: false,
      theme: HadalTheme.darkTheme,
      initialRoute: AppRoutes.splash,
      onGenerateRoute: AppRouter.onGenerateRoute,
    );
  }
}
