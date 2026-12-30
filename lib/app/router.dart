import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/about/about_screen.dart';
import '../features/history/history_screen.dart';
import '../features/paste/paste_screen.dart';
import '../features/settings/settings_screen.dart';

abstract final class AppRoutes {
  static const String paste = '/';
  static const String history = '/history';
  static const String settings = '/settings';
  static const String about = '/about';
}

final routerProvider = Provider<GoRouter>((ref) {
  final router = GoRouter(
    initialLocation: AppRoutes.paste,
    routes: [
      GoRoute(path: AppRoutes.paste, builder: (_, _) => const PasteScreen()),
      GoRoute(path: AppRoutes.history, builder: (_, _) => const HistoryScreen()),
      GoRoute(path: AppRoutes.settings, builder: (_, _) => const SettingsScreen()),
      GoRoute(path: AppRoutes.about, builder: (_, _) => const AboutScreen()),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});
