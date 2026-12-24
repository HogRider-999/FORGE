import 'dart:async';

import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

/// Selectable app fonts. Binary font files are not bundled; google_fonts
/// downloads and caches them at runtime, and text falls back to the system
/// font (with Noto Sans TC for Chinese) while offline or before download.
enum ForgeFont {
  inter('inter', 'Inter'),
  manrope('manrope', 'Manrope'),
  spaceGrotesk('space_grotesk', 'Space Grotesk');

  const ForgeFont(this.key, this.label);

  /// Persisted preference value.
  final String key;
  final String label;

  static ForgeFont fromKey(String? key) =>
      values.where((f) => f.key == key).firstOrNull ?? ForgeFont.inter;

  /// Font family name as registered by google_fonts.
  String get family => switch (this) {
    ForgeFont.inter => GoogleFonts.inter().fontFamily!,
    ForgeFont.manrope => GoogleFonts.manrope().fontFamily!,
    ForgeFont.spaceGrotesk => GoogleFonts.spaceGrotesk().fontFamily!,
  };

  /// Chinese fallback family, also fetched/cached by google_fonts.
  static String get chineseFallback => GoogleFonts.notoSansTc().fontFamily!;

  List<String> get fallback => [chineseFallback];

  TextTheme textTheme(TextTheme base) {
    final themed = switch (this) {
      ForgeFont.inter => GoogleFonts.interTextTheme(base),
      ForgeFont.manrope => GoogleFonts.manropeTextTheme(base),
      ForgeFont.spaceGrotesk => GoogleFonts.spaceGroteskTextTheme(base),
    };
    // Touch the Chinese fallback so it downloads/caches too, and make
    // sure a failed (offline) fetch never surfaces as an unhandled error:
    // the UI simply keeps rendering in the system font until it arrives.
    unawaited(GoogleFonts.pendingFonts().catchError((_) => <void>[]));
    return themed.apply(fontFamilyFallback: fallback);
  }

  /// Style for previewing this font in the picker, in its own typeface.
  TextStyle previewStyle({double fontSize = 20, FontWeight? fontWeight}) =>
      TextStyle(
        fontFamily: family,
        fontFamilyFallback: fallback,
        fontSize: fontSize,
        fontWeight: fontWeight ?? FontWeight.w700,
      );
}
