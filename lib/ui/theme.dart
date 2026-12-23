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
    splashFactory: NoSplash.splashFactory,
    highlightColor: Colors.transparent,
    hoverColor: KodusColors.cardLv2.withValues(alpha: 0.55),
  );

  // Escala tipográfica del web: títulos contenidos, metadatos pequeños y
  // números tabulares. Evita el aire "Material grande" del tema por defecto.
  final textTheme = base.textTheme
      .apply(bodyColor: KodusColors.text, displayColor: KodusColors.text)
      .copyWith(
        displaySmall: base.textTheme.displaySmall?.copyWith(
          fontSize: 34,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.8,
          height: 1.1,
        ),
        headlineMedium: base.textTheme.headlineMedium?.copyWith(
          fontSize: 28,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.6,
          height: 1.15,
        ),
        headlineSmall: base.textTheme.headlineSmall?.copyWith(
          fontSize: 23,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.35,
          height: 1.2,
        ),
        titleLarge: base.textTheme.titleLarge?.copyWith(
          fontSize: 19,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.2,
        ),
        titleMedium: base.textTheme.titleMedium?.copyWith(
          fontSize: 15,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.1,
        ),
        titleSmall: base.textTheme.titleSmall?.copyWith(
          fontSize: 13.5,
          fontWeight: FontWeight.w600,
        ),
        bodyLarge: base.textTheme.bodyLarge?.copyWith(
          fontSize: 15,
          height: 1.45,
        ),
        bodyMedium: base.textTheme.bodyMedium?.copyWith(
          fontSize: 13.5,
          height: 1.45,
        ),
        bodySmall: base.textTheme.bodySmall?.copyWith(
          fontSize: 12,
          height: 1.4,
        ),
        labelLarge: base.textTheme.labelLarge?.copyWith(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          letterSpacing: 0,
        ),
        labelMedium: base.textTheme.labelMedium?.copyWith(
          fontSize: 11.5,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.1,
        ),
        labelSmall: base.textTheme.labelSmall?.copyWith(
          fontSize: 10.5,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.35,
        ),
      );

  return base.copyWith(
    textTheme: textTheme,
    primaryTextTheme: textTheme,
    visualDensity: VisualDensity.compact,
    appBarTheme: AppBarTheme(
      centerTitle: false,
      backgroundColor: KodusColors.bg,
      surfaceTintColor: Colors.transparent,
      foregroundColor: KodusColors.text,
      elevation: 0,
      scrolledUnderElevation: 0,
      shape: const Border(bottom: BorderSide(color: KodusColors.border)),
      titleTextStyle: textTheme.titleMedium?.copyWith(
        fontWeight: FontWeight.w600,
        letterSpacing: -0.1,
      ),
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      color: KodusColors.cardLv1,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: const BorderSide(color: KodusColors.border),
      ),
      margin: EdgeInsets.zero,
    ),
    dividerTheme: const DividerThemeData(
      color: KodusColors.border,
      thickness: 1,
      space: 1,
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: KodusColors.cardLv1,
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
      height: 64,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: KodusColors.cardLv1,
      hintStyle: textTheme.bodyMedium?.copyWith(color: KodusColors.textDim),
      labelStyle: textTheme.bodyMedium?.copyWith(
        color: KodusColors.textSecondary,
      ),
      floatingLabelStyle: textTheme.bodySmall?.copyWith(
        color: KodusColors.accent,
        fontWeight: FontWeight.w600,
      ),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: KodusColors.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: KodusColors.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: KodusColors.accent, width: 1.4),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: KodusColors.red),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: KodusColors.red, width: 1.4),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: KodusColors.accent,
        foregroundColor: KodusColors.accentFg,
        disabledBackgroundColor: KodusColors.cardLv3,
        disabledForegroundColor: KodusColors.textDim,
        textStyle: textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: KodusColors.text,
        side: const BorderSide(color: KodusColors.borderStrong),
        textStyle: textTheme.labelLarge,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: KodusColors.accent,
        textStyle: textTheme.labelLarge,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(
        foregroundColor: KodusColors.textSecondary,
        highlightColor: KodusColors.cardLv3,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
    ),
    chipTheme: base.chipTheme.copyWith(
      backgroundColor: KodusColors.cardLv2,
      selectedColor: KodusColors.accentSoft,
      side: const BorderSide(color: KodusColors.borderStrong),
      labelStyle: textTheme.labelMedium?.copyWith(color: KodusColors.text),
      secondaryLabelStyle: textTheme.labelMedium?.copyWith(
        color: KodusColors.accent,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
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
            : KodusColors.cardLv3,
      ),
      trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
    ),
    checkboxTheme: CheckboxThemeData(
      fillColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? KodusColors.accent
            : Colors.transparent,
      ),
      checkColor: const WidgetStatePropertyAll(KodusColors.accentFg),
      side: const BorderSide(color: KodusColors.borderStrong),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
    ),
    radioTheme: RadioThemeData(
      fillColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? KodusColors.accent
            : KodusColors.textDim,
      ),
    ),
    dropdownMenuTheme: const DropdownMenuThemeData(
      menuStyle: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(KodusColors.cardLv1),
        surfaceTintColor: WidgetStatePropertyAll(Colors.transparent),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(8)),
            side: BorderSide(color: KodusColors.borderStrong),
          ),
        ),
      ),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: KodusColors.cardLv1,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: const BorderSide(color: KodusColors.borderStrong),
      ),
      textStyle: textTheme.bodyMedium,
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: KodusColors.cardLv1,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: KodusColors.borderStrong),
      ),
      titleTextStyle: textTheme.titleMedium,
      contentTextStyle: textTheme.bodyMedium,
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: KodusColors.cardLv1,
      surfaceTintColor: Colors.transparent,
      modalBackgroundColor: KodusColors.cardLv1,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(14)),
      ),
      showDragHandle: true,
      dragHandleColor: KodusColors.borderStrong,
    ),
    datePickerTheme: DatePickerThemeData(
      backgroundColor: KodusColors.cardLv1,
      surfaceTintColor: Colors.transparent,
      headerBackgroundColor: KodusColors.cardLv2,
      headerForegroundColor: KodusColors.text,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: KodusColors.borderStrong),
      ),
      dayForegroundColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? KodusColors.accentFg
            : KodusColors.text,
      ),
      dayBackgroundColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? KodusColors.accent
            : Colors.transparent,
      ),
      todayForegroundColor: const WidgetStatePropertyAll(KodusColors.accent),
      rangeSelectionBackgroundColor: KodusColors.accentSoft,
      rangeSelectionOverlayColor: const WidgetStatePropertyAll(
        Colors.transparent,
      ),
      dividerColor: KodusColors.border,
    ),
    tabBarTheme: TabBarThemeData(
      labelColor: KodusColors.text,
      unselectedLabelColor: KodusColors.textDim,
      labelStyle: textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w600),
      unselectedLabelStyle: textTheme.labelLarge,
      indicator: const UnderlineTabIndicator(
        borderSide: BorderSide(color: KodusColors.accent, width: 2),
        insets: EdgeInsets.symmetric(horizontal: 8),
      ),
      dividerColor: KodusColors.border,
      overlayColor: const WidgetStatePropertyAll(Colors.transparent),
    ),
    expansionTileTheme: const ExpansionTileThemeData(
      backgroundColor: Colors.transparent,
      collapsedBackgroundColor: Colors.transparent,
      iconColor: KodusColors.textMuted,
      collapsedIconColor: KodusColors.textMuted,
      shape: Border(),
      collapsedShape: Border(),
      textColor: KodusColors.text,
      collapsedTextColor: KodusColors.text,
    ),
    listTileTheme: ListTileThemeData(
      iconColor: KodusColors.textMuted,
      textColor: KodusColors.text,
      titleTextStyle: textTheme.bodyMedium?.copyWith(
        fontWeight: FontWeight.w500,
      ),
      subtitleTextStyle: textTheme.bodySmall?.copyWith(
        color: KodusColors.textSecondary,
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
      dense: true,
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(
        color: KodusColors.cardLv3,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: KodusColors.borderStrong),
      ),
      textStyle: textTheme.bodySmall,
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(
      color: KodusColors.accent,
      linearTrackColor: KodusColors.cardLv3,
      circularTrackColor: KodusColors.cardLv3,
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: KodusColors.cardLv3,
      contentTextStyle: textTheme.bodyMedium,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: const BorderSide(color: KodusColors.borderStrong),
      ),
    ),
    scrollbarTheme: ScrollbarThemeData(
      thumbColor: WidgetStatePropertyAll(
        KodusColors.cardLv3.withValues(alpha: 0.9),
      ),
      thickness: const WidgetStatePropertyAll(5),
      radius: const Radius.circular(4),
    ),
    textSelectionTheme: const TextSelectionThemeData(
      cursorColor: KodusColors.accent,
      selectionColor: KodusColors.accentGlow,
      selectionHandleColor: KodusColors.accent,
    ),
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        TargetPlatform.android: FadeUpwardsPageTransitionsBuilder(),
        TargetPlatform.iOS: FadeUpwardsPageTransitionsBuilder(),
        TargetPlatform.macOS: FadeUpwardsPageTransitionsBuilder(),
      },
    ),
  );
}

/// Instancia única del tema Kodus: `theme` y `darkTheme` comparten el
/// mismo objeto para no reconstruir el tema en cada build de la raíz.
abstract final class AppTheme {
  static final ThemeData kodus = buildKodusTheme();
}

/// Números tabulares: los contadores de tablas y métricas no "bailan" al
/// actualizarse. Se aplica en los widgets que muestran cifras.
const List<FontFeature> kTabularFigures = [FontFeature.tabularFigures()];
