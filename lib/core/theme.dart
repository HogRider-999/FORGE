import 'package:material_ui/material_ui.dart';

class ForgeTheme {
  static ThemeData make(Brightness brightness) {
    final dark = brightness == Brightness.dark;
    final scheme =
        ColorScheme.fromSeed(
          seedColor: const Color(0xffa3e635),
          brightness: brightness,
        ).copyWith(
          surface: dark ? const Color(0xff171717) : const Color(0xffffffff),
          primary: dark ? const Color(0xffa3e635) : const Color(0xff4d7c0f),
        );
    return ThemeData(
      colorScheme: scheme,
      scaffoldBackgroundColor: dark
          ? const Color(0xff0a0a0a)
          : const Color(0xfffafafa),
      useMaterial3: true,
    );
  }
}
