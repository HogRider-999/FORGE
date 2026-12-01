import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:forge/infrastructure/forge_database.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('database reopens in app-private storage', (tester) async {
    final root = await getApplicationSupportDirectory();
    final dir = await Directory(root.path).createTemp('foundation_test_');
    final path = p.join(dir.path, 'test.sqlite');
    try {
      final first = ForgeDatabase.open(path);
      first.setPreference('theme', 'dark');
      first.close();
      final second = ForgeDatabase.open(path);
      expect(second.preference('theme'), 'dark');
      second.close();
    } finally {
      if (await dir.exists()) await dir.delete(recursive: true);
    }
  });
}
