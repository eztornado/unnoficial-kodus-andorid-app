import 'package:material_ui/material_ui.dart';

import 'kodus_colors.dart';

/// Tema de Kodus: **dark-first**, fiel a los tokens del panel web
/// (fondos #101019, acento #f8b76d, DM Sans, tarjetas con borde).
///
/// DM Sans está empaquetada como asset (sin descargas en runtime);
/// [AppTheme.kodus] construye el tema una sola vez.
///
/// Requiere la familia 'DM Sans' declarada en pubspec.yaml.
ThemeData buildKodusTheme() {
  final base = ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    fontFamily: 'DM Sans',
    colorScheme: ColorScheme.dark(
      primary: KodusColors.accent,
      onPrimary: KodusColors.accentFg,
      primaryContainer: KodusColors.accentDark,
      onPrimaryContainer: KodusColors.accent,
      secondary: KodusColors.secondary,
      onSecondary: KodusColors.secondaryDark,
      tertiary: KodusColors.tertiary,
      error: KodusColors.red,
      surface: KodusColors.bg,
      onSurface: KodusColors.text,
      surfaceContainerHighest: KodusColors.bg3,
      onSurfaceVariant: KodusColors.textMuted,
      outline: KodusColors.border,
      outlineVariant: KodusColors.border,
      inverseSurface: KodusColors.bg4,
    ),
    scaffoldBackgroundColor: KodusColors.bg,
  );

  final textTheme = base.textTheme.apply(
    bodyColor: KodusColors.text,
    displayColor: KodusColors.text,
  );

  return base.copyWith(
    textTheme: textTheme,
    appBarTheme: AppBarTheme(
      centerTitle: false,
      backgroundColor: KodusColors.bg,
      surfaceTintColor: Colors.transparent,
      foregroundColor: KodusColors.text,
      elevation: 0,
      scrolledUnderElevation: 0,
      shape: const Border(
        bottom: BorderSide(color: KodusColors.border),
      ),
      titleTextStyle: textTheme.titleMedium?.copyWith(
        fontWeight: FontWeight.w600,
        letterSpacing: 0.2,
      ),
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      color: KodusColors.bg2,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: KodusColors.border),
      ),
      // Sombra sutil estilo token --shadow-card.
      margin: EdgeInsets.zero,
    ),
    dividerTheme: const DividerThemeData(color: KodusColors.border, thickness: 1),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: KodusColors.bg2,
      surfaceTintColor: Colors.transparent,
      indicatorColor: KodusColors.accentSoft,
      labelTextStyle: WidgetStatePropertyAll(
        textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w600),
      ),
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(
          color: states.contains(WidgetState.selected)
              ? KodusColors.accent
              : KodusColors.textMuted,
        ),
      ),
      height: 68,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: KodusColors.bgInput,
      hintStyle: textTheme.bodyMedium?.copyWith(color: KodusColors.textDim),
      labelStyle: textTheme.bodyMedium?.copyWith(color: KodusColors.textMuted),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: KodusColors.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: KodusColors.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: KodusColors.accent, width: 1.5),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: KodusColors.red),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: KodusColors.red, width: 1.5),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: KodusColors.accent,
        foregroundColor: KodusColors.accentFg,
        textStyle: textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700),
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    ),
    chipTheme: base.chipTheme.copyWith(
      backgroundColor: KodusColors.bg3,
      side: const BorderSide(color: KodusColors.borderStrong),
      labelStyle: textTheme.labelMedium,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? KodusColors.accentFg
            : KodusColors.textMuted,
      ),
      trackColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? KodusColors.accent
            : KodusColors.bg4,
      ),
    ),
    dropdownMenuTheme: const DropdownMenuThemeData(
      menuStyle: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(KodusColors.bg2),
        surfaceTintColor: WidgetStatePropertyAll(Colors.transparent),
      ),
    ),
    expansionTileTheme: const ExpansionTileThemeData(
      backgroundColor: KodusColors.bg2,
      collapsedBackgroundColor: KodusColors.bg2,
      iconColor: KodusColors.textMuted,
      collapsedIconColor: KodusColors.textMuted,
      shape: Border(),
      collapsedShape: Border(),
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(
        color: KodusColors.bg4,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: KodusColors.borderStrong),
      ),
      textStyle: textTheme.bodySmall,
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(
      color: KodusColors.accent,
      linearTrackColor: KodusColors.bg4,
    ),
      snackBarTheme: SnackBarThemeData(
      backgroundColor: KodusColors.bg4,
      contentTextStyle: textTheme.bodyMedium,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: const BorderSide(color: KodusColors.borderStrong),
      ),
    ),
  );
}

/// Instancia única del tema Kodus: `theme` y `darkTheme` comparten el
/// mismo objeto para no reconstruir el tema (GoogleFonts/textTheme) en
/// cada build de la raíz (review Kody, PR #27).
abstract final class AppTheme {
  static final ThemeData kodus = buildKodusTheme();
}
