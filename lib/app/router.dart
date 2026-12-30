import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/paste/paste_screen.dart';

abstract final class AppRoutes {
  static const String paste = '/';
}

final routerProvider = Provider<GoRouter>((ref) {
  final router = GoRouter(
    initialLocation: AppRoutes.paste,
    routes: [GoRoute(path: AppRoutes.paste, builder: (_, _) => const PasteScreen())],
  );
  ref.onDispose(router.dispose);
  return router;
});
