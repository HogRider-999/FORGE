import 'package:material_ui/material_ui.dart';
import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'features/training/presentation/training_dashboard.dart';
import 'features/training/presentation/training_workspace.dart';
import 'core/theme.dart';
import 'core/strings.dart';
import 'app/app_shell.dart';
import 'features/training/presentation/exercise_page.dart';
import 'features/training/presentation/workout_page.dart';
import 'features/training/presentation/program_page.dart';
import 'features/backup/presentation/backup_page.dart';
import 'infrastructure/forge_database.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    final directory = await getApplicationSupportDirectory();
    await directory.create(recursive: true);
    final db = ForgeDatabase.open(p.join(directory.path, 'forge.sqlite'));
    runApp(ForgeApp(database: db));
  } on UnsupportedDatabaseVersion {
    runApp(const StartupError(newerDatabase: true));
  } catch (_) {
    runApp(const StartupError());
  }
}

class StartupError extends StatelessWidget {
  const StartupError({super.key, this.newerDatabase = false});
  final bool newerDatabase;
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
            newerDatabase
                ? ForgeStrings.of(context).newerDatabase
                : ForgeStrings.of(context).startupError,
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
  int restoreEpoch = 0;
  @override
  void initState() {
    super.initState();
    mode =
        ThemeMode.values
            .where((m) => m.name == widget.database.preference('theme'))
            .firstOrNull ??
        ThemeMode.dark;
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
        final strings = ForgeStrings.of(context);
        final tools = [
          ShellDestination(
            label: strings.exercises,
            icon: Icons.fitness_center,
            page: ExercisePage(database: widget.database),
          ),
          ShellDestination(
            label: strings.programs,
            icon: Icons.view_list_outlined,
            page: ProgramPage(database: widget.database),
          ),
          ShellDestination(
            label: strings.dataPrivacy,
            icon: Icons.folder_outlined,
            page: BackupPage(
              database: widget.database,
              files: SystemBackupFileAccess(),
              onRestored: () => setState(() {
                mode =
                    ThemeMode.values
                        .where(
                          (m) => m.name == widget.database.preference('theme'),
                        )
                        .firstOrNull ??
                    ThemeMode.dark;
                restoreEpoch++;
              }),
            ),
          ),
          ShellDestination(
            label: strings.appearance,
            icon: Icons.palette_outlined,
            page: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 600),
                child: ListView(
                  padding: const EdgeInsets.all(24),
                  children: [
                    Text(
                      strings.appearance,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 16),
                    DropdownButtonFormField<ThemeMode>(
                      initialValue: mode,
                      decoration: InputDecoration(labelText: strings.theme),
                      items: [
                        DropdownMenuItem(
                          value: ThemeMode.system,
                          child: Text(strings.system),
                        ),
                        DropdownMenuItem(
                          value: ThemeMode.light,
                          child: Text(strings.light),
                        ),
                        DropdownMenuItem(
                          value: ThemeMode.dark,
                          child: Text(strings.dark),
                        ),
                      ],
                      onChanged: (value) {
                        if (value == null) return;
                        try {
                          widget.database.setPreference('theme', value.name);
                          setState(() => mode = value);
                        } catch (_) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text(strings.saveError)),
                          );
                        }
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),
        ];
        return AppShell(
          key: ValueKey(restoreEpoch),
          destinations: [
            ShellDestination(
              label: strings.home,
              icon: Icons.home_outlined,
              page: TrainingDashboard(database: widget.database, tools: tools),
            ),
            ShellDestination(
              label: strings.training,
              icon: Icons.fitness_center,
              page: TrainingWorkspace(database: widget.database),
            ),
            ShellDestination(
              label: strings.progress,
              icon: Icons.show_chart,
              page: WorkoutHistoryPage(database: widget.database),
            ),
            ShellDestination(
              label: strings.more,
              icon: Icons.more_horiz,
              page: ListView(
                children: [
                  ListTile(
                    title: Text(
                      strings.more,
                      style: Theme.of(context).textTheme.headlineMedium,
                    ),
                  ),
                  for (final tool in tools.skip(2))
                    ListTile(
                      leading: Icon(tool.icon),
                      title: Text(tool.label),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => Scaffold(
                            appBar: AppBar(title: Text(tool.label)),
                            body: tool.page,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        );
      },
    ),
  );
}
