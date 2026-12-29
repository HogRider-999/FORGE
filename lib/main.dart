import 'app/account_flow.dart';
import 'features/wellness/foods/catalog.dart';
import 'features/updates/app_updates.dart';

import 'package:material_ui/material_ui.dart';
import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;

import 'features/training/application/now_playing.dart';
import 'features/training/presentation/training_dashboard.dart';
import 'features/training/presentation/training_workspace.dart';
import 'core/theme.dart';
import 'core/empty_state.dart';
import 'core/forge_components.dart';
import 'core/profile_avatar.dart';
import 'core/font_choice.dart';

import 'package:flutter/foundation.dart'
    show kIsWeb, defaultTargetPlatform, TargetPlatform;
import 'package:flutter/services.dart' show MethodChannel;

import 'features/training/presentation/progress_page.dart';
import 'core/strings.dart';
import 'app/app_shell.dart';
import 'features/training/presentation/exercise_page.dart';
import 'features/training/presentation/program_page.dart';
import 'features/backup/presentation/backup_page.dart';
import 'infrastructure/forge_database.dart';
import 'features/wellness/presentation/macro_display.dart';
import 'features/wellness/presentation/nutrition_page.dart';
import 'features/wellness/presentation/metrics_page.dart';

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
  late final updates = AppUpdates(navigatorKey: () => navigatorKey);
  var navigatorKey = GlobalKey<NavigatorState>();
  late ThemeMode mode;
  bool liquidGlass = true;
  bool reduceBlur = false;
  double glassBlur = defaultGlassBlur;
  double navBarSize = defaultNavBarSize;
  bool reduceAnimation = false;
  ForgeFont font = ForgeFont.inter;
  double textScale = 1;
  int refreshRate = 60;
  double? displayMaxHz;

  bool prefBool(String key, bool fallback) =>
      switch (widget.database.preference(key)) {
        'true' => true,
        'false' => false,
        _ => fallback,
      };

  void setAppearance(String key, bool value, void Function(bool) apply) {
    widget.database.setPreference(key, value.toString());
    setState(() => apply(value));
  }

  Future<void> applyRefreshRate() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      final result = await const MethodChannel('forge/display')
          .invokeMethod<Map<Object?, Object?>>('setRefreshRate', refreshRate);
      final max = (result?['max'] as num?)?.toDouble();
      if (max != null && mounted && max != displayMaxHz) {
        setState(() => displayMaxHz = max);
      }
    } catch (_) {}
  }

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
    // One-time reset for the redesigned glass bar: older builds could
    // leave liquid_glass off / reduce_blur on from the buggy appearance
    // toggles, which made the new effect invisible. Turn the glass on
    // once so it can be seen; after this marker exists, the user's own
    // toggle choices are respected and never overridden again.
    if (widget.database.preference('glass_nav_v2') == null) {
      widget.database.setPreference('glass_nav_v2', '1');
      widget.database.setPreference('liquid_glass', 'true');
      widget.database.setPreference('reduce_blur', 'false');
    }
    liquidGlass = prefBool('liquid_glass', true);
    reduceBlur = prefBool('reduce_blur', false);
    glassBlur =
        (double.tryParse(widget.database.preference('glass_blur') ?? '') ??
                defaultGlassBlur)
            .clamp(0.0, 1.0);
    navBarSize = clampNavBarSize(
      double.tryParse(widget.database.preference('nav_bar_size') ?? '') ??
          defaultNavBarSize,
    );
    reduceAnimation = prefBool('reduce_animation', false);
    font = ForgeFont.fromKey(widget.database.preference('font_choice'));
    textScale =
        double.tryParse(widget.database.preference('text_scale') ?? '') ?? 1;
    if (![0.9, 1.0, 1.1].contains(textScale)) textScale = 1;
    // Migrate the old high-refresh toggle: on meant "as fast as possible".
    refreshRate =
        int.tryParse(widget.database.preference('refresh_rate_hz') ?? '') ??
        (prefBool('high_refresh_rate', false) ? 120 : 60);
    if (![60, 90, 120].contains(refreshRate)) refreshRate = 60;
    applyRefreshRate();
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
    theme: ForgeTheme.make(Brightness.light, font: font),
    darkTheme: ForgeTheme.make(Brightness.dark, font: font),
    themeMode: mode,
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(
        textScaler: TextScaler.linear(
          (MediaQuery.textScalerOf(context).scale(1) * textScale).clamp(
            0.8,
            1.6,
          ),
        ),
        disableAnimations:
            reduceAnimation || MediaQuery.of(context).disableAnimations,
      ),
      child: child ?? const SizedBox.shrink(),
    ),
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
              // Prompt for a known update right after login, even if the
              // cold-launch check already ran behind the login flow.
              WidgetsBinding.instance.addPostFrameCallback((_) {
                final ctx = navigatorKey.currentContext;
                if (ctx != null) updates.check(ctx, afterLogin: true);
              });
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
            page: StatefulBuilder(
              builder: (ctx, refresh) {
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
                          style: Theme.of(ctx).textTheme.titleLarge,
                        ),
                        const SizedBox(height: 16),
                        SegmentedButton<ThemeMode>(
                          segments: [
                            ButtonSegment(
                              value: ThemeMode.system,
                              label: Text(strings.system),
                            ),
                            ButtonSegment(
                              value: ThemeMode.light,
                              label: Text(strings.light),
                            ),
                            ButtonSegment(
                              value: ThemeMode.dark,
                              label: Text(strings.dark),
                            ),
                          ],
                          selected: {mode},
                          onSelectionChanged: (selection) {
                            final value = selection.first;
                            try {
                              widget.database.setPreference(
                                'theme',
                                value.name,
                              );
                              setState(() => mode = value);
                              refresh(() {});
                            } catch (_) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(content: Text(strings.saveError)),
                              );
                            }
                          },
                        ),
                        const SizedBox(height: 24),
                        ForgeSection(title: tr(ctx, 'Font', '字體')),
                        _SettingsCard(
                          children: [
                            for (final option in ForgeFont.values)
                              _FontOptionCard(
                                font: option,
                                selected: font == option,
                                description: switch (option) {
                                  ForgeFont.inter => tr(
                                    ctx,
                                    'Clean and modern, clearest numbers',
                                    '乾淨現代，數字最清楚',
                                  ),
                                  ForgeFont.manrope => tr(
                                    ctx,
                                    'Rounded and friendly, fitness feel',
                                    '圓潤友善，有健身感',
                                  ),
                                  ForgeFont.spaceGrotesk => tr(
                                    ctx,
                                    'Techy and bold, sporty edge',
                                    '科技運動感最強',
                                  ),
                                },
                                onTap: () {
                                  widget.database.setPreference(
                                    'font_choice',
                                    option.key,
                                  );
                                  setState(() => font = option);
                                  refresh(() {});
                                },
                              ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Text(
                          tr(
                            ctx,
                            'Chinese text uses Noto Sans TC. Fonts download once and are cached; offline, the system font is used until then.',
                            '中文使用思源黑體。字體會下載一次並快取；離線時先以系統字體顯示。',
                          ),
                          style: TextStyle(
                            fontSize: 12.5,
                            color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 20),
                        ForgeSection(title: tr(ctx, 'Text size', '字體大小')),
                        SizedBox(
                          width: double.infinity,
                          child: SegmentedButton<double>(
                            segments: [
                              ButtonSegment(
                                value: 0.9,
                                label: Text(tr(ctx, 'Small', '小')),
                              ),
                              ButtonSegment(
                                value: 1.0,
                                label: Text(tr(ctx, 'Default', '標準')),
                              ),
                              ButtonSegment(
                                value: 1.1,
                                label: Text(tr(ctx, 'Large', '大')),
                              ),
                            ],
                            selected: {textScale},
                            onSelectionChanged: (selection) {
                              final value = selection.first;
                              widget.database.setPreference(
                                'text_scale',
                                value.toString(),
                              );
                              setState(() => textScale = value);
                              refresh(() {});
                            },
                          ),
                        ),
                        const SizedBox(height: 20),
                        _SettingsCard(
                          children: [
                            _SettingsRow(
                              icon: Icons.auto_awesome_outlined,
                              title: tr(ctx, 'Glass navigation bar', '玻璃導覽列'),
                              subtitle: tr(
                                ctx,
                                'Content colours bleed through the floating bar. Off uses a solid bar.',
                                '內容顏色會透出暈染，關掉改用實心導覽列',
                              ),
                              trailing: Switch(
                                value: liquidGlass,
                                onChanged: (v) {
                                  setAppearance(
                                    'liquid_glass',
                                    v,
                                    (x) => liquidGlass = x,
                                  );
                                  refresh(() {});
                                },
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    tr(ctx, 'Glass blur', '霧化程度'),
                                    style: Theme.of(ctx).textTheme.titleSmall,
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    tr(
                                      ctx,
                                      'How frosted the glass bar looks. Drag to preview.',
                                      '導覽列玻璃的霧面程度，拖動即時預覽',
                                    ),
                                    style: Theme.of(ctx).textTheme.bodySmall,
                                  ),
                                  const SizedBox(height: 10),
                                  GlassBarPreview(
                                    blur: glassBlur,
                                    enabled: liquidGlass && !reduceBlur,
                                    size: navBarSize,
                                  ),
                                  Row(
                                    children: [
                                      Text(
                                        tr(ctx, 'Clear', '透明'),
                                        style: Theme.of(ctx)
                                            .textTheme
                                            .bodySmall,
                                      ),
                                      Expanded(
                                        child: Slider(
                                          value: glassBlur,
                                          divisions: 20,
                                          label:
                                              '${(glassBlur * 100).round()}%',
                                          onChanged: !liquidGlass || reduceBlur
                                              ? null
                                              : (v) {
                                                  widget.database.setPreference(
                                                    'glass_blur',
                                                    v.toString(),
                                                  );
                                                  setState(() => glassBlur = v);
                                                  refresh(() {});
                                                },
                                        ),
                                      ),
                                      Text(
                                        tr(ctx, 'Frosted', '霧面'),
                                        style: Theme.of(ctx)
                                            .textTheme
                                            .bodySmall,
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    tr(ctx, 'Navigation bar size', '導覽列大小'),
                                    style: Theme.of(ctx).textTheme.titleSmall,
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    tr(
                                      ctx,
                                      'How big the floating bar is. Drag to preview.',
                                      '浮動導覽列的大小，拖動即時預覽',
                                    ),
                                    style: Theme.of(ctx).textTheme.bodySmall,
                                  ),
                                  Row(
                                    children: [
                                      Text(
                                        tr(ctx, 'Smaller', '更小'),
                                        style: Theme.of(ctx)
                                            .textTheme
                                            .bodySmall,
                                      ),
                                      Expanded(
                                        child: Slider(
                                          value: navBarSize,
                                          min: minNavBarSize,
                                          max: maxNavBarSize,
                                          divisions: 12,
                                          label:
                                              '${(navBarSize * 100).round()}%',
                                          onChanged: (v) {
                                            widget.database.setPreference(
                                              'nav_bar_size',
                                              v.toString(),
                                            );
                                            setState(() => navBarSize = v);
                                            refresh(() {});
                                          },
                                        ),
                                      ),
                                      Text(
                                        tr(ctx, 'Bigger', '更大'),
                                        style: Theme.of(ctx)
                                            .textTheme
                                            .bodySmall,
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            _SettingsRow(
                              icon: Icons.water_drop_outlined,
                              title: tr(ctx, 'Reduce blur', '減少模糊'),
                              subtitle: tr(
                                ctx,
                                'Solid fills instead of frosted glass',
                                '以實色填滿取代毛玻璃',
                              ),
                              trailing: Switch(
                                value: reduceBlur,
                                // Meaningless while the glass bar is off.
                                onChanged: !liquidGlass
                                    ? null
                                    : (v) {
                                        setAppearance(
                                          'reduce_blur',
                                          v,
                                          (x) => reduceBlur = x,
                                        );
                                        refresh(() {});
                                      },
                              ),
                            ),
                            _SettingsRow(
                              icon: Icons.animation_outlined,
                              title: tr(ctx, 'Reduce animation', '減少動畫'),
                              subtitle: tr(
                                ctx,
                                'Minimize motion across the app',
                                '減少整個 App 的動態效果',
                              ),
                              trailing: Switch(
                                value: reduceAnimation,
                                onChanged: (v) {
                                  setAppearance(
                                    'reduce_animation',
                                    v,
                                    (x) => reduceAnimation = x,
                                  );
                                  refresh(() {});
                                },
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 20),
                        ForgeSection(
                          title: tr(ctx, 'Nutrition display', '營養顯示'),
                        ),
                        _SettingsCard(
                          children: [
                            Padding(
                              padding: const EdgeInsets.fromLTRB(
                                16,
                                14,
                                16,
                                16,
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Icon(
                                        Icons.donut_large_outlined,
                                        size: 20,
                                        color: Theme.of(ctx)
                                            .colorScheme
                                            .onSurfaceVariant,
                                      ),
                                      const SizedBox(width: 16),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              tr(
                                                ctx,
                                                'Protein, carbs and fat as',
                                                '蛋白質、碳水與脂肪顯示為',
                                              ),
                                              style: TextStyle(
                                                fontSize: 16,
                                                fontWeight: FontWeight.w500,
                                                color: Theme.of(ctx)
                                                    .colorScheme
                                                    .onSurface,
                                              ),
                                            ),
                                            Text(
                                              tr(
                                                ctx,
                                                'Shown on Today and Nutrition',
                                                '顯示在今日與營養頁',
                                              ),
                                              style: TextStyle(
                                                fontSize: 13,
                                                color: Theme.of(ctx)
                                                    .colorScheme
                                                    .onSurfaceVariant,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 12),
                                  SizedBox(
                                    width: double.infinity,
                                    child: SegmentedButton<NutritionDisplay>(
                                      segments: [
                                        ButtonSegment(
                                          value: NutritionDisplay.bars,
                                          icon: const Icon(
                                            Icons.bar_chart,
                                            size: 18,
                                          ),
                                          label: Text(
                                            tr(ctx, 'Bars', '進度條'),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                        ButtonSegment(
                                          value: NutritionDisplay.donut,
                                          icon: const Icon(
                                            Icons.donut_large_outlined,
                                            size: 18,
                                          ),
                                          label: Text(
                                            tr(ctx, 'Donut', '圓餅圖'),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                      ],
                                      selected: {
                                        nutritionDisplayOf(widget.database),
                                      },
                                      onSelectionChanged: (selection) {
                                        final value = selection.first;
                                        try {
                                          setNutritionDisplay(
                                            widget.database,
                                            value,
                                          );
                                          // Rebuild the shell so Today /
                                          // Nutrition pick it up at once.
                                          setState(() {});
                                          refresh(() {});
                                        } catch (_) {
                                          ScaffoldMessenger.of(
                                            ctx,
                                          ).showSnackBar(
                                            SnackBar(
                                              content: Text(strings.saveError),
                                            ),
                                          );
                                        }
                                      },
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 24),
                        ForgeSection(title: tr(ctx, 'Performance', '效能')),
                        _SettingsCard(
                          children: [
                            Padding(
                              padding: const EdgeInsets.fromLTRB(
                                16,
                                14,
                                16,
                                16,
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Icon(
                                        Icons.speed_outlined,
                                        size: 20,
                                        color: Theme.of(ctx)
                                            .colorScheme
                                            .onSurfaceVariant,
                                      ),
                                      const SizedBox(width: 16),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              tr(ctx, 'Refresh rate', '螢幕更新率'),
                                              style: TextStyle(
                                                fontSize: 16,
                                                fontWeight: FontWeight.w500,
                                                color: Theme.of(ctx)
                                                    .colorScheme
                                                    .onSurface,
                                              ),
                                            ),
                                            Text(
                                              displayMaxHz == null
                                                  ? tr(
                                                      ctx,
                                                      'How often the display redraws (Android)',
                                                      '螢幕每秒重新整理的次數（Android）',
                                                    )
                                                  : tr(
                                                      ctx,
                                                      'This display supports up to ${displayMaxHz!.round()} Hz',
                                                      '這台螢幕最高支援 ${displayMaxHz!.round()} Hz',
                                                    ),
                                              style: TextStyle(
                                                fontSize: 13,
                                                color: Theme.of(ctx)
                                                    .colorScheme
                                                    .onSurfaceVariant,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 14),
                                  SizedBox(
                                    width: double.infinity,
                                    child: SegmentedButton<int>(
                                      segments: const [
                                        ButtonSegment(
                                          value: 60,
                                          label: Text('60 Hz'),
                                        ),
                                        ButtonSegment(
                                          value: 90,
                                          label: Text('90 Hz'),
                                        ),
                                        ButtonSegment(
                                          value: 120,
                                          label: Text('120 Hz'),
                                        ),
                                      ],
                                      selected: {refreshRate},
                                      onSelectionChanged:
                                          !kIsWeb &&
                                              defaultTargetPlatform ==
                                                  TargetPlatform.android
                                          ? (selection) {
                                              final value = selection.first;
                                              widget.database.setPreference(
                                                'refresh_rate_hz',
                                                value.toString(),
                                              );
                                              setState(
                                                () => refreshRate = value,
                                              );
                                              refresh(() {});
                                              applyRefreshRate();
                                            }
                                          : null,
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Icon(
                                        Icons.battery_alert_outlined,
                                        size: 18,
                                        color: Theme.of(ctx)
                                            .colorScheme
                                            .onSurfaceVariant,
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          tr(
                                            ctx,
                                            'Higher refresh rates feel smoother but drain more battery and can warm the phone. Battery saver may cap the display at 60 Hz.',
                                            '更新率越高越滑順，但更耗電、手機也可能發熱。省電模式可能會把螢幕限制在 60 Hz。',
                                          ),
                                          style: TextStyle(
                                            fontSize: 12.5,
                                            height: 1.35,
                                            color: Theme.of(ctx)
                                                .colorScheme
                                                .onSurfaceVariant,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 24),
                        ForgeSection(title: tr(ctx, 'Music', '音樂')),
                        _SettingsCard(
                          children: [
                            _SettingsRow(
                              icon: Icons.album_outlined,
                              title: tr(ctx, 'Music disc', '休息音樂碟'),
                              subtitle: tr(
                                ctx,
                                'A spinning record by the rest timer (Android). Reads only the current track to display it — nothing is stored or uploaded.',
                                '休息計時器旁的轉動黑膠碟（Android）。只讀取目前歌曲來顯示，不儲存、不上傳。',
                              ),
                              trailing: Switch(
                                value: prefBool('music_disc', true),
                                onChanged: (v) {
                                  widget.database.setPreference(
                                    'music_disc',
                                    v.toString(),
                                  );
                                  refresh(() {});
                                },
                              ),
                            ),
                            _SettingsRow(
                              icon: Icons.notifications_outlined,
                              title: tr(ctx, 'Notification access', '通知存取權限'),
                              subtitle: tr(
                                ctx,
                                'Allow FORGE in system settings so the disc can show the song and control playback',
                                '在系統設定允許 FORGE，碟面才能顯示歌曲並控制播放',
                              ),
                              trailing: const Icon(Icons.chevron_right),
                              onTap: NowPlayingService().supported
                                  ? () =>
                                        NowPlayingService().openAccessSettings()
                                  : null,
                            ),
                          ],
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
        Future<void> openNutritionPlan(BuildContext from) async {
          await Navigator.push(
            from,
            MaterialPageRoute<void>(
              builder: (_) => PlanEditor(
                repo: WellnessRepository(widget.database),
                day: DateTime.now(),
              ),
            ),
          );
          if (mounted) setState(() {});
        }

        Future<void> openSettings() {
          final aboutKey = GlobalKey();
          final trainingKey = GlobalKey();
          final resetKey = GlobalKey();
          Future<void> jumpTo(GlobalKey key) async {
            await WidgetsBinding.instance.endOfFrame;
            final target = key.currentContext;
            if (target != null && target.mounted) {
              await Scrollable.ensureVisible(
                target,
                alignment: 0.04,
                duration: const Duration(milliseconds: 280),
              );
            }
          }

          // Every setting, including the ones inside subpages, with plain
          // words people might search in either language. Picking one
          // opens that page or scrolls to it on this page.
          List<_SettingsEntry> searchEntries(BuildContext ctx) {
            final account = tr(ctx, 'Local account', '本機帳號');
            final appearance = ForgeStrings.of(ctx).appearance;
            final training = tr(ctx, 'Training', '訓練');
            return [
              (
                Icons.manage_accounts_outlined,
                tr(ctx, 'Profile and plan', '個人資料與計畫'),
                account,
                'nickname goal dates 暱稱 目標 課表日期 頭像 avatar profile',
                editAccount,
              ),
              (
                Icons.language,
                tr(ctx, 'Language', '語言'),
                account,
                'language english chinese 英文 中文 語言',
                () async => toggleAccountLanguage(ctx, language),
              ),
              if (AppUpdates.supported)
                (
                  Icons.system_update,
                  tr(ctx, 'Check for updates', '檢查更新'),
                  tr(ctx, 'About', '關於'),
                  'version update about 版本 更新 關於 第幾版',
                  () => jumpTo(aboutKey),
                ),
              (
                Icons.palette_outlined,
                tr(ctx, 'Theme', '主題'),
                appearance,
                'theme dark light system 深色 淺色 主題 外觀',
                () => openTool(tools[3]),
              ),
              (
                Icons.text_fields,
                tr(ctx, 'Font', '字體'),
                appearance,
                'font typeface 字體 字型 外觀',
                () => openTool(tools[3]),
              ),
              (
                Icons.format_size,
                tr(ctx, 'Text size', '字體大小'),
                appearance,
                'text size large small 字級 字體大小 大小 外觀',
                () => openTool(tools[3]),
              ),
              (
                Icons.auto_awesome_outlined,
                tr(ctx, 'Glass navigation bar', '玻璃導覽列'),
                appearance,
                'glass navigation bar liquid blur frost clear transparency size big small 玻璃 導覽 導覽列 效果 模糊 霧化 霧面 透明 透明度 大小 外觀',
                () => openTool(tools[3]),
              ),
              (
                Icons.donut_large_outlined,
                tr(ctx, 'Nutrition display', '營養顯示'),
                appearance,
                'nutrition display donut bars chart macros protein '
                    '營養 顯示 圓餅 圓餅圖 進度條 圖表 蛋白質 外觀',
                () => openTool(tools[3]),
              ),
              (
                Icons.speed_outlined,
                tr(ctx, 'Refresh rate', '螢幕更新率'),
                appearance,
                'refresh rate hz 60 90 120 更新率 螢幕 外觀',
                () => openTool(tools[3]),
              ),
              (
                Icons.album_outlined,
                tr(ctx, 'Music disc', '休息音樂碟'),
                appearance,
                'music disc song notification 音樂 碟 歌曲 通知 外觀',
                () => openTool(tools[3]),
              ),
              (
                Icons.restaurant_menu,
                tr(ctx, 'Nutrition plan', '營養計畫'),
                tr(ctx, 'Preferences', '偏好設定'),
                'nutrition calories macros protein 營養 熱量 蛋白質 目標',
                () => openNutritionPlan(ctx),
              ),
              (
                Icons.history,
                tr(ctx, 'Prefill previous set values', '帶入上次組別數據'),
                training,
                'prefill previous weight reps 帶入 上次 重量 次數',
                () => jumpTo(trainingKey),
              ),
              (
                Icons.timer_outlined,
                tr(ctx, 'Auto-start rest timer', '自動開始休息計時'),
                training,
                'rest timer auto 休息 計時 自動',
                () => jumpTo(trainingKey),
              ),
              (
                Icons.skip_next_outlined,
                tr(ctx, 'Auto-advance in Focus mode', '專注模式自動進至下一組'),
                training,
                'focus advance next set 專注 下一組 自動',
                () => jumpTo(trainingKey),
              ),
              (
                Icons.vibration,
                tr(ctx, 'Haptic feedback', '觸覺回饋'),
                training,
                'haptic vibration 震動 觸覺 回饋',
                () => jumpTo(trainingKey),
              ),
              (
                Icons.autorenew,
                tr(ctx, 'Advance completed rotation', '完成後推進循環'),
                training,
                'rotation program 循環 課表 推進',
                () => jumpTo(trainingKey),
              ),
              (
                tools[2].icon,
                ForgeStrings.of(ctx).dataPrivacy,
                tr(ctx, 'Data & privacy', '資料與隱私'),
                'backup restore export import privacy 備份 還原 匯出 匯入 隱私 資料',
                () => openTool(tools[2]),
              ),
              (
                Icons.restart_alt,
                tr(ctx, 'Reset local account', '重設本機帳號'),
                tr(ctx, 'Data & privacy', '資料與隱私'),
                'reset delete account 重設 重置 刪除 帳號 清除',
                () => jumpTo(resetKey),
              ),
            ];
          }

          return Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (settingsContext) => Scaffold(
                appBar: AppBar(
                  title: Text(tr(settingsContext, 'Settings', '設定')),
                ),
                body: SafeArea(
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      _SettingsSearchBar(
                        label: tr(
                          settingsContext,
                          'Search settings, e.g. font, backup',
                          '搜尋設定，例：字體、備份、震動',
                        ),
                        onTap: () async {
                          final action = await Navigator.of(settingsContext)
                              .push<Future<void> Function()>(
                                MaterialPageRoute(
                                  builder: (_) => _SettingsSearchPage(
                                    entries: searchEntries(settingsContext),
                                  ),
                                ),
                              );
                          if (action != null) await action();
                        },
                      ),
                      const SizedBox(height: 20),
                      ForgeSection(
                        title: tr(settingsContext, 'Local account', '本機帳號'),
                      ),
                      _SettingsCard(
                        children: [
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 12,
                            ),
                            child: Row(
                              children: [
                                ProfileAvatar(
                                  database: widget.database,
                                  radius: 26,
                                  onChanged: () => setState(() {}),
                                ),
                                const SizedBox(width: 16),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        tr(
                                          settingsContext,
                                          'Profile picture',
                                          '個人頭像',
                                        ),
                                        style: const TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                      Text(
                                        tr(
                                          settingsContext,
                                          'Tap to change or adjust its position',
                                          '點一下更換或調整位置',
                                        ),
                                        style: TextStyle(
                                          fontSize: 13,
                                          color: Theme.of(settingsContext)
                                              .colorScheme
                                              .onSurfaceVariant,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          _SettingsRow(
                            icon: Icons.manage_accounts_outlined,
                            title: tr(
                              settingsContext,
                              'Profile and plan',
                              '個人資料與計畫',
                            ),
                            subtitle: tr(
                              settingsContext,
                              'Nickname, goal and program dates',
                              '暱稱、目標與課表日期',
                            ),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: editAccount,
                          ),
                          _SettingsRow(
                            icon: Icons.language,
                            title: tr(settingsContext, 'Language', '語言'),
                            subtitle: tr(
                              settingsContext,
                              'Tap to switch language',
                              '點選切換語言',
                            ),
                            trailing: AccountLanguage(onLanguage: language),
                            onTap: () => toggleAccountLanguage(
                              settingsContext,
                              language,
                            ),
                          ),
                        ],
                      ),
                      if (AppUpdates.supported) ...[
                        const SizedBox(height: 24),
                        Column(
                          key: aboutKey,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            ForgeSection(
                              title: tr(settingsContext, 'About', '關於'),
                            ),
                            _SettingsCard(
                              children: [
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 16,
                                  ),
                                  // Own Material so the
                                  // tile's ink splash
                                  // paints above the card.
                                  child: Material(
                                    type: MaterialType.transparency,
                                    child: UpdateTile(updates),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ],
                      const SizedBox(height: 24),
                      ForgeSection(
                        title: tr(settingsContext, 'Preferences', '偏好設定'),
                      ),
                      _SettingsCard(
                        children: [
                          _SettingsRow(
                            icon: tools[3].icon,
                            title: ForgeStrings.of(settingsContext).appearance,
                            subtitle: tr(
                              settingsContext,
                              'Theme, font, glass, nutrition display and more',
                              '主題、字體、玻璃、營養顯示等',
                            ),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: () => openTool(tools[3]),
                          ),
                        ],
                      ),
                      const SizedBox(height: 24),
                      _SettingsCard(
                        children: [
                          _SettingsRow(
                            icon: Icons.restaurant_menu,
                            title: tr(
                              settingsContext,
                              'Nutrition plan',
                              '營養計畫',
                            ),
                            subtitle: tr(
                              settingsContext,
                              'Calorie and macro targets',
                              '熱量與營養目標',
                            ),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: () => openNutritionPlan(settingsContext),
                          ),
                        ],
                      ),
                      const SizedBox(height: 24),
                      KeyedSubtree(
                        key: trainingKey,
                        child: ForgeSection(
                          title: tr(settingsContext, 'Training', '訓練'),
                        ),
                      ),
                      StatefulBuilder(
                        builder: (ctx, refresh) => _SettingsCard(
                          children: [
                            for (final item in [
                              (
                                'prefill_previous',
                                Icons.history,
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
                                Icons.timer_outlined,
                                tr(ctx, 'Auto-start rest timer', '自動開始休息計時'),
                                tr(
                                  ctx,
                                  'Start resting as soon as a set is done',
                                  '完成一組後自動開始休息計時',
                                ),
                              ),
                              (
                                'auto_advance_focus',
                                Icons.skip_next_outlined,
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
                                Icons.vibration,
                                tr(ctx, 'Haptic feedback', '觸覺回饋'),
                                tr(
                                  ctx,
                                  'Vibrate when rest ends and on key taps',
                                  '休息結束與重要操作時震動提示',
                                ),
                              ),
                              (
                                'auto_advance_rotation',
                                Icons.autorenew,
                                tr(
                                  ctx,
                                  'Advance completed rotation',
                                  '完成後推進循環',
                                ),
                                tr(
                                  ctx,
                                  'Move rotating programs to the next day after a workout',
                                  '完成訓練後，循環課表自動進到下一天',
                                ),
                              ),
                            ])
                              _SettingsRow(
                                icon: item.$2,
                                title: item.$3,
                                subtitle: item.$4,
                                trailing: Switch(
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
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 24),
                      ForgeSection(
                        title: tr(settingsContext, 'Data & privacy', '資料與隱私'),
                      ),
                      _SettingsCard(
                        children: [
                          _SettingsRow(
                            icon: tools[2].icon,
                            title: ForgeStrings.of(settingsContext).dataPrivacy,
                            subtitle: tr(
                              settingsContext,
                              'Backup, restore and export',
                              '備份、還原與匯出',
                            ),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: () => openTool(tools[2]),
                          ),
                        ],
                      ),
                      const SizedBox(height: 24),
                      KeyedSubtree(
                        key: resetKey,
                        child: ResetAccountTile(
                          database: widget.database,
                          onReset: restart,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        }

        return AppShell(
          key: ValueKey(restoreEpoch),
          liquidGlass: liquidGlass,
          reduceBlur: reduceBlur,
          glassBlur: glassBlur,
          navBarSize: navBarSize,
          onHomeVisible: () => updates.check(context, afterLogin: true),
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
                padding: EdgeInsets.fromLTRB(
                  14,
                  14,
                  14,
                  MediaQuery.paddingOf(context).bottom + 20,
                ),
                children: [
                  ForgeHeading(
                    title: strings.more,
                    subtitle: tr(context, 'Your workspace', '你的工作區'),
                  ),
                  const SizedBox(height: 20),
                  _SettingsCard(
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                        child: InkWell(
                          onTap: editAccount,
                          child: Row(
                            children: [
                              ProfileAvatar(
                                database: widget.database,
                                onChanged: () => setState(() {}),
                              ),
                              const SizedBox(width: 16),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      tr(context, 'Local profile', '本機個人資料'),
                                      style: const TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                    Text(
                                      tr(context, 'Offline workspace', '離線工作區'),
                                      style: TextStyle(
                                        fontSize: 13,
                                        color: Theme.of(context)
                                            .colorScheme
                                            .onSurfaceVariant,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Icon(
                                Icons.chevron_right,
                                size: 20,
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSurfaceVariant,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),
                  ForgeSection(title: tr(context, 'Workspace', '工作區')),
                  _SettingsCard(
                    children: [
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
                      ])
                        _SettingsRow(
                          icon: item.icon,
                          title: item.label,
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => openTool(item),
                        ),
                    ],
                  ),
                  const SizedBox(height: 24),
                  ForgeSection(title: tr(context, 'General', '一般')),
                  _SettingsCard(
                    children: [
                      _SettingsRow(
                        icon: Icons.settings_outlined,
                        title: tr(context, 'Settings', '設定'),
                        subtitle: tr(
                          context,
                          'Appearance, backup and privacy',
                          '外觀、備份與隱私',
                        ),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: openSettings,
                      ),
                    ],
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

/// One searchable setting: icon, title, where it lives, extra search
/// words in both languages, and what picking it does.
typedef _SettingsEntry = (
  IconData,
  String,
  String,
  String,
  Future<void> Function(),
);

/// Tappable search bar at the top of Settings; opens the search page.
class _SettingsSearchBar extends StatelessWidget {
  const _SettingsSearchBar({required this.label, required this.onTap});
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      label: label,
      child: Material(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Row(
                children: [
                  Icon(Icons.search, size: 20, color: colors.onSurfaceVariant),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      label,
                      style: TextStyle(
                        fontSize: 15,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Search page for Settings. Picking a result pops back to Settings and
/// hands the entry's action to it, so subpages open from there and
/// on-page settings scroll into view.
class _SettingsSearchPage extends StatefulWidget {
  const _SettingsSearchPage({required this.entries});
  final List<_SettingsEntry> entries;

  @override
  State<_SettingsSearchPage> createState() => _SettingsSearchPageState();
}

class _SettingsSearchPageState extends State<_SettingsSearchPage> {
  final controller = TextEditingController();
  var query = '';

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final needle = query.replaceAll(' ', '');
    final results = needle.isEmpty
        ? widget.entries
        : widget.entries
              .where(
                (e) => '${e.$2} ${e.$3} ${e.$4}'
                    .toLowerCase()
                    .replaceAll(' ', '')
                    .contains(needle),
              )
              .toList();
    return Scaffold(
      appBar: AppBar(
        title: TextField(
          controller: controller,
          autofocus: true,
          onChanged: (value) =>
              setState(() => query = value.trim().toLowerCase()),
          textInputAction: TextInputAction.search,
          decoration: InputDecoration(
            border: InputBorder.none,
            hintText: tr(
              context,
              'Search settings, e.g. font, backup',
              '搜尋設定，例：字體、備份、震動',
            ),
            suffixIcon: query.isEmpty
                ? null
                : IconButton(
                    tooltip: tr(context, 'Clear search', '清除搜尋'),
                    icon: const Icon(Icons.close),
                    onPressed: () {
                      controller.clear();
                      setState(() => query = '');
                    },
                  ),
          ),
        ),
      ),
      body: SafeArea(
        child: results.isEmpty
            ? EmptyState(
                icon: Icons.search_off_outlined,
                message: tr(
                  context,
                  'No settings match "$query". Try a shorter word.',
                  '找不到「$query」相關設定，換個短一點的詞試試。',
                ),
                action: TextButton(
                  onPressed: () {
                    controller.clear();
                    setState(() => query = '');
                  },
                  child: Text(tr(context, 'Clear search', '清除搜尋')),
                ),
              )
            : ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  _SettingsCard(
                    children: [
                      for (final e in results)
                        _SettingsRow(
                          icon: e.$1,
                          title: e.$2,
                          subtitle: e.$3,
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => Navigator.of(context).pop(e.$5),
                        ),
                    ],
                  ),
                ],
              ),
      ),
    );
  }
}

/// Flat grouped list (iOS Settings style): one plain surface, rows
/// separated by hairline dividers, no border or gradient.
class _SettingsCard extends StatelessWidget {
  const _SettingsCard({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Column(
          children: [
            for (final (index, child) in children.indexed) ...[
              if (index > 0)
                Divider(
                  height: 1,
                  indent: 52,
                  color: colors.outlineVariant.withValues(alpha: .6),
                ),
              child,
            ],
          ],
        ),
      ),
    );
  }
}

/// Settings row: icon, title, description, trailing control.
class _SettingsRow extends StatelessWidget {
  const _SettingsRow({
    required this.icon,
    required this.title,
    this.subtitle,
    this.trailing,
    this.onTap,
  });
  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      button: onTap != null,
      label: subtitle == null ? title : '$title, $subtitle',
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 52),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              children: [
                Icon(icon, size: 20, color: colors.onSurfaceVariant),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w500,
                          color: colors.onSurface,
                        ),
                      ),
                      if (subtitle != null) ...[
                        const SizedBox(height: 2),
                        Text(
                          subtitle!,
                          style: TextStyle(
                            fontSize: 13,
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (trailing != null)
                  IconTheme(
                    data: IconThemeData(
                      size: 20,
                      color: colors.onSurfaceVariant,
                    ),
                    child: trailing!,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// One selectable font, previewed in its own typeface. Flat row inside
/// the grouped list; selection is the lime label and a plain check.
class _FontOptionCard extends StatelessWidget {
  const _FontOptionCard({
    required this.font,
    required this.selected,
    required this.description,
    required this.onTap,
  });

  final ForgeFont font;
  final bool selected;
  final String description;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        font.label.toUpperCase(),
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.2,
                          color: selected
                              ? colors.primary
                              : colors.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          description,
                          style: TextStyle(
                            fontSize: 12.5,
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Today 今日訓練',
                    style: font
                        .previewStyle(fontSize: 22)
                        .copyWith(color: colors.onSurface),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '1087.6 / 2044 kcal · P 60.1 g',
                    style: font
                        .previewStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w500,
                        )
                        .copyWith(color: colors.onSurfaceVariant),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            if (selected)
              Icon(Icons.check, size: 22, color: colors.primary)
            else
              const SizedBox(width: 22),
          ],
        ),
      ),
    );
  }
}
