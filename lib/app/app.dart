import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../ui/theme.dart';
import 'router.dart';
/// Raíz de la aplicación: [MaterialApp.router] con el router y tema globales.
///
/// Tema **dark-first** con los tokens de Kodus (fondo #101019, acento
/// #f8b76d, DM Sans), como el panel web.
class KodusApp extends ConsumerWidget {
  const KodusApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(routerProvider);
    return MaterialApp.router(
      title: 'Kodus',
      debugShowCheckedModeBanner: false,
      // Tema único compartido: no reconstruir en cada build
      // (review Kody, PR #27).
      theme: AppTheme.kodus,
      darkTheme: AppTheme.kodus,
      themeMode: ThemeMode.dark,
      routerConfig: router,
    );
  }
}
