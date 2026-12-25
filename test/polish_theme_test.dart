import 'package:flutter_test/flutter_test.dart';
import 'package:forge/core/theme.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  for (final brightness in Brightness.values) {
    test('$brightness theme keeps 44dp targets and tabular numbers', () {
      final theme = ForgeTheme.make(brightness);
      expect(
        theme.iconButtonTheme.style?.minimumSize?.resolve({}),
        const Size(44, 44),
      );
      expect(
        theme.textButtonTheme.style?.minimumSize?.resolve({}),
        const Size(44, 44),
      );
      expect(theme.listTileTheme.minTileHeight, greaterThanOrEqualTo(48));
      expect(
        theme.textTheme.bodySmall?.fontFeatures,
        contains(const FontFeature.tabularFigures()),
      );
      expect(
        theme.inputDecorationTheme.constraints?.minHeight,
        greaterThanOrEqualTo(48),
      );
    });
  }
}
