import 'app/account_flow.dart';
import 'features/wellness/foods/catalog.dart';
import 'features/updates/app_updates.dart';

import 'package:material_ui/material_ui.dart';
import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;

import 'features/training/presentation/training_dashboard.dart';
import 'features/training/presentation/training_workspace.dart';
import 'core/theme.dart';
import 'core/forge_components.dart';
import 'features/training/presentation/progress_page.dart';
import 'core/strings.dart';
import 'app/app_shell.dart';
import 'features/training/presentation/exercise_page.dart';
import 'features/training/presentation/program_page.dart';
import 'features/backup/presentation/backup_page.dart';
import 'infrastructure/forge_database.dart';
import 'features/wellness/presentation/nutrition_page.dart';
import 'features/wellness/presentation/metrics_page.dart';
import 'features/connect/presentation/connect_page.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    final db = await ForgeDatabase.openApp();
    try {
      ExerciseRepository(db).ensureBuiltInExercises(
        traditionalChinese:
            (LocalAccount(db).language ??
                WidgetsBinding
                    .instance
                    .platformDispatcher
                    .locale
                    .languageCode) ==
            'zh',
      );
    } catch (_) {
      db.close();
      rethrow;
    }
    // Legacy sleep date normalization is independent of catalog startup.
    // Malformed historical logs are preserved and remain visible as unavailable.
    try {
      SleepLogRepository(db).read();
    } catch (_) {}
    // Copy old sidecar products before the first portable backup. Leave the
    // original catalog intact and allow a later retry if storage is unavailable.
    try {
      await FoodCatalog.open(db);
    } catch (_) {}
    runApp(ForgeApp(database: db));
  } on UnsupportedDatabaseVersion {
    runApp(const StartupError(newerDatabase: true));
  } catch (_) {
    runApp(const StartupError());
  }
}

/// SnackBars belong to the page that showed them: clear them on navigation
/// so e.g. an Undo bar does not follow the user to another page.
class _SnackBarDismissObserver extends NavigatorObserver {
  void _clear() {
    final context = navigator?.context;
    if (context != null) {
      ScaffoldMessenger.maybeOf(context)?.clearSnackBars();
    }
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) => _clear();

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) => _clear();

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) =>
      _clear();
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
  final updates = AppUpdates();
  var navigatorKey = GlobalKey<NavigatorState>();
  late ThemeMode mode;
  int restoreEpoch = 0;
  int accountEpoch = 0;
  LocalAccount get account => LocalAccount(widget.database);
  void language(String code) {
    widget.database.setPreference(LocalAccount.languageKey, code);
    setState(() {});
  }

  void restart() {
    setState(() {
      mode = ThemeMode.dark;
      accountEpoch++;
      // Fresh navigator so pushed routes (e.g. Settings) do not survive reset.
      navigatorKey = GlobalKey<NavigatorState>();
    });
  }

  Locale? get locale => switch (account.language) {
    'zh' => const Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant'),
    'en' => const Locale('en'),
    _ =>
      WidgetsBinding.instance.platformDispatcher.locale.languageCode == 'zh'
          ? const Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant')
          : const Locale('en'),
  };
  @override
  void initState() {
    super.initState();
    mode =
        ThemeMode.values
            .where((m) => m.name == widget.database.preference('theme'))
            .firstOrNull ??
        ThemeMode.dark;
    // Check for a newer Android release as soon as the app opens.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final context = navigatorKey.currentContext;
      if (context != null) updates.check(context);
    });
  }

  @override
  void dispose() {
    widget.database.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    navigatorKey: navigatorKey,
    navigatorObservers: [_SnackBarDismissObserver()],
    key: ValueKey(accountEpoch),
    locale: locale,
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
        if (!account.ready) {
          return AccountFlow(
            database: widget.database,
            onLanguage: language,
            onDone: () {
              setState(() {});
            },
          );
        }
        Future<void> editAccount() async {
          await Navigator.push<void>(
            context,
            MaterialPageRoute(
              builder: (c) => AccountFlow(
                database: widget.database,
                onLanguage: language,
                editing: true,
                onDone: () {
                  Navigator.pop(c);
                  setState(() {
                    restoreEpoch++;
                  });
                },
              ),
            ),
          );
        }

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
                try {
                  ExerciseRepository(widget.database).ensureBuiltInExercises(
                    traditionalChinese:
                        Localizations.localeOf(context).languageCode == 'zh',
                  );
                } catch (_) {
                  // Restore succeeded. The library's manual import remains available.
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        tr(
                          context,
                          'Built-in catalog could not be loaded.',
                          '無法載入內建動作庫。',
                        ),
                      ),
                    ),
                  );
                }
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
            page: Builder(
              builder: (ctx) {
                final strings = ForgeStrings.of(ctx);
                return Align(
                  alignment: Alignment.topCenter,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 600),
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                      children: [
                        Text(
                          strings.appearance,
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        const SizedBox(height: 12),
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
                              widget.database.setPreference(
                                'theme',
                                value.name,
                              );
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
                );
              },
            ),
          ),
        ];
        Future<void> openTool(ShellDestination tool) =>
            Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => Scaffold(
                  appBar: AppBar(
                    title: Text(
                      tool == tools[3]
                          ? ForgeStrings.of(context).appearance
                          : tool == tools[2]
                          ? ForgeStrings.of(context).dataPrivacy
                          : tool.label,
                    ),
                  ),
                  body: SafeArea(child: tool.page),
                ),
              ),
            );
        Future<void> openSettings() => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (settingsContext) => Scaffold(
              appBar: AppBar(
                title: Text(tr(settingsContext, 'Settings', '設定')),
              ),
              body: SafeArea(
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    ForgeSection(
                      title: tr(settingsContext, 'Local account', '本機帳號'),
                    ),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.manage_accounts_outlined),
                      title: Text(
                        tr(settingsContext, 'Profile and plan', '個人資料與計畫'),
                      ),
                      onTap: editAccount,
                      trailing: const Icon(Icons.chevron_right),
                    ),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.language),
                      title: Text(tr(settingsContext, 'Language', '語言')),
                      subtitle: Text(
                        tr(settingsContext, 'Tap to switch language', '點選切換語言'),
                      ),
                      trailing: AccountLanguage(onLanguage: language),
                      onTap: () =>
                          toggleAccountLanguage(settingsContext, language),
                    ),
                    if (AppUpdates.supported) UpdateTile(updates),
                    const Divider(),
                    ForgeSection(
                      title: tr(settingsContext, 'Preferences', '偏好設定'),
                    ),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(tools[3].icon),
                      title: Text(ForgeStrings.of(settingsContext).appearance),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => openTool(tools[3]),
                    ),
                    const Divider(),
                    const SizedBox(height: 24),
                    ListTile(
                      leading: const Icon(Icons.restaurant_menu),
                      title: Text(
                        tr(settingsContext, 'Nutrition plan', '營養計畫'),
                      ),
                      onTap: () async {
                        await Navigator.push(
                          settingsContext,
                          MaterialPageRoute<void>(
                            builder: (_) => PlanEditor(
                              repo: WellnessRepository(widget.database),
                              day: DateTime.now(),
                            ),
                          ),
                        );
                        if (mounted) {
                          setState(() {});
                        }
                      },
                    ),
                    ForgeSection(title: tr(settingsContext, 'Training', '訓練')),
                    StatefulBuilder(
                      builder: (ctx, refresh) => Column(
                        children: [
                          for (final item in [
                            (
                              'prefill_previous',
                              tr(
                                ctx,
                                'Prefill previous set values',
                                '帶入上次組別數據',
                              ),
                              tr(
                                ctx,
                                'Start each set with last time\'s weight and reps',
                                '每組先帶入上次的重量與次數',
                              ),
                            ),
                            (
                              'auto_rest',
                              tr(ctx, 'Auto-start rest timer', '自動開始休息計時'),
                              tr(
                                ctx,
                                'Start resting as soon as a set is done',
                                '完成一組後自動開始休息計時',
                              ),
                            ),
                            (
                              'auto_advance_focus',
                              tr(
                                ctx,
                                'Auto-advance in Focus mode',
                                '專注模式自動進至下一組',
                              ),
                              tr(
                                ctx,
                                'Move to the next set after completing one',
                                '完成一組後自動跳到下一組',
                              ),
                            ),
                            (
                              'haptic_enabled',
                              tr(ctx, 'Haptic feedback', '觸覺回饋'),
                              tr(
                                ctx,
                                'Vibrate when rest ends and on key taps',
                                '休息結束與重要操作時震動提示',
                              ),
                            ),
                            (
                              'auto_advance_rotation',
                              tr(ctx, 'Advance completed rotation', '完成後推進循環'),
                              tr(
                                ctx,
                                'Move rotating programs to the next day after a workout',
                                '完成訓練後，循環課表自動進到下一天',
                              ),
                            ),
                          ])
                            SwitchListTile(
                              dense: true,
                              visualDensity: VisualDensity.compact,
                              contentPadding: EdgeInsets.zero,
                              title: Text(item.$2),
                              subtitle: Text(item.$3),
                              value:
                                  widget.database.preference(item.$1) !=
                                  'false',
                              onChanged: (v) {
                                widget.database.setPreference(
                                  item.$1,
                                  v.toString(),
                                );
                                refresh(() {});
                              },
                            ),
                        ],
                      ),
                    ),
                    const Divider(),
                    const SizedBox(height: 24),
                    ForgeSection(
                      title: tr(settingsContext, 'Integrations', '整合'),
                    ),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.hub_outlined),
                      title: const Text('FORGE Connect'),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => openTool(
                        ShellDestination(
                          label: 'FORGE Connect',
                          icon: Icons.hub_outlined,
                          page: ConnectPage(database: widget.database),
                        ),
                      ),
                    ),
                    const Divider(),
                    const SizedBox(height: 24),
                    ForgeSection(
                      title: tr(settingsContext, 'Data & privacy', '資料與隱私'),
                    ),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(tools[2].icon),
                      title: Text(ForgeStrings.of(settingsContext).dataPrivacy),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => openTool(tools[2]),
                    ),
                    const Divider(),
                    ResetAccountTile(
                      database: widget.database,
                      onReset: restart,
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        return AppShell(
          key: ValueKey(restoreEpoch),
          onHomeVisible: () => updates.check(context),
          destinations: [
            ShellDestination(
              label: strings.home,
              icon: Icons.home_outlined,
              page: TrainingDashboard(
                database: widget.database,
                openSettings: openSettings,
                openTraining: () => openTool(tools[1]),
              ),
            ),
            ShellDestination(
              label: strings.training,
              icon: Icons.fitness_center,
              page: TrainingWorkspace(database: widget.database),
            ),
            ShellDestination(
              label: strings.progress,
              icon: Icons.show_chart,
              page: ProgressPage(database: widget.database),
            ),
            ShellDestination(
              label: strings.more,
              icon: Icons.more_horiz,
              page: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  ForgeHeading(
                    title: strings.more,
                    subtitle: tr(context, 'Your workspace', '你的工作區'),
                  ),
                  const SizedBox(height: 20),
                  ListTile(
                    onTap: editAccount,
                    contentPadding: EdgeInsets.zero,
                    leading: const CircleAvatar(
                      child: Icon(Icons.person_outline),
                    ),
                    title: Text(tr(context, 'Local profile', '本機個人資料')),
                    subtitle: Text(tr(context, 'Offline workspace', '離線工作區')),
                  ),
                  const Divider(),
                  const SizedBox(height: 18),
                  ForgeSection(title: tr(context, 'Workspace', '工作區')),
                  for (final item in [
                    ShellDestination(
                      label: tr(context, 'Nutrition', '營養'),
                      icon: Icons.restaurant_outlined,
                      page: NutritionPage(database: widget.database),
                    ),
                    ShellDestination(
                      label: tr(context, 'Physique', '體態'),
                      icon: Icons.monitor_weight_outlined,
                      page: MetricsPage(
                        database: widget.database,
                        recovery: false,
                      ),
                    ),
                    ShellDestination(
                      label: tr(context, 'Recovery', '恢復'),
                      icon: Icons.bedtime_outlined,
                      page: MetricsPage(
                        database: widget.database,
                        recovery: true,
                      ),
                    ),
                    ShellDestination(
                      label: 'FORGE Connect',
                      icon: Icons.hub_outlined,
                      page: ConnectPage(database: widget.database),
                    ),
                  ])
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(item.icon),
                      title: Text(item.label),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => openTool(item),
                    ),
                  const Divider(),
                  const SizedBox(height: 18),
                  ForgeSection(title: tr(context, 'General', '一般')),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.settings_outlined),
                    title: Text(tr(context, 'Settings', '設定')),
                    subtitle: Text(
                      tr(context, 'Appearance, backup and privacy', '外觀、備份與隱私'),
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: openSettings,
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
