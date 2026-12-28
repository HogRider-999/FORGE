import 'package:material_ui/material_ui.dart';

import 'font_choice.dart';

class ForgeTheme {
  static const lime = Color(0xffa3e635);

  /// Single card/panel radius used app-wide (ForgePanel included).
  static const radius = BorderRadius.all(Radius.circular(18));

  static ThemeData make(
    Brightness brightness, {
    ForgeFont font = ForgeFont.inter,
  }) {
    final dark = brightness == Brightness.dark;
    final canvas = dark ? const Color(0xff0a0a0a) : const Color(0xfff7f7f5);
    final panel = dark ? const Color(0xff171717) : const Color(0xffffffff);
    final ink = dark ? const Color(0xfffafafa) : const Color(0xff171717);
    final muted = dark ? const Color(0xffc4c4c4) : const Color(0xff4d4d4d);
    final line = dark ? const Color(0xff292929) : const Color(0xffe1e1dd);
    final elevated = dark ? const Color(0xff202020) : const Color(0xfff0f0ed);
    final accent = dark ? lime : const Color(0xff4d7c0f);
    final scheme = ColorScheme.fromSeed(seedColor: lime, brightness: brightness)
        .copyWith(
          primary: accent,
          onPrimary: dark ? canvas : panel,
          surface: panel,
          onSurface: ink,
          onSurfaceVariant: muted,
          outline: muted,
          outlineVariant: line,
          surfaceContainer: panel,
          surfaceContainerHigh: elevated,
          surfaceContainerHighest: elevated,
          surfaceTint: Colors.transparent,
          secondary: accent,
          secondaryContainer: line,
          onSecondaryContainer: ink,
        );
    final shape = RoundedRectangleBorder(borderRadius: radius);
    final buttonShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(13),
    );
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide(color: line),
    );
    final base = ThemeData(colorScheme: scheme);
    final type = font.textTheme(
      base.textTheme.apply(bodyColor: ink, displayColor: ink),
    );
    final family = font.family;
    final fallback = font.fallback;
    return base.copyWith(
      scaffoldBackgroundColor: canvas,
      // Press feedback is flash-free app-wide: no ripple/highlight band
      // on any surface (intentional press-scale animations remain).
      splashFactory: NoSplash.splashFactory,
      splashColor: Colors.transparent,
      highlightColor: Colors.transparent,
      hoverColor: Colors.transparent,
      focusColor: Colors.transparent,
      dividerColor: line,
      textTheme: type.copyWith(
        displaySmall: type.displaySmall?.copyWith(
          fontFeatures: const [FontFeature.tabularFigures()],
          fontSize: 32,
          fontWeight: FontWeight.w700,
          letterSpacing: -1,
          height: 1.05,
        ),
        headlineSmall: type.headlineSmall?.copyWith(
          fontFeatures: const [FontFeature.tabularFigures()],
          fontSize: 23,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.6,
        ),
        headlineMedium: type.headlineMedium?.copyWith(
          fontFeatures: const [FontFeature.tabularFigures()],
          fontSize: 25,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.8,
        ),
        titleLarge: type.titleLarge?.copyWith(
          fontFeatures: const [FontFeature.tabularFigures()],
          fontSize: 19,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.4,
        ),
        titleMedium: type.titleMedium?.copyWith(
          fontSize: 17,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.3,
        ),
        titleSmall: type.titleSmall?.copyWith(
          fontSize: 15,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.2,
        ),
        bodyLarge: type.bodyLarge?.copyWith(fontSize: 16, height: 1.35),
        bodyMedium: type.bodyMedium?.copyWith(
          fontSize: 14,
          height: 1.35,
          letterSpacing: -0.1,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
        bodySmall: type.bodySmall?.copyWith(
          fontSize: 12.5,
          height: 1.35,
          color: muted,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
        labelLarge: type.labelLarge?.copyWith(
          fontWeight: FontWeight.w600,
          letterSpacing: -0.1,
        ),
        labelMedium: type.labelMedium?.copyWith(
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
        ),
        labelSmall: type.labelSmall?.copyWith(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.5,
        ),
      ),
      appBarTheme: AppBarThemeData(
        backgroundColor: canvas,
        foregroundColor: ink,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: type.titleLarge?.copyWith(
          color: ink,
          fontSize: 19,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.4,
        ),
        iconTheme: IconThemeData(color: ink),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: panel,
        height: 58,
        indicatorColor: line,
        indicatorShape: shape,
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(
            size: 22,
            color: states.contains(WidgetState.selected) ? accent : muted,
          ),
        ),
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => TextStyle(
            fontFamily: family,
            fontFamilyFallback: fallback,
            fontSize: 10.5,
            fontWeight: states.contains(WidgetState.selected)
                ? FontWeight.w700
                : FontWeight.w500,
            color: states.contains(WidgetState.selected) ? accent : muted,
          ),
        ),
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: panel,
        indicatorColor: line,
        indicatorShape: shape,
        selectedIconTheme: IconThemeData(color: accent),
        unselectedIconTheme: IconThemeData(color: muted),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(48, 50),
          shape: buttonShape,
          overlayColor: Colors.transparent,
          backgroundColor: lime,
          foregroundColor: const Color(0xff0a0a0a),
          disabledBackgroundColor: elevated,
          disabledForegroundColor: muted,
          textStyle: TextStyle(
            fontFamily: family,
            fontFamilyFallback: fallback,
            fontSize: 15,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(48, 48),
          overlayColor: Colors.transparent,
          foregroundColor: ink,
          shape: buttonShape,
          side: BorderSide(color: line),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(44, 44),
          tapTargetSize: MaterialTapTargetSize.padded,
          overlayColor: Colors.transparent,
          shape: buttonShape,
          foregroundColor: accent,
          textStyle: TextStyle(
            fontFamily: family,
            fontFamilyFallback: fallback,
            fontSize: 15,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          minimumSize: const Size(44, 44),
          tapTargetSize: MaterialTapTargetSize.padded,
          foregroundColor: muted,
          overlayColor: Colors.transparent,
        ),
      ),
      inputDecorationTheme: InputDecorationThemeData(
        filled: true,
        fillColor: panel,
        constraints: const BoxConstraints(minHeight: 50),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 13,
        ),
        border: border,
        enabledBorder: border,
        focusedBorder: border.copyWith(
          borderSide: BorderSide(color: accent, width: 1.5),
        ),
        hintStyle: TextStyle(color: muted),
        labelStyle: TextStyle(color: muted),
        floatingLabelStyle: TextStyle(color: accent),
        prefixIconColor: muted,
        suffixIconColor: muted,
      ),
      dialogTheme: DialogThemeData(backgroundColor: panel, shape: shape),
      dividerTheme: DividerThemeData(color: line, space: 1, thickness: .7),
      cardTheme: CardThemeData(
        color: panel,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: shape,
      ),
      chipTheme: ChipThemeData(
        backgroundColor: elevated,
        selectedColor: accent.withValues(alpha: dark ? .16 : .12),
        disabledColor: elevated,
        checkmarkColor: accent,
        side: BorderSide.none,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
        labelStyle: TextStyle(
          fontFamily: family,
          fontFamilyFallback: fallback,
          color: ink,
          fontWeight: FontWeight.w500,
        ),
        secondaryLabelStyle: TextStyle(
          fontFamily: family,
          fontFamilyFallback: fallback,
          color: accent,
          fontWeight: FontWeight.w600,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        showCheckmark: false,
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: accent,
        linearTrackColor: line,
        circularTrackColor: line,
        linearMinHeight: 5,
        borderRadius: BorderRadius.circular(999),
      ),
      switchTheme: SwitchThemeData(
        overlayColor: const WidgetStatePropertyAll(Colors.transparent),
        thumbColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? const Color(0xff0a0a0a)
              : muted,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected) ? lime : elevated,
        ),
        trackOutlineColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected) ? lime : line,
        ),
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: accent,
        inactiveTrackColor: line,
        thumbColor: accent,
        overlayColor: Colors.transparent,
        trackHeight: 4,
      ),
      // Expansion headers (plan week, calorie trend, program sections)
      // sit on cards/panels: never paint a tinted band behind the
      // header when expanded or collapsed.
      expansionTileTheme: const ExpansionTileThemeData(
        backgroundColor: Colors.transparent,
        collapsedBackgroundColor: Colors.transparent,
        shape: Border(),
        collapsedShape: Border(),
      ),
      listTileTheme: ListTileThemeData(
        minTileHeight: 50,
        tileColor: Colors.transparent,
        selectedTileColor: Colors.transparent,
        iconColor: muted,
        textColor: ink,
        titleTextStyle: type.bodyLarge?.copyWith(
          color: ink,
          fontWeight: FontWeight.w500,
        ),
        subtitleTextStyle: type.bodySmall?.copyWith(color: muted),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: panel,
        elevation: 0,
        showDragHandle: true,
        dragHandleColor: muted,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: elevated,
        elevation: 6,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        textStyle: TextStyle(
          fontFamily: family,
          fontFamilyFallback: fallback,
          color: ink,
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: SegmentedButton.styleFrom(
          minimumSize: const Size(44, 44),
          tapTargetSize: MaterialTapTargetSize.padded,
          overlayColor: Colors.transparent,
          backgroundColor: elevated,
          foregroundColor: muted,
          selectedBackgroundColor: accent.withValues(alpha: dark ? .16 : .12),
          selectedForegroundColor: accent,
          side: BorderSide.none,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          textStyle: TextStyle(
            fontFamily: family,
            fontFamilyFallback: fallback,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      tabBarTheme: TabBarThemeData(
        labelColor: accent,
        unselectedLabelColor: muted,
        indicatorColor: accent,
        indicatorSize: TabBarIndicatorSize.label,
        dividerColor: line,
        labelStyle: TextStyle(
          fontFamily: family,
          fontFamilyFallback: fallback,
          fontWeight: FontWeight.w600,
        ),
      ),
      checkboxTheme: CheckboxThemeData(
        overlayColor: const WidgetStatePropertyAll(Colors.transparent),
        fillColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected) ? lime : null,
        ),
        checkColor: const WidgetStatePropertyAll(Color(0xff0a0a0a)),
        side: BorderSide(color: muted),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
      ),
      radioTheme: RadioThemeData(
        overlayColor: const WidgetStatePropertyAll(Colors.transparent),
        fillColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected) ? accent : muted,
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        // Dark surface in both modes, like the bottom navigation capsule.
        backgroundColor: dark ? elevated : ink,
        contentTextStyle: TextStyle(
          fontFamily: family,
          fontFamilyFallback: fallback,
          color: dark ? ink : canvas,
        ),
        actionTextColor: lime,
        elevation: 6,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        // Float above the bottom navigation / primary action button.
        insetPadding: const EdgeInsets.fromLTRB(16, 8, 16, 84),
      ),
    );
  }
}
