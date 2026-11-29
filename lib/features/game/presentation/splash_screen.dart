import 'package:material_ui/material_ui.dart';
import 'package:hadal/app/router.dart';
import 'package:hadal/app/theme/cockpit_glass_panel.dart';
import 'package:hadal/app/theme/hadal_colors.dart';
import 'package:hadal/app/theme/hadal_typography.dart';

/// Cinematic boot splash displaying the HADAL key art & emblem logo while
/// calibrating cockpit telemetry before entering The Bathysphere Hangar.
class SplashScreen extends StatefulWidget {
  const SplashScreen({
    super.key,
    this.autoAdvanceDuration = const Duration(milliseconds: 2200),
  });

  final Duration autoAdvanceDuration;

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  bool _navigated = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: widget.autoAdvanceDuration,
    )..addStatusListener((status) {
        if (status == AnimationStatus.completed) {
          _enterHangar();
        }
      });
    _controller.forward();
  }

  void _enterHangar() {
    if (_navigated || !mounted) return;
    _navigated = true;
    Navigator.of(context).pushReplacementNamed(AppRoutes.hangarDeck);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: _enterHangar,
      child: Scaffold(
        backgroundColor: HadalColors.abyssalVoidBottom,
        body: Stack(
          fit: StackFit.expand,
          children: [
            // Key-art split-screen trench backdrop
            Opacity(
              opacity: 0.34,
              child: Image.asset(
                'assets/images/photo_2_2026-11-28_23-22-05.jpg',
                fit: BoxFit.cover,
              ),
            ),
            // Abyssal Void vignette
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color(0xCC04070B),
                    Color(0x6604070B),
                    Color(0xEE010204),
                  ],
                ),
              ),
            ),
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 28),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Spacer(flex: 2),
                    Container(
                      width: 156,
                      height: 156,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(28),
                        border: Border.all(
                          color: HadalColors.sonarGold.withValues(alpha: 0.65),
                          width: 1.5,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: HadalColors.sonarGold.withValues(alpha: 0.22),
                            blurRadius: 32,
                            spreadRadius: 2,
                          ),
                        ],
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: Image.asset(
                        'assets/images/photo_1_2026-11-28_23-22-05.jpg',
                        fit: BoxFit.cover,
                      ),
                    ),
                    const SizedBox(height: 28),
                    const Text(
                      'HADAL',
                      style: TextStyle(
                        fontSize: 34,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 6.0,
                        color: HadalColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'THE TRENCH PROTOCOL',
                      style: HadalTypography.subtitleProtocol,
                    ),
                    const Spacer(flex: 2),
                    CockpitGlassPanel(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 12,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                'CALIBRATING SONAR ARRAY...',
                                style: HadalTypography.telemetryLabel,
                              ),
                              AnimatedBuilder(
                                animation: _controller,
                                builder: (_, _) => Text(
                                  '${(_controller.value * 100).round()}%',
                                  style: HadalTypography.telemetryValue
                                      .copyWith(fontSize: 12),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          AnimatedBuilder(
                            animation: _controller,
                            builder: (_, _) => LinearProgressIndicator(
                              value: _controller.value,
                              minHeight: 3,
                              backgroundColor: HadalColors.foregroundBasalt,
                              valueColor: const AlwaysStoppedAnimation<Color>(
                                HadalColors.sonarGold,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 28),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
