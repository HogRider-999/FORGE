import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:forge/infrastructure/forge_database.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

void main() {
  test(
    'failed initial schema creation preserves existing data and version',
    () {
      final dir = Directory.systemTemp.createTempSync('forge_db_test_');
      addTearDown(() => dir.deleteSync(recursive: true));
      final path = p.join(dir.path, 'existing.sqlite');
      final raw = sqlite3.open(path);
      raw.execute(
        'CREATE TABLE preferences (key TEXT PRIMARY KEY, value TEXT)',
      );
      raw.execute("INSERT INTO preferences VALUES ('existing', 'kept')");
      raw.close();
      expect(() => ForgeDatabase.open(path), throwsA(isA<SqliteException>()));
      final check = sqlite3.open(path);
      expect(check.select('PRAGMA user_version').first.values.first, 0);
      expect(
        check.select('SELECT value FROM preferences').first['value'],
        'kept',
      );
      check.close();
    },
  );

  test('preference persists after closing and reopening', () {
    final dir = Directory.systemTemp.createTempSync('forge_db_test_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final path = p.join(dir.path, 'test.sqlite');
    final first = ForgeDatabase.open(path);
    expect(first.preference('theme'), isNull);
    first.setPreference('theme', 'dark');
    first.close();
    final second = ForgeDatabase.open(path);
    expect(second.preference('theme'), 'dark');
    second.close();
  });
  test('rejects newer schema without modifying it', () {
    final dir = Directory.systemTemp.createTempSync('forge_db_test_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final path = p.join(dir.path, 'future.sqlite');
    final raw = sqlite3.open(path);
    raw.execute('PRAGMA user_version = 99');
    raw.close();
    expect(
      () => ForgeDatabase.open(path),
      throwsA(isA<UnsupportedDatabaseVersion>()),
    );
    final check = sqlite3.open(path);
    expect(check.select('PRAGMA user_version').first.values.first, 99);
    check.close();
  });
}
