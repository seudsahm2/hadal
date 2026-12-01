import 'package:material_ui/material_ui.dart';
import 'package:hadal/features/descent/ui/descent_home_screen.dart';
import 'package:hadal/features/descent/ui/descent_splash_screen.dart';
import 'package:hadal/features/game/presentation/game_screen.dart';
import 'package:hadal/features/game/presentation/hangar_deck_screen.dart';
import 'package:hadal/features/multiplayer/domain/matchmaking_state.dart';

/// Optional route arguments when deploying into a Campaign node or Ranked 1v1 match.
class TrenchDeploymentArgs {
  const TrenchDeploymentArgs({
    this.campaignLevel,
    this.rankedAssignment,
  });

  final int? campaignLevel;
  final RankedMatchAssignment? rankedAssignment;
}

/// Named routes for HADAL: The Trench Protocol.
abstract final class AppRoutes {
  static const String splash = '/';
  static const String hangarDeck = '/hangar';
  static const String trenchDeployment = '/trench';

  /// v2 home (HADAL v2 "The Lantern").
  static const String descentHome = '/descent';
}

/// Central route generator with deep-water fade transitions.
abstract final class AppRouter {
  static Route<dynamic> onGenerateRoute(RouteSettings settings) {
    switch (settings.name) {
      case AppRoutes.trenchDeployment:
        final args = settings.arguments as TrenchDeploymentArgs?;
        return PageRouteBuilder<void>(
          settings: settings,
          pageBuilder: (_, _, _) => GameScreen(deploymentArgs: args),
          transitionsBuilder: (_, animation, _, child) => FadeTransition(
            opacity: animation,
            child: child,
          ),
          transitionDuration: const Duration(milliseconds: 220),
        );
      case AppRoutes.descentHome:
        return PageRouteBuilder<void>(
          settings: settings,
          pageBuilder: (_, _, _) => const DescentHomeScreen(),
          transitionsBuilder: (_, animation, _, child) => FadeTransition(
            opacity: animation,
            child: child,
          ),
          transitionDuration: const Duration(milliseconds: 600),
        );
      case AppRoutes.hangarDeck:
        return PageRouteBuilder<void>(
          settings: settings,
          pageBuilder: (_, _, _) => const HangarDeckScreen(),
          transitionsBuilder: (_, animation, _, child) => FadeTransition(
            opacity: animation,
            child: child,
          ),
          transitionDuration: const Duration(milliseconds: 350),
        );
      case AppRoutes.splash:
      default:
        return MaterialPageRoute<void>(
          settings: settings,
          builder: (_) => const DescentSplashScreen(),
        );
    }
  }
}
