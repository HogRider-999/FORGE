import 'package:material_ui/material_ui.dart';
import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'core/theme.dart';
import 'infrastructure/forge_database.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    final directory = await getApplicationSupportDirectory();
    await directory.create(recursive: true);
    final db = ForgeDatabase.open(p.join(directory.path, 'forge.sqlite'));
    runApp(ForgeApp(database: db));
  } catch (_) {
    runApp(const StartupError());
  }
}

class StartupError extends StatelessWidget {
  const StartupError({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    supportedLocales: const [
      Locale('en'),
      Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant'),
    ],
    localizationsDelegates: const [
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    home: Builder(
      builder: (context) => Scaffold(
        body: Center(
          child: Text(
            Localizations.localeOf(context).languageCode == 'zh'
                ? '\u7121\u6cd5\u958b\u555f\u672c\u6a5f\u8cc7\u6599\u3002\u8acb\u91cd\u65b0\u555f\u52d5\u61c9\u7528\u7a0b\u5f0f\u3002'
                : 'Unable to open local data. Please restart the app.',
          ),
        ),
      ),
    ),
  );
}

class ForgeApp extends StatefulWidget {
  const ForgeApp({super.key, required this.database});
  final ForgeDatabase database;
  @override
  State<ForgeApp> createState() => _ForgeAppState();
}

class _ForgeAppState extends State<ForgeApp> {
  late ThemeMode mode;
  @override
  void initState() {
    super.initState();
    mode =
        ThemeMode.values
            .where((m) => m.name == widget.database.preference('theme'))
            .firstOrNull ??
        ThemeMode.system;
  }

  @override
  void dispose() {
    widget.database.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'FORGE',
    theme: ForgeTheme.make(Brightness.light),
    darkTheme: ForgeTheme.make(Brightness.dark),
    themeMode: mode,
    supportedLocales: const [
      Locale('en'),
      Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant'),
    ],
    localizationsDelegates: const [
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    home: Builder(
      builder: (context) {
        final zh = Localizations.localeOf(context).languageCode == 'zh';
        return Scaffold(
          appBar: AppBar(title: const Text('FORGE')),
          body: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 600),
              child: ListView(
                padding: const EdgeInsets.all(24),
                children: [
                  Text(
                    zh ? '\u5916\u89c0' : 'Appearance',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 16),
                  DropdownButtonFormField<ThemeMode>(
                    initialValue: mode,
                    decoration: InputDecoration(
                      labelText: zh ? '\u4e3b\u984c' : 'Theme',
                    ),
                    items: [
                      DropdownMenuItem(
                        value: ThemeMode.system,
                        child: Text(zh ? '\u8ddf\u96a8\u7cfb\u7d71' : 'System'),
                      ),
                      DropdownMenuItem(
                        value: ThemeMode.light,
                        child: Text(zh ? '\u6dfa\u8272' : 'Light'),
                      ),
                      DropdownMenuItem(
                        value: ThemeMode.dark,
                        child: Text(zh ? '\u6df1\u8272' : 'Dark'),
                      ),
                    ],
                    onChanged: (value) {
                      if (value == null) return;
                      try {
                        widget.database.setPreference('theme', value.name);
                        setState(() => mode = value);
                      } catch (_) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              zh
                                  ? '\u7121\u6cd5\u5132\u5b58\u8a2d\u5b9a\u3002'
                                  : 'Could not save settings.',
                            ),
                          ),
                        );
                      }
                    },
                  ),
                ],
              ),
            ),
          ),
        );
      },
    ),
  );
}
