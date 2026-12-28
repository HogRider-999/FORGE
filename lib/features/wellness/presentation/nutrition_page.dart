import 'dart:async';

import '../meal_plan/meal_plan_section.dart';
import 'macro_display.dart';
import 'nutrition_week_summary.dart';
import 'phase_graph.dart';

import 'dart:convert';

import '../application/phase_plan.dart';
import '../data/weekly_plan.dart';

import 'package:flutter/foundation.dart'
    show kIsWeb, defaultTargetPlatform, TargetPlatform, compute;
import 'package:mobile_scanner/mobile_scanner.dart';

import '../foods/catalog.dart';
import '../foods/barcode_lookup.dart';
import '../foods/food_search.dart';
import '../foods/meal_time.dart';
import '../foods/label_ocr_scanner.dart';
import '../foods/recipe.dart';

import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../../core/forge_components.dart';
import '../../../core/skip_log.dart';
import '../../../infrastructure/forge_database.dart';

import 'package:flutter/services.dart' show HapticFeedback;

import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';

import '../foods/barcodes.dart';
import '../foods/smart_input.dart';
import '../foods/library.dart';
part 'quick_log.dart';
part 'scan_code.dart';
part 'label_review.dart';
part 'plan_editor.dart';

String _n(num v) =>
    v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1);

String _mealLabel(BuildContext context, String meal) =>
    tr(context, meal, switch (meal) {
      'Breakfast' => '早餐',
      'Lunch' => '午餐',
      'Dinner' => '晚餐',
      'Snack' => '點心',
      'Pre-workout' => '訓練前',
      'Post-workout' => '訓練後',
      _ => meal,
    });

/// Macro accent colors (protein / carbs / fat), brightness-aware: the
/// pale dark-theme tints wash out on a light surface, so light theme
/// uses deep versions of the same hues (all ≥4.5:1 on white; the dark
/// tints are ≥7:1 on the dark panel). One palette for the nutrition
/// hero and the Today card, so a macro keeps its color everywhere.
Color _macroColor(BuildContext context, int index) {
  final dark = Theme.of(context).brightness == Brightness.dark;
  return switch ((index, dark)) {
    (0, true) => const Color(0xffb2ee61),
    (0, false) => const Color(0xff4d7c0f),
    (1, true) => const Color(0xffe1b56b),
    (1, false) => const Color(0xffb45309),
    (_, true) => const Color(0xffa8baf9),
    _ => const Color(0xff4053c9),
  };
}

/// Protein / carbs / fat against their targets: eaten and target on
/// one line (`120 / 160 g`), then the one number that matters next —
/// how much is left, or that the goal is reached. Protein past its
/// target is a goal met, not an error; carbs/fat past theirs is over.
/// Three columns when there is room; stacked rows at narrow widths or
/// large text scales, where columns would crush the numbers.
class _MacroBreakdown extends StatelessWidget {
  const _MacroBreakdown({required this.total, required this.target});
  final NutritionTargets total;
  final NutritionTargets? target;

  @override
  Widget build(BuildContext context) {
    final macros = [
      (tr(context, 'Protein', '蛋白質'), total.protein, target?.protein, true),
      (tr(context, 'Carbs', '碳水'), total.carbs, target?.carbs, false),
      (tr(context, 'Fat', '脂肪'), total.fat, target?.fat, false),
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        final textScale = MediaQuery.textScalerOf(context).scale(10) / 10;
        if (constraints.maxWidth < 300 || textScale > 1.3) {
          return Column(
            children: [
              for (final (i, m) in macros.indexed) ...[
                if (i > 0) const SizedBox(height: 10),
                _MacroRow(
                  label: m.$1,
                  value: m.$2,
                  target: m.$3,
                  protein: m.$4,
                  color: _macroColor(context, i),
                ),
              ],
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final (i, m) in macros.indexed) ...[
              if (i > 0) const SizedBox(width: 16),
              Expanded(
                child: _MacroColumn(
                  label: m.$1,
                  value: m.$2,
                  target: m.$3,
                  protein: m.$4,
                  color: _macroColor(context, i),
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}

/// Shared reading of one macro: status text/color and percent of
/// target. [status] is empty when there is no usable target.
({String status, Color? statusColor, bool statusBold, int? percent})
_macroReading(
  BuildContext context, {
  required double value,
  required double? target,
  required bool protein,
}) {
  if (target == null || target <= 0) {
    return (status: '', statusColor: null, statusBold: false, percent: null);
  }
  final c = Theme.of(context).colorScheme;
  final percent = (value / target * 100).round();
  final diff = target - value;
  if (diff > 0) {
    return (
      status: tr(context, '${_n(diff)} g to go', '還差 ${_n(diff)} g'),
      statusColor: null,
      statusBold: false,
      percent: percent,
    );
  }
  if (protein || diff == 0) {
    return (
      status: tr(context, 'Goal reached ✓', '達標 ✓'),
      statusColor: c.primary,
      statusBold: true,
      percent: percent,
    );
  }
  return (
    status: tr(context, '${_n(-diff)} g over', '超出 ${_n(-diff)} g'),
    statusColor: c.error,
    statusBold: true,
    percent: percent,
  );
}

Widget _macroBar(
  BuildContext context, {
  required double value,
  required double? target,
  required bool protein,
  required Color color,
}) {
  final c = Theme.of(context).colorScheme;
  final over = target != null && value > target && !protein;
  return LinearProgressIndicator(
    value: target == null || target <= 0
        ? 0
        : (value / target).clamp(0.0, 1.0).toDouble(),
    minHeight: 5,
    color: over ? c.error : color,
    backgroundColor: c.outlineVariant.withValues(alpha: .55),
    borderRadius: BorderRadius.circular(3),
  );
}

/// `120` large, `/ 160 g` quiet — eaten and target read as one number.
Widget _macroValue(
  BuildContext context, {
  required double value,
  required double? target,
  required double fontSize,
}) {
  final theme = Theme.of(context);
  return FittedBox(
    fit: BoxFit.scaleDown,
    alignment: Alignment.centerLeft,
    child: Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: _n(value),
            style: TextStyle(
              fontSize: fontSize,
              fontWeight: FontWeight.w700,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          TextSpan(
            text: target == null ? ' g' : ' / ${_n(target)} g',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
      maxLines: 1,
    ),
  );
}

String _macroSemantics(
  String label,
  double value,
  double? target,
  String status,
) =>
    '$label ${_n(value)}${target == null ? '' : ' / ${_n(target)}'} g'
    '${status.isEmpty ? '' : ' · $status'}';

class _MacroColumn extends StatelessWidget {
  const _MacroColumn({
    required this.label,
    required this.value,
    required this.target,
    required this.protein,
    required this.color,
  });
  final String label;
  final double value;
  final double? target;
  final bool protein;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context), c = theme.colorScheme;
    final reading = _macroReading(
      context,
      value: value,
      target: target,
      protein: protein,
    );
    return Semantics(
      container: true,
      excludeSemantics: true,
      label: _macroSemantics(label, value, target, reading.status),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.circle, size: 7, color: color),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall,
                ),
              ),
              if (reading.percent != null)
                Text(
                  '${reading.percent}%',
                  maxLines: 1,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: c.onSurfaceVariant,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
            ],
          ),
          const SizedBox(height: 3),
          _macroValue(context, value: value, target: target, fontSize: 20),
          if (reading.status.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(
              reading.status,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                color: reading.statusColor,
                fontWeight: reading.statusBold ? FontWeight.w700 : null,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
          const SizedBox(height: 8),
          _macroBar(
            context,
            value: value,
            target: target,
            protein: protein,
            color: color,
          ),
        ],
      ),
    );
  }
}

class _MacroRow extends StatelessWidget {
  const _MacroRow({
    required this.label,
    required this.value,
    required this.target,
    required this.protein,
    required this.color,
  });
  final String label;
  final double value;
  final double? target;
  final bool protein;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final reading = _macroReading(
      context,
      value: value,
      target: target,
      protein: protein,
    );
    return Semantics(
      container: true,
      excludeSemantics: true,
      label: _macroSemantics(label, value, target, reading.status),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.circle, size: 7, color: color),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium,
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: _macroValue(
                  context,
                  value: value,
                  target: target,
                  fontSize: 17,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: _macroBar(
                  context,
                  value: value,
                  target: target,
                  protein: protein,
                  color: color,
                ),
              ),
              if (reading.status.isNotEmpty) ...[
                const SizedBox(width: 10),
                // Cap and shrink rather than overflow or ellipsize:
                // at large text scales the status stays whole and
                // the bar keeps a usable width.
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 170),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: Text(
                      reading.percent == null
                          ? reading.status
                          : '${reading.status} · ${reading.percent}%',
                      maxLines: 1,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: reading.statusColor,
                        fontWeight: reading.statusBold ? FontWeight.w700 : null,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

/// Macro section honoring the user's display preference: the shared
/// donut chart, or the original progress bars. Used by the Nutrition
/// hero and [NutritionCard] so Today and Nutrition read the same way.
Widget _macroSection({
  required NutritionTargets total,
  required NutritionTargets? target,
  required NutritionDisplay display,
}) => display == NutritionDisplay.donut
    ? MacroDisplay(total: total, target: target, display: display)
    : _MacroBreakdown(total: total, target: target);

class NutritionCard extends StatelessWidget {
  const NutritionCard({
    super.key,
    required this.total,
    this.targets,
    required this.onWizard,
    required this.onManual,
    this.onRecent,
    this.display = NutritionDisplay.bars,
  });
  final NutritionTargets total;
  final NutritionTargets? targets;
  final VoidCallback onWizard, onManual;
  final VoidCallback? onRecent;

  /// Bars or donut, from the `nutrition_display` preference
  /// (`nutritionDisplayOf(db)`); defaults to bars.
  final NutritionDisplay display;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context), c = theme.colorScheme;
    final target = targets;
    final remaining = target == null ? null : target.kcal - total.kcal;
    return ForgePanel(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  tr(context, 'Nutrition', '營養'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleMedium,
                ),
              ),
              Flexible(
                child: TextButton.icon(
                  style: TextButton.styleFrom(minimumSize: const Size(0, 44)),
                  onPressed: onWizard,
                  icon: const Icon(Icons.auto_awesome, size: 17),
                  label: Text(
                    tr(context, 'TDEE estimate', '估算每日消耗'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Semantics(
                container: true,
                excludeSemantics: true,
                label: target == null
                    ? '${_n(total.kcal)} kcal'
                    : '${_n(total.kcal)} / ${_n(target.kcal)} kcal',
                child: SizedBox(
                  width: 96,
                  height: 96,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      SizedBox.expand(
                        child: CircularProgressIndicator(
                          value: target == null || target.kcal <= 0
                              ? 0
                              : (total.kcal / target.kcal)
                                    .clamp(0.0, 1.0)
                                    .toDouble(),
                          strokeWidth: 7,
                          strokeCap: StrokeCap.round,
                          color: remaining != null && remaining < 0
                              ? c.error
                              : c.primary,
                          backgroundColor: c.outlineVariant.withValues(
                            alpha: .55,
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.all(14),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                _n(total.kcal),
                                style: theme.textTheme.titleLarge?.copyWith(
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                              Text('kcal', style: theme.textTheme.bodySmall),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tr(context, 'DAILY TARGET', '每日目標'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      target == null ? '—' : '${_n(target.kcal)} kcal',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      remaining == null
                          ? tr(context, 'Set your target', '設定目標')
                          : remaining >= 0
                          ? '${_n(remaining)} ${tr(context, 'kcal left today', 'kcal 今日剩餘')}'
                          : '${_n(-remaining)} ${tr(context, 'kcal over today', 'kcal 今日超出')}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        color: remaining != null && remaining < 0
                            ? c.error
                            : c.primary,
                        fontWeight: FontWeight.w700,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          _macroSection(total: total, target: target, display: display),
          const SizedBox(height: 12),
          Row(
            children: [
              if (onRecent != null) ...[
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 48),
                    ),
                    onPressed: onRecent,
                    icon: const Icon(Icons.history, size: 18),
                    label: Text(tr(context, 'Recent', '最近')),
                  ),
                ),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 48),
                  ),
                  onPressed: onManual,
                  icon: const Icon(Icons.add_circle_outline, size: 18),
                  label: Text(tr(context, 'Manual', '手動新增')),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class NutritionPage extends StatefulWidget {
  const NutritionPage({
    super.key,
    required this.database,
    this.initialAction,
    this.catalogLoader,
  });
  final String? initialAction;
  final ForgeDatabase database;

  /// Test seam: defaults to [FoodCatalog.open] (platform catalog DB,
  /// unavailable in widget tests).
  final Future<FoodCatalog> Function(ForgeDatabase)? catalogLoader;
  @override
  State<NutritionPage> createState() => _NutritionPageState();
}

class _NutritionPageState extends State<NutritionPage>
    with WidgetsBindingObserver {
  Timer? midnight;
  String lastToday = dayKey(DateTime.now());
  void refreshDay() {
    midnight?.cancel();
    final now = DateTime.now();
    if (day == lastToday && lastToday != dayKey(now)) {
      setState(() => date = now);
    }
    lastToday = dayKey(now);
    midnight = Timer(
      DateTime(now.year, now.month, now.day + 1).difference(now),
      refreshDay,
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      refreshDay();
    }
  }

  @override
  void dispose() {
    midnight?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  late final WellnessRepository repo = WellnessRepository(widget.database);
  Future<FoodCatalog> openCatalog() =>
      widget.catalogLoader?.call(widget.database) ??
      FoodCatalog.open(widget.database);
  DateTime date = DateTime.now();
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    refreshDay();
    if (widget.initialAction != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (widget.initialAction == 'wizard') _targets(wizard: true);
        if (widget.initialAction == 'manual') _edit();
        if (widget.initialAction == 'recent') _recent();
      });
    }
  }

  String get day => WellnessRepository.dateKey(date);

  /// Meal preselected by time of day when logging today; other days
  /// keep the plain breakfast default (the clock says nothing about
  /// a past/future day).
  bool get isToday => day == WellnessRepository.dateKey(DateTime.now());
  String get autoMeal => isToday ? mealForTime(DateTime.now()) : 'Breakfast';

  /// Meal a repeated entry lands in: today's slot, or the original
  /// meal when browsing another day.
  String repeatMeal(FoodEntry food) =>
      isToday ? mealForTime(DateTime.now()) : food.meal;
  Future<void> _edit([FoodEntry? existing]) async {
    final result = await showDialog<FoodEntry>(
      context: context,
      builder: (_) => _FoodDialog(day: day, existing: existing),
    );
    if (!mounted || result == null) return;
    // 原地編輯改名時把食品庫裡的手動食品一起搬到新名；新增則直接同步。
    _saveManual(result, previousName: existing?.name);
    if (existing == null && mounted) undoEntry(result);
  }

  Future<void> _recent() async {
    final entries = repo.recentFoods();
    final picked = await showDialog<(FoodEntry, bool)>(
      context: context,
      builder: (_) => _RecentFoodDialog(entries: entries),
    );
    if (!mounted || picked == null) return;
    final (chosen, quick) = picked;
    // + logs it as-is right away; tapping the row still opens the
    // copy dialog for adjusting first.
    if (quick) return repeatFood(chosen, false);
    final copy = FoodEntry(
      id: const Uuid().v4(),
      day: day,
      meal: repeatMeal(chosen),
      name: chosen.name,
      kcal: chosen.kcal,
      protein: chosen.protein,
      carbs: chosen.carbs,
      fat: chosen.fat,
    );
    final result = await showDialog<FoodEntry>(
      context: context,
      builder: (_) => _FoodDialog(day: day, existing: copy, isCopy: true),
    );
    // 複製最近紀錄也同步：舊的手動食物（同步功能之前建的）藉此補進
    // 食品庫；食品庫來的「· 150 g」紀錄 saveManual 會自動跳過。
    if (mounted && result != null) _saveManual(result);
  }

  Future<void> _mealTemplates() async {
    final action = await menu(t('Meal templates', '餐點範本'), [
      t('Save a meal from this day', '儲存這一天的餐點'),
      t('Add a saved template', '加入已儲存範本'),
      t('Delete a template', '刪除範本'),
      t('Edit saved meal', '編輯範本'),
      t('Duplicate meal', '複製範本'),
    ]);
    if (!mounted || action == null) return;
    if (action == 0) {
      final foods = repo.foods(day);
      if (foods.isEmpty) {
        message(t('Log a meal before saving a template.', '請先記錄餐點再儲存範本。'));
        return;
      }
      final meal = await showDialog<String>(
        context: context,
        builder: (ctx) => SimpleDialog(
          title: Text(tr(ctx, 'Choose a meal', '選擇餐點')),
          children: [
            for (final m in WellnessRepository.meals)
              if (foods.any((f) => f.meal == m))
                SimpleDialogOption(
                  onPressed: () => Navigator.pop(ctx, m),
                  child: Text(_mealLabel(ctx, m)),
                ),
          ],
        ),
      );
      if (!mounted || meal == null) return;
      var name = '';
      final accepted = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(tr(ctx, 'Name this template', '為範本命名')),
          content: TextField(onChanged: (v) => name = v, autofocus: true),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(tr(ctx, 'Cancel', '取消')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(tr(ctx, 'Save', '儲存')),
            ),
          ],
        ),
      );
      if (!mounted || accepted != true || name.trim().isEmpty) return;
      _save(
        () => repo.saveMealTemplate(
          MealTemplate(
            id: const Uuid().v4(),
            name: name.trim(),
            foods: foods.where((f) => f.meal == meal).toList(),
          ),
        ),
      );
    } else {
      final templates = repo.mealTemplates;
      if (templates.isEmpty) {
        message(t('No meal templates yet.', '尚無餐點範本。'));
        return;
      }
      final template = await showDialog<MealTemplate>(
        context: context,
        builder: (ctx) => SimpleDialog(
          title: Text(tr(ctx, 'Choose a template', '選擇範本')),
          children: [
            for (final item in templates)
              SimpleDialogOption(
                onPressed: () => Navigator.pop(ctx, item),
                child: Text(item.name),
              ),
          ],
        ),
      );
      if (!mounted || template == null) return;
      if (action >= 3) return editSaved(template, action == 4);
      if (action == 2) {
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(tr(ctx, 'Delete template?', '刪除範本？')),
            content: Text(template.name),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text(tr(ctx, 'Cancel', '取消')),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: Text(tr(ctx, 'Delete', '刪除')),
              ),
            ],
          ),
        );
        if (mounted && confirmed == true) {
          _save(() => repo.deleteMealTemplate(template.id));
        }
        return;
      }
      final meal = await showDialog<String>(
        context: context,
        builder: (ctx) => SimpleDialog(
          title: Text(tr(ctx, 'Add to meal', '加入餐點')),
          children: [
            for (final m in WellnessRepository.meals)
              SimpleDialogOption(
                onPressed: () => Navigator.pop(ctx, m),
                child: Text(_mealLabel(ctx, m)),
              ),
          ],
        ),
      );
      if (!mounted || meal == null) return;
      _save(() => repo.applyMealTemplate(template, day, meal));
    }
  }

  Future<void> _copyDay() async {
    final from = await showDatePicker(
      context: context,
      initialDate: date.subtract(const Duration(days: 1)),
      firstDate: DateTime(date.year - 10),
      lastDate: DateTime(date.year + 1),
    );
    if (!mounted || from == null) return;
    final source = WellnessRepository.dateKey(from);
    if (source == day) return;
    final entries = repo.foods(source);
    if (entries.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            tr(context, 'No foods on the selected date.', '選擇的日期沒有食品紀錄。'),
          ),
        ),
      );
      return;
    }
    final meal = await showDialog<String>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: Text(tr(ctx, 'Copy which meals?', '複製哪些餐點？')),
        children: [
          SimpleDialogOption(
            onPressed: () => Navigator.pop(ctx, 'all'),
            child: Text('${tr(ctx, 'All meals', '全部餐點')} · ${entries.length}'),
          ),
          for (final m in WellnessRepository.meals)
            if (entries.any((f) => f.meal == m))
              SimpleDialogOption(
                onPressed: () => Navigator.pop(ctx, m),
                child: Text(
                  '${_mealLabel(ctx, m)} · ${entries.where((f) => f.meal == m).length}',
                ),
              ),
        ],
      ),
    );
    if (!mounted || meal == null) return;
    final count = entries.where((f) => meal == 'all' || meal == f.meal).length;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr(ctx, 'Add copied food entries?', '新增複製的食品紀錄？')),
        content: Text(
          '$source → $day · $count ${tr(ctx, count == 1 ? 'entry; existing entries will remain.' : 'entries; existing entries will remain.', '筆；保留原有紀錄。')}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(tr(ctx, 'Cancel', '取消')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(tr(ctx, 'Copy', '複製')),
          ),
        ],
      ),
    );
    if (mounted && confirm == true) {
      var copied = 0;
      _save(
        () => copied = repo.copyDay(
          source,
          day,
          meal: meal == 'all' ? null : meal,
        ),
      );
      if (copied > 0) {
        message(
          t(
            'Copied $copied ${copied == 1 ? 'entry' : 'entries'}.',
            '已複製 $copied 筆紀錄。',
          ),
        );
      }
    }
  }

  /// 一鍵複製前一天（相對目前顯示日期）的全部餐點到這一天：
  /// 保留餐別與份量、新 id，確認對話框先顯示筆數，完成後 snackbar 回報。
  /// 昨天沒紀錄就直接提示，不開對話框。
  Future<void> _copyYesterday() async {
    final source = WellnessRepository.dateKey(
      DateTime(date.year, date.month, date.day - 1),
    );
    final entries = repo.foods(source);
    if (entries.isEmpty) {
      message(t('No foods logged yesterday.', '昨天沒有食品紀錄。'));
      return;
    }
    final count = entries.length;
    final kcal = entries.fold<double>(0, (sum, f) => sum + f.kcal);
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr(ctx, 'Copy yesterday?', '複製昨天餐點？')),
        content: Text(
          tr(
            ctx,
            'Copy $count ${count == 1 ? 'entry' : 'entries'} '
                '(${_n(kcal)} kcal) from $source to $day? '
                'Existing entries will remain.',
            '將 $source 的 $count 筆紀錄（${_n(kcal)} kcal）'
                '複製到 $day？原有紀錄會保留。',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(tr(ctx, 'Cancel', '取消')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(tr(ctx, 'Copy', '複製')),
          ),
        ],
      ),
    );
    if (!mounted || confirm != true) return;
    var copied = 0;
    _save(() => copied = repo.copyDay(source, day));
    if (copied > 0) {
      message(
        t(
          'Copied $copied ${copied == 1 ? 'entry' : 'entries'} from yesterday.',
          '已複製昨天 $copied 筆紀錄。',
        ),
      );
    }
  }

  bool _save(VoidCallback action) {
    try {
      action();
      setState(() {});
      return true;
    } catch (_) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            tr(context, 'Could not save. Check the values.', '無法儲存，請檢查數值。'),
          ),
        ),
      );
      return false;
    }
  }

  /// 手動當日食物存檔後同步進食品庫，之後搜尋頁找得到、可重用，
  /// 不必只靠最近/快速紀錄。同步失敗不影響已存好的當日紀錄，
  /// 只另外提示，不會讓使用者以為整筆沒存到而重複新增。
  void _saveManual(FoodEntry entry, {String? previousName}) {
    if (_save(() => repo.saveFood(entry))) {
      _syncManualFood(entry, previousName: previousName);
    }
  }

  void _syncManualFood(FoodEntry entry, {String? previousName}) {
    try {
      final library = FoodLibrary.decode(
        widget.database.preference(FoodLibrary.key),
      );
      final saved = library.saveManual(
        name: entry.name,
        kcal: entry.kcal,
        protein: entry.protein,
        carbs: entry.carbs,
        fat: entry.fat,
        previousName: previousName,
      );
      if (saved == null) return;
      final raw = jsonEncode(library.items);
      FoodLibrary.decode(raw);
      widget.database.setPreference(FoodLibrary.key, raw);
      if (mounted) setState(() {});
    } catch (_) {
      message(t('Saved. Library update failed.', '已儲存，食品庫更新失敗。'));
    }
  }

  Future<void> _targets({bool wizard = false}) async {
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => PlanEditor(repo: repo, day: date, estimate: wizard),
      ),
    );
    if (mounted) {
      setState(() {});
    }
  }

  Future<void> _delete(FoodEntry food) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr(ctx, 'Delete food?', '刪除食品？')),
        content: Text(food.name),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(tr(ctx, 'Cancel', '取消')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(tr(ctx, 'Delete', '刪除')),
          ),
        ],
      ),
    );
    if (mounted && ok == true) _save(() => repo.deleteFood(food.id));
  }

  /// Swipe-to-delete: removes immediately (no confirm dialog) and offers
  /// Undo, which re-saves the exact entry via [WellnessRepository.saveFood]
  /// (upsert by id). The restored entry lands at the end of its meal,
  /// since foods are ordered by rowid and the re-insert gets a new one.
  void _swipeDelete(FoodEntry food) {
    _save(() => repo.deleteFood(food.id));
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          persist: false,
          duration: const Duration(seconds: 4),
          content: Text(
            t('Deleted ${food.name}', '已刪除 ${food.name}'),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          action: SnackBarAction(
            label: t('Undo', '復原'),
            onPressed: () {
              if (mounted) _save(() => repo.saveFood(food));
            },
          ),
        ),
      );
  }

  final expandedMeals = <String>{};
  bool busy = false;
  String t(String en, String zh) => tr(context, en, zh);
  void message(String text) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
    }
  }

  Future<void> guard(Future<void> Function() job) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await job();
    } catch (e) {
      if (mounted) {
        message(
          t(
            'Could not finish. Check connection, permissions or input.',
            '操作未完成，請檢查連線、權限或輸入資料。',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  /// Bottom sheet with a scrollable body and an optional [footer]
  /// pinned below it, so the main action (Save / Log) stays visible
  /// above the keyboard instead of scrolling away under it. The
  /// keyboard inset is applied exactly once, as bottom padding.
  Future<T?> panel<T>(
    String title,
    Widget Function(BuildContext, StateSetter) body, {
    Widget Function(BuildContext, StateSetter)? footer,
  }) {
    return showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (c) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(c).bottom),
        child: SafeArea(
          top: false,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight:
                  (MediaQuery.sizeOf(c).height -
                      MediaQuery.viewInsetsOf(c).bottom) *
                  .94,
            ),
            child: StatefulBuilder(
              builder: (c, update) => Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 0, 18, 0),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(c).textTheme.titleLarge,
                          ),
                        ),
                        IconButton(
                          tooltip: tr(c, 'Close', '關閉'),
                          constraints: const BoxConstraints(
                            minWidth: 44,
                            minHeight: 44,
                          ),
                          onPressed: () => Navigator.pop(c),
                          icon: const Icon(Icons.close),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  Flexible(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(18, 0, 18, 20),
                      child: body(c, update),
                    ),
                  ),
                  if (footer != null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(18, 8, 18, 16),
                      child: footer(c, update),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<int?> menu(String title, List<String> items) => panel<int>(
    title,
    (c, _) => Column(
      children: [
        for (final (i, label) in items.indexed)
          ListTile(
            minTileHeight: 52,
            contentPadding: EdgeInsets.zero,
            title: Text(label, maxLines: 2, overflow: TextOverflow.ellipsis),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.pop(c, i),
          ),
      ],
    ),
  );
  Widget field(
    String label,
    String value,
    ValueChanged<String> change, {
    bool number = true,
    Key? key,
    String? hint,
    String? helper,
    String? suffix,
    bool autofocus = false,
    TextInputAction action = TextInputAction.next,
  }) => Padding(
    key: key,
    padding: const EdgeInsets.only(bottom: 12),
    child: _PanelField(
      label: label,
      value: value,
      onChanged: change,
      number: number,
      hint: hint,
      helper: helper,
      suffix: suffix,
      autofocus: autofocus,
      action: action,
    ),
  );
  double? valid(String raw) {
    final x = double.tryParse(raw.trim().replaceAll(',', '.'));
    return x != null && x.isFinite && x >= 0 && x <= 100000 ? x : null;
  }

  String nutrient(String k) => t(
    const {
          'kcal': 'Calories',
          'protein': 'Protein',
          'carbs': 'Carbs',
          'fat': 'Fat',
          'fiber': 'Fiber',
          'sugar': 'Sugar',
          'saturatedFat': 'Saturated fat',
          'transFat': 'Trans fat',
          'sodiumMg': 'Sodium',
        }[k] ??
        k,
    const {
          'kcal': '熱量',
          'protein': '蛋白質',
          'carbs': '碳水',
          'fat': '脂肪',
          'fiber': '膳食纖維',
          'sugar': '糖',
          'saturatedFat': '飽和脂肪',
          'transFat': '反式脂肪',
          'sodiumMg': '鈉',
        }[k] ??
        k,
  );
  String source(FoodSource s) => switch (s) {
    FoodSource.taiwanFda => t('Taiwan FDA', '食藥署'),
    FoodSource.barcode => t('Barcode', '條碼'),
    FoodSource.labelOcr => t('OCR', '標示辨識'),
    FoodSource.custom => t('Custom', '自訂'),
  };
  Future<ForgeFood?> pick(
    FoodCatalog db, {
    bool favoritesOnly = false,
    String initialQuery = '',
    String? quickAddMeal,
  }) async {
    // 手動/複製的紀錄不會更新食品庫的 lastUsedAt，用最近紀錄的名稱補上，
    // 讓它們在搜尋裡也排前面。紀錄名稱可能是「雞胸肉 · 150 g」，去掉份量後綴。
    final loggedAt = <String, DateTime>{};
    for (final entry in repo.recentFoods()) {
      final base =
          RegExp(r'^(.+) · [0-9.]+ (g|ml)$').firstMatch(entry.name)?.group(1) ??
          entry.name;
      loggedAt.putIfAbsent(
        base.trim().toLowerCase(),
        () => DateTime.parse(entry.day),
      );
    }
    List<ForgeFood> annotate(List<ForgeFood> all) => [
      for (final f in all)
        if (f.lastUsedAt == null &&
            loggedAt.containsKey(f.name.trim().toLowerCase()))
          f.copyWith(lastUsedAt: loggedAt[f.name.trim().toLowerCase()])
        else
          f,
    ];
    var foods = annotate(db.all());
    var library = db.library;
    // 帶入開啟 sheet 前已輸入的文字，不要讓使用者重打。
    String query = initialQuery;
    final queryController = TextEditingController(text: initialQuery);
    FoodSource? filter;
    final result = await panel<ForgeFood>(t('Search food', '搜尋食物'), (
      c,
      update,
    ) {
      final list = foods
          .where(
            (f) =>
                (!favoritesOnly || library.starred(f)) &&
                (filter == null || f.source == filter),
          )
          .toList();
      // 空查詢先列最近記錄過的食品，不用打字就能點到最近吃的。
      final hits =
          (query.trim().isEmpty
                  ? FoodSearch.recentFirst(list).take(30)
                  : FoodSearch.search(list, query).map((h) => h.food).take(50))
              .toList();
      final hasRecent = hits.any((f) => f.lastUsedAt != null);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: queryController,
            autofocus: true,
            textInputAction: TextInputAction.search,
            onSubmitted: (_) => FocusScope.of(c).unfocus(),
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search),
              hintText: t('Name, brand or alias', '名稱、品牌或俗名'),
              suffixIcon: query.isEmpty
                  ? null
                  : IconButton(
                      tooltip: t('Clear search', '清除搜尋'),
                      constraints: const BoxConstraints(
                        minWidth: 44,
                        minHeight: 44,
                      ),
                      icon: const Icon(Icons.close),
                      onPressed: () => update(() {
                        query = '';
                        queryController.clear();
                      }),
                    ),
            ),
            onChanged: (v) => update(() => query = v),
          ),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final f in <FoodSource?>[null, ...FoodSource.values])
                  Padding(
                    padding: const EdgeInsets.only(right: 5),
                    child: ChoiceChip(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 8,
                      ),
                      label: Text(f == null ? t('All', '全部') : source(f)),
                      selected: filter == f,
                      onSelected: (_) => update(() => filter = f),
                    ),
                  ),
              ],
            ),
          ),
          // 還沒輸入就不要顯示 No matches；有最近記錄就標「最近」，否則給提示。
          const SizedBox(height: 10),
          if (query.trim().isEmpty && hasRecent)
            Text(t('Recent', '最近'), style: Theme.of(c).textTheme.titleSmall)
          else if (query.trim().isEmpty && favoritesOnly && hits.isEmpty)
            Text(
              t(
                'No favorites yet. Tap ☆ on any food to pin it here.',
                '還沒有收藏。在食品上點星號就會出現在這裡。',
              ),
              style: Theme.of(c).textTheme.bodyMedium,
            )
          else if (query.trim().isEmpty)
            Text(
              t(
                'Search by name — try chicken, egg or 豆漿.',
                '輸入名稱搜尋，例如雞胸肉、雞蛋或豆漿。',
              ),
              style: Theme.of(c).textTheme.bodyMedium,
            )
          else if (hits.isEmpty)
            Text(
              kIsWeb
                  ? t('No matches for “$query”.', '查無「$query」。')
                  : t(
                      'No matches for “$query”. Create it, or import Taiwan FDA data from the tools menu.',
                      '查無「$query」。可直接新增，或從工具選單匯入食藥署資料。',
                    ),
              style: Theme.of(c).textTheme.bodyMedium,
            ),
          Align(
            alignment: Alignment.centerLeft,
            child: hits.isEmpty && query.trim().isNotEmpty
                ? FilledButton.tonalIcon(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 48),
                    ),
                    onPressed: () async {
                      final f = await review(db);
                      if (c.mounted && f != null) Navigator.pop(c, f);
                    },
                    icon: const Icon(Icons.add),
                    label: Text(t('Create food', '新增食品')),
                  )
                : TextButton.icon(
                    style: TextButton.styleFrom(minimumSize: const Size(0, 48)),
                    onPressed: () async {
                      final f = await review(db);
                      if (c.mounted && f != null) Navigator.pop(c, f);
                    },
                    icon: const Icon(Icons.add),
                    label: Text(t('Create food', '新增食品')),
                  ),
          ),
          for (final f in hits)
            ListTile(
              minTileHeight: 58,
              contentPadding: EdgeInsets.zero,
              title: Text(f.name, maxLines: 2, overflow: TextOverflow.ellipsis),
              subtitle: Text(
                // With one-tap add, show exactly what + will log:
                // the remembered amount and its kcal.
                quickAddMeal != null && f.hasCore
                    ? '${_n(library.amount(f))} ${f.unit} · '
                          '${_n(f.nutrientsForGrams(library.amount(f))['kcal']!)} kcal · '
                          '${_mealLabel(c, quickAddMeal)}'
                    : '${f.lastUsedAt == null ? '' : '${t('Recent', '最近')} · '}'
                          '${source(f.source)} · ${f.kcal100g == null ? "—" : _n(f.kcal100g!)} kcal / 100 ${f.unit}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              leading: IconButton(
                tooltip: library.starred(f)
                    ? t('Remove favorite', '取消收藏')
                    : t('Favorite', '收藏'),
                constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                icon: Icon(
                  library.starred(f) ? Icons.star : Icons.star_border,
                  color: library.starred(f)
                      ? Theme.of(c).colorScheme.primary
                      : null,
                ),
                onPressed: () {
                  db.save(f, favorite: !library.starred(f));
                  update(() => library = db.library);
                  if (mounted) setState(() {});
                },
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (quickAddMeal != null && f.hasCore)
                    IconButton(
                      tooltip: t('Quick add', '快速加入'),
                      constraints: const BoxConstraints(
                        minWidth: 44,
                        minHeight: 44,
                      ),
                      icon: Icon(
                        Icons.add_circle,
                        color: Theme.of(c).colorScheme.primary,
                        size: 26,
                      ),
                      onPressed: () {
                        final amount = library.amount(f);
                        final entry = portion(f, amount, quickAddMeal);
                        if (_save(() {
                          repo.saveFood(entry);
                          db.save(f, portion: amount);
                        })) {
                          Navigator.pop(c);
                          undoEntry(entry);
                        }
                      },
                    ),
                  PopupMenuButton<String>(
                    tooltip: t('More', '更多'),
                    constraints: const BoxConstraints(
                      minWidth: 44,
                      minHeight: 44,
                    ),
                    itemBuilder: (_) => [
                      PopupMenuItem(
                        value: 'edit',
                        child: Text(t('Edit', '編輯')),
                      ),
                      if (f.source != FoodSource.taiwanFda)
                        PopupMenuItem(
                          value: 'delete',
                          child: Text(t('Delete', '刪除')),
                        ),
                    ],
                    onSelected: (action) async {
                      if (action == 'edit') {
                        await review(db, initial: f);
                      } else {
                        final answer = await menu(
                          t(
                            'Remove from library? Logs stay unchanged.',
                            '刪除食品？歷史紀錄不變。',
                          ),
                          [t('Cancel', '取消'), t('Delete', '刪除')],
                        );
                        if (answer == 1) db.remove(f);
                      }
                      if (c.mounted) {
                        update(() {
                          foods = annotate(db.all());
                          library = db.library;
                        });
                      }
                      if (mounted) setState(() {});
                    },
                  ),
                ],
              ),
              onTap: () async {
                final chosen = f.hasCore ? f : await review(db, initial: f);
                if (c.mounted && chosen != null) Navigator.pop(c, chosen);
              },
            ),
        ],
      );
    });
    // The sheet's exit animation still builds the search field after
    // the future completes; disposing now throws in debug and can
    // glitch the closing sheet.
    Future<void>.delayed(
      const Duration(milliseconds: 500),
      queryController.dispose,
    );
    return result;
  }

  Future<ForgeFood?> review(
    FoodCatalog db, {
    ForgeFood? initial,
    LabelScanResult? scan,
    String? code,
  }) async {
    String name = initial?.name ?? '', error = '';
    const keys = ForgeRecipe.nutrientKeys;
    var barcode = code ?? initial?.barcode ?? '';
    var unit = scan?.parsed.unit ?? initial?.unit ?? 'g';
    var perServing = scan?.parsed.perServing ?? false;
    var pack =
        (scan?.parsed.servingsPerPack ?? initial?.packServings)?.toString() ??
        '';
    final values = scan?.parsed.values ?? initial?.nutrientsForGrams(100);
    String fmt(double? v) =>
        v == null ? '' : (v == v.roundToDouble() ? '${v.toInt()}' : '$v');
    final raw = [for (final k in keys) fmt(values?[k])];
    // A brand-new manual food starts at a plain 100 g serving; the
    // quick chips below cover a bowl of rice and friends.
    var serving =
        fmt(scan?.parsed.servingGrams ?? initial?.servingGrams).isEmpty &&
            scan == null &&
            initial == null
        ? '100'
        : fmt(scan?.parsed.servingGrams ?? initial?.servingGrams);
    var servingRevision = 0;
    var showMore = scan != null;

    String unitOf(int i) => i == 0
        ? 'kcal'
        : keys[i] == 'sodiumMg'
        ? 'mg'
        : 'g';

    void save(BuildContext c, StateSetter update) {
      final owner = db.library.byCode(barcode);
      if (barcode.isNotEmpty &&
          (!validBarcode(barcode) ||
              owner != null && owner.dedupeKey != initial?.dedupeKey)) {
        update(
          () => error = t(
            'That barcode is invalid or already used by another food.',
            '條碼無效，或已經綁在其他食物上了。',
          ),
        );
        return;
      }
      final size = valid(serving) ?? 0;
      if (perServing && size <= 0 ||
          pack.isNotEmpty && (valid(pack) ?? 0) <= 0) {
        update(
          () => error = t(
            'Check the serving size and servings per pack.',
            '請檢查一份幾克和每包份數。',
          ),
        );
        return;
      }
      final n = raw.map((s) {
        final v = valid(s);
        return perServing && v != null ? v * 100 / size : v;
      }).toList();
      // 手動食品存的是整份數值（100 g 一份），大份餐點熱量/
      // 碳水本來就可能超過每 100 g 的物理上限；編輯它時放寬，
      // 免得存不回去。其他食品維持上限擋 OCR/打字錯誤。
      final manual = initial != null && FoodLibrary.isManual(initial);
      // Only the name and calories are required; protein, carbs and
      // fat may stay blank (counted as 0, like the quick manual log).
      if (name.trim().isEmpty ||
          n.first == null ||
          (n.first ?? 0) > (manual ? 100000 : 1000) ||
          n.skip(1).take(7).any((x) => (x ?? 0) > (manual ? 10000 : 100.01)) ||
          (n.last ?? 0) > 100000 ||
          raw.any((v) => v.trim().isNotEmpty && valid(v) == null) ||
          (serving.trim().isNotEmpty && (valid(serving) ?? 0) <= 0)) {
        update(
          () => error = t(
            'Just a name and calories are needed — check those two.',
            '只要填名字和熱量就好，請檢查這兩格。',
          ),
        );
        return;
      }
      Navigator.pop(
        c,
        ForgeFood(
          id: initial?.id ?? const Uuid().v4(),
          name: name.trim(),
          unit: unit,
          barcode: barcode.isEmpty ? null : barcode,
          packServings: valid(pack),
          brand: initial?.brand,
          aliases: initial?.aliases ?? [],
          source:
              initial?.source ??
              (scan == null ? FoodSource.custom : FoodSource.labelOcr),
          kcal100g: n[0],
          protein100g: n[1] ?? 0,
          carbs100g: n[2] ?? 0,
          fat100g: n[3] ?? 0,
          fiber100g: n[4],
          sugar100g: n[5],
          saturatedFat100g: n[6],
          transFat100g: n[7],
          sodiumMg100g: n[8],
          servingGrams: valid(serving),
        ),
      );
    }

    final food = await panel<ForgeFood>(
      scan == null && initial == null
          ? t('Add a food', '新增食物')
          : t('Review nutrition', '核對營養標示'),
      (c, update) {
        final size = valid(serving) ?? 0;
        final kcal = valid(raw[0]);
        // Live preview so the basis (per 100 g vs per serving) is
        // never a guess: both numbers, always.
        final per100 = kcal == null
            ? null
            : perServing
            ? (size > 0 ? kcal * 100 / size : null)
            : kcal;
        final perServingKcal = kcal == null
            ? null
            : perServing
            ? kcal
            : (size > 0 ? kcal * size / 100 : null);
        final quickServings = unit == 'ml'
            ? [(100.0, '100 ml'), (250.0, t('1 cup · 250 ml', '一杯 · 250 ml'))]
            : [
                (100.0, '100 g'),
                (150.0, '150 g'),
                (200.0, '200 g'),
                (300.0, t('1 bowl · 300 g', '一碗 · 300 g')),
              ];
        Widget nutrientField(int i) => field(
          '${nutrient(keys[i])} (${unitOf(i)})',
          raw[i],
          (v) => update(() => raw[i] = v),
          suffix: unitOf(i),
          hint: i == 0 ? null : t('Optional', '可留空'),
        );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (scan != null) ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: SizedBox(
                  height: 210,
                  width: double.infinity,
                  child: InteractiveViewer(child: Image.memory(scan.original)),
                ),
              ),
              const SizedBox(height: 10),
              Text(
                t(
                  'Check each value against the label before saving.',
                  '儲存前請逐項核對標示數值。',
                ),
                style: Theme.of(c).textTheme.bodySmall,
              ),
              if (scan.parsed.uncertain || !scan.parsed.hasCore) ...[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Theme.of(c).colorScheme.errorContainer,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.warning_amber_outlined,
                        size: 19,
                        color: Theme.of(c).colorScheme.onErrorContainer,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          t(
                            'Some fields look off — check columns, units and blanks.',
                            '有些欄位可能有誤，請核對欄位、單位與缺漏。',
                          ),
                          style: TextStyle(
                            color: Theme.of(c).colorScheme.onErrorContainer,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: Text(t('Detected text', '辨識原文')),
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: SelectableText(scan.rawLines.join('\n')),
                  ),
                ],
              ),
            ],
            field(
              t('Food name', '食物名稱'),
              name,
              (v) => name = v,
              number: false,
              autofocus: scan == null && name.isEmpty,
              hint: t('e.g. White rice', '例如：白飯'),
            ),
            Text(
              t(
                'Name and calories are enough. Everything else can stay blank.',
                '填名字和熱量就好，其他都可以留空。',
              ),
              style: Theme.of(c).textTheme.bodySmall,
            ),
            const SizedBox(height: 14),
            Text(
              t('The numbers below are for…', '下面的數字是…'),
              style: Theme.of(c).textTheme.titleSmall,
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                ChoiceChip(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 8,
                  ),
                  label: Text('100 $unit'),
                  selected: !perServing,
                  onSelected: (_) => update(() => perServing = false),
                ),
                ChoiceChip(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 8,
                  ),
                  label: Text(t('One serving', '一份')),
                  selected: perServing,
                  onSelected: (_) => update(() => perServing = true),
                ),
                for (final u in ['g', 'ml'])
                  ChoiceChip(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 8,
                    ),
                    label: Text(u),
                    selected: unit == u,
                    onSelected: (_) => update(() => unit = u),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            field(
              key: ValueKey('serving-$servingRevision'),
              unit == 'ml'
                  ? t('One serving is how many ml?', '一份幾 ml？')
                  : t('One serving is how many grams?', '一份幾克？'),
              serving,
              (v) => update(() => serving = v),
              suffix: unit,
              helper: t(
                'The weight of one portion you usually eat.',
                '你平常吃一份的重量。',
              ),
            ),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final (amount, label) in quickServings)
                  ChoiceChip(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 8,
                    ),
                    label: Text(label),
                    selected: size == amount,
                    onSelected: (_) => update(() {
                      serving = fmt(amount);
                      servingRevision++;
                    }),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            nutrientField(0),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var i = 1; i <= 3; i++) ...[
                  if (i > 1) const SizedBox(width: 8),
                  Expanded(child: nutrientField(i)),
                ],
              ],
            ),
            if (per100 != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(
                  [
                    '${_n(per100)} kcal / 100 $unit',
                    if (perServingKcal != null && size > 0)
                      '${t('one serving', '一份')} ${_n(size)} $unit · '
                          '${_n(perServingKcal)} kcal',
                  ].join('  ·  '),
                  style: Theme.of(c).textTheme.bodyMedium?.copyWith(
                    color: Theme.of(c).colorScheme.primary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              initiallyExpanded: showMore,
              onExpansionChanged: (open) => showMore = open,
              title: Text(t('More nutrients (optional)', '更多營養素（選填）')),
              children: [
                for (var i = 4; i < keys.length; i++) nutrientField(i),
                field(
                  t('Servings per pack (optional)', '每包份數（選填）'),
                  pack,
                  (v) => pack = v,
                ),
                field(
                  t('Barcode (optional)', '條碼（選填）'),
                  barcode,
                  (v) => barcode = v.trim(),
                  number: false,
                  action: TextInputAction.done,
                ),
              ],
            ),
          ],
        );
      },
      footer: (c, update) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (error.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Semantics(
                liveRegion: true,
                child: Row(
                  children: [
                    Icon(
                      Icons.error_outline,
                      size: 18,
                      color: Theme.of(c).colorScheme.error,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        error,
                        style: TextStyle(color: Theme.of(c).colorScheme.error),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(0, 52)),
            onPressed: () => save(c, update),
            child: Text(t('Save food', '儲存食物')),
          ),
        ],
      ),
    );
    if (food != null) {
      db.save(food);
      if (mounted) setState(() {});
    }
    return food;
  }

  /// Portion sheet: amount prefilled from the remembered portion,
  /// meal preselected; one tap on Add saves. Returns true when the
  /// user chose "add & scan next" (barcode flow only).
  Future<bool> logFood(
    ForgeFood f,
    String meal, {
    bool offerScanNext = false,
  }) async {
    final catalog = await openCatalog();
    if (!mounted) return false;
    String weight = catalog.library.amount(f).toString();
    // Bumped only when a quick chip sets the amount, so the text field
    // re-reads its initial value without losing the cursor while typing.
    var amountRevision = 0;
    final result = await panel<(FoodEntry, bool)>(f.name, (c, update) {
      final grams = valid(weight) ?? 0.0;
      final n = f.nutrientsForGrams(grams);
      final serving = f.servingGrams;
      // Serving-based chips when the label gives a serving size (½/1/2
      // servings is how people actually eat); plain grams otherwise.
      final packTotal =
          serving != null && serving > 0 && (f.packServings ?? 0) > 1
          ? serving * f.packServings!
          : null;
      final quickAmounts = <double>[
        if (serving != null && serving > 0) ...[
          serving / 2,
          serving,
          serving * 2,
          if (packTotal != null && packTotal != serving * 2) packTotal,
          100,
        ] else ...[
          50,
          100,
          150,
          200,
        ],
      ];
      FoodEntry entryFor(double grams, Map<String, double?> n) => FoodEntry(
        id: const Uuid().v4(),
        day: day,
        meal: meal,
        name: '${f.name} · ${_n(grams)} ${f.unit}',
        kcal: n['kcal']!,
        protein: n['protein']!,
        carbs: n['carbs']!,
        fat: n['fat']!,
      );
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            t('How much did you eat?', '吃了多少？'),
            style: Theme.of(c).textTheme.titleSmall,
          ),
          const SizedBox(height: 8),
          field(
            '${t('Amount', '份量')} (${f.unit})',
            weight,
            (v) => update(() => weight = v),
            key: ValueKey('amount-$amountRevision'),
          ),
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                for (final amount in quickAmounts)
                  ChoiceChip(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 8,
                    ),
                    label: Text(
                      serving != null && amount == serving / 2
                          ? '${t('½ serving', '半份')} · ${_n(amount)} ${f.unit}'
                          : serving != null && amount == serving
                          ? '${t('1 serving', '1 份')} · ${_n(amount)} ${f.unit}'
                          : serving != null && amount == serving * 2
                          ? '${t('2 servings', '2 份')} · ${_n(amount)} ${f.unit}'
                          : packTotal != null && amount == packTotal
                          ? '${t('Whole pack', '整包')} · ${_n(amount)} ${f.unit}'
                          : '${_n(amount)} ${f.unit}',
                    ),
                    selected: grams == amount,
                    onSelected: (_) => update(() {
                      weight = _n(amount);
                      amountRevision++;
                    }),
                  ),
              ],
            ),
          ),
          Slider(
            value: grams.clamp(0.0, _sliderMax(quickAmounts, grams)),
            max: _sliderMax(quickAmounts, grams),
            divisions: 40,
            label: '${_n(grams)} ${f.unit}',
            onChanged: (v) => update(() {
              weight = _n(v);
              amountRevision++;
            }),
          ),
          if (weight.trim().isNotEmpty && grams <= 0)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text(
                t('Enter an amount above 0.', '請輸入大於 0 的份量。'),
                style: TextStyle(color: Theme.of(c).colorScheme.error),
              ),
            ),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final m in WellnessRepository.meals)
                ChoiceChip(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 8,
                  ),
                  label: Text(_mealLabel(c, m)),
                  selected: meal == m,
                  onSelected: (_) => update(() => meal = m),
                ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                _n(n['kcal']!),
                style: Theme.of(c).textTheme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(width: 5),
              Text('kcal', style: Theme.of(c).textTheme.bodySmall),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  '${t('Protein', '蛋白')} ${_n(n['protein']!)} · '
                  '${t('Carbs', '碳水')} ${_n(n['carbs']!)} · '
                  '${t('Fat', '脂肪')} ${_n(n['fat']!)} g',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.end,
                  style: Theme.of(c).textTheme.bodyMedium?.copyWith(
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                flex: 3,
                child: FilledButton(
                  style: FilledButton.styleFrom(minimumSize: const Size(0, 52)),
                  onPressed: grams <= 0
                      ? null
                      : () => Navigator.pop(c, (entryFor(grams, n), false)),
                  child: Text(
                    grams <= 0
                        ? t('Log it', '記下來')
                        : '${t('Log it', '記下來')} · ${_n(n['kcal']!)} kcal',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
              if (offerScanNext) ...[
                const SizedBox(width: 8),
                Expanded(
                  flex: 2,
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 52),
                    ),
                    onPressed: grams <= 0
                        ? null
                        : () => Navigator.pop(c, (entryFor(grams, n), true)),
                    icon: const Icon(Icons.qr_code_scanner, size: 18),
                    label: Text(
                      t('Scan next', '掃下一個'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      );
    });
    if (!mounted || result == null) return false;
    final (entry, scanNext) = result;
    final saved = _save(() {
      repo.saveFood(entry);
      catalog.save(f, portion: valid(weight));
    });
    // No undo bar while the scanner reopens — it would sit over the
    // camera; the entry is in the log to delete if it was a mis-scan.
    if (saved && !scanNext) undoEntry(entry);
    return saved && scanNext;
  }

  double _sliderMax(List<double> quickAmounts, double grams) {
    final top = quickAmounts.fold<double>(200, (a, b) => b > a ? b : a);
    return grams > top ? grams : top;
  }

  bool get canScan =>
      kIsWeb ||
      defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS;
  Future<ForgeFood?> scanLabel(
    FoodCatalog db, {
    String? code,
    ForgeFood? initial,
  }) async {
    if (!canScan) {
      message(t('Use manual label entry on this device.', '此裝置請手動輸入標示。'));
      return review(db, code: code, initial: initial);
    }
    final action = await menu(t('Label OCR', '營養標示辨識'), [
      t('Take photo', '拍照'),
      t('Choose photo', '相簿'),
      t('Enter manually', '手動輸入'),
    ]);
    if (!mounted || action == null) return null;
    if (action == 2) return review(db, code: code, initial: initial);
    try {
      final photo = await ImagePicker().pickImage(
        source: action == 0 ? ImageSource.camera : ImageSource.gallery,
        maxWidth: 2400,
        maxHeight: 2400,
        imageQuality: 96,
      );
      if (photo == null) return null;
      final bytes = await photo.readAsBytes();
      if (!mounted) return null;
      final result = await Navigator.push<LabelScanResult>(
        context,
        MaterialPageRoute(builder: (_) => _LabelCrop(bytes)),
      );
      if (!mounted || result == null) return null;
      return await review(db, initial: initial, scan: result, code: code);
    } catch (_) {
      if (!mounted) return null;
      message(t('Photo unavailable. Enter manually.', '無法取得照片，請手動輸入。'));
      return review(db, initial: initial, code: code);
    }
  }

  String _barcodeSourceLabel(String key) => switch (key) {
    'cache' => t('Local library', '本機資料'),
    'off' => 'Open Food Facts',
    'offSearch' => t('Open Food Facts search', 'Open Food Facts 搜尋'),
    'upc' => 'UPCitemdb',
    'web' => t('Web search', '網頁搜尋'),
    'nameSearch' => t('Nutrition by name', '以品名查營養素'),
    _ => key,
  };

  Future<ForgeFood?> barcode(FoodCatalog db) async {
    String raw = '';
    String? value;
    // Straight to the camera — the scanner screen itself offers
    // gallery / enter-digits, so no chooser tap in between. The
    // digits panel only appears on request or without a camera.
    var showDigits = !canScan;
    while (mounted) {
      final String? action;
      if (!showDigits) {
        action = 'camera';
      } else {
        action = await panel<String>(
          t('Barcode', '商品條碼'),
          (c, update) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (canScan) ...[
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(0, 52),
                        ),
                        icon: const Icon(Icons.camera_alt_outlined),
                        label: Text(t('Scan barcode', '掃描條碼')),
                        onPressed: () => Navigator.pop(c, 'camera'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 52),
                      ),
                      icon: const Icon(Icons.photo_outlined),
                      label: Text(t('Gallery', '相簿')),
                      onPressed: () => Navigator.pop(c, 'photo'),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
              ],
              TextFormField(
                key: ValueKey('barcode-${raw.isEmpty}'),
                initialValue: raw,
                keyboardType: TextInputType.number,
                textInputAction: TextInputAction.search,
                onChanged: (v) => update(() => raw = v.trim()),
                onFieldSubmitted: (v) {
                  if (validBarcode(v.trim())) Navigator.pop(c, v.trim());
                },
                decoration: InputDecoration(
                  labelText: t('Barcode number', '條碼數字'),
                  hintText: '4710…',
                  suffixIcon: raw.isEmpty
                      ? null
                      : IconButton(
                          tooltip: t('Clear', '清除'),
                          constraints: const BoxConstraints(
                            minWidth: 44,
                            minHeight: 44,
                          ),
                          icon: const Icon(Icons.close),
                          onPressed: () => update(() => raw = ''),
                        ),
                ),
              ),
              const SizedBox(height: 12),
              if (raw.isNotEmpty && !validBarcode(raw))
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Semantics(
                    liveRegion: true,
                    child: Text(
                      t(
                        'That doesn’t look like an EAN/UPC code yet — check the digits.',
                        '這還不像 EAN/UPC 條碼，請檢查數字。',
                      ),
                      style: TextStyle(color: Theme.of(c).colorScheme.error),
                    ),
                  ),
                ),
              FilledButton(
                style: FilledButton.styleFrom(minimumSize: const Size(0, 52)),
                onPressed: validBarcode(raw)
                    ? () => Navigator.pop(c, raw)
                    : null,
                child: Text(t('Look up', '查詢')),
              ),
              const SizedBox(height: 10),
              Text(
                t(
                  'Looked up on this device first; only unknown codes go online.',
                  '先查本機資料；找不到才連線查詢。',
                ),
                style: Theme.of(c).textTheme.bodySmall,
              ),
            ],
          ),
        );
      }
      if (!mounted || action == null) return null;
      value = action == 'camera'
          ? await Navigator.push<String>(
              context,
              MaterialPageRoute(builder: (_) => const _ScanCode()),
            )
          : action;
      if (!mounted || value == null) return null;
      if (value == 'manual') {
        showDigits = true;
        continue;
      }
      if (value == 'photo') {
        try {
          final photo = await ImagePicker().pickImage(
            source: ImageSource.gallery,
          );
          if (photo == null) {
            showDigits = true;
            continue;
          }
          value = await decodePhoto(await photo.readAsBytes())
              .timeout(const Duration(seconds: 15));
        } catch (_) {
          value = null;
        }
        if (!mounted) return null;
        if (value == null || !validBarcode(value)) {
          message(t('No valid barcode. Try typing it.', '未偵測到有效條碼，請手動輸入。'));
          showDigits = true;
          continue;
        }
      }
      break;
    }
    if (!mounted || value == null) return null;
    var food = db.library.byCode(value);
    BarcodeResult? result;
    if (food == null || !food.hasCore) {
      // 線上搜尋進度面板：依序顯示正在查的來源，找到候選讓使用者確認。
      result = await panel<BarcodeResult>(t('Searching online', '線上搜尋中'), (
        c,
        update,
      ) {
        var started = false;
        var stage = '';
        return StatefulBuilder(
          builder: (c2, setStage) {
            if (!started) {
              started = true;
              BarcodeLookup(cache: db)
                  .lookup(
                    value!,
                    onProgress: (source) {
                      if (c2.mounted) setStage(() => stage = source);
                    },
                  )
                  .then((r) {
                    if (c2.mounted) Navigator.pop(c2, r);
                  });
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const LinearProgressIndicator(minHeight: 5),
                const SizedBox(height: 14),
                Semantics(
                  liveRegion: true,
                  child: Text(
                    stage.isEmpty
                        ? t('Checking product…', '正在查詢商品…')
                        : '${t('Checking', '查詢中')} '
                              '${_barcodeSourceLabel(stage)}…',
                    style: Theme.of(c).textTheme.titleSmall,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  t(
                    'Taiwan data first, then online sources. You confirm before anything is saved.',
                    '先查台灣資料，再查線上來源；存之前一定由你確認。',
                  ),
                  style: Theme.of(c).textTheme.bodySmall,
                ),
              ],
            );
          },
        );
      });
      if (!mounted) return null;
      food = db.library.byCode(value) ?? food;
    }
    if (food != null && food.hasCore && food.name.trim().isNotEmpty) {
      return food;
    }
    // 本機台灣 FDA 以候選品名再找一次（台灣優先）。
    final candidates = <(String, ForgeFood)>[
      for (final cand in result?.candidates ?? const <BarcodeCandidate>[])
        (
          cand.source,
          ForgeFood.fromBarcodeMap({...cand.food.toMap(), 'barcode': value}),
        ),
    ];
    final seenNames = candidates.map((c) => c.$2.name).toSet();
    for (final cand in result?.candidates ?? const <BarcodeCandidate>[]) {
      for (final hit in FoodSearch.search(db.all(), cand.food.name, limit: 3)) {
        if (hit.food.hasCore && seenNames.add(hit.food.name)) {
          candidates.add((t('Taiwan FDA', '台灣食藥署'), hit.food));
        }
      }
    }
    final triedText = (result?.tried ?? const <String>[])
        .where((k) => k != 'cache')
        .map(_barcodeSourceLabel)
        .join(' · ');
    final choice = await panel<int>(
      food != null
          ? t('Incomplete product', '商品資料不完整')
          : result?.status == BarcodeStatus.offline
          ? t('Network unavailable', '網路連線失敗')
          : candidates.isNotEmpty
          ? t('Found online — pick one', '線上找到了，選一個')
          : t('Product not found', '查無商品'),
      (c, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (candidates.isEmpty)
            Text(
              result?.status == BarcodeStatus.offline
                  ? t(
                      'You can still enter it manually or scan the label below.',
                      '仍可手動輸入，或掃描下方營養標示。',
                    )
                  : t(
                      'Enter it manually or scan the label — next scan finds it instantly.',
                      '手動輸入或掃描標示即可，下次掃描馬上找到。',
                    ),
              style: Theme.of(c).textTheme.bodyMedium,
            ),
          if (candidates.isNotEmpty)
            Text(
              t(
                'Pick the match — you’ll confirm the values before saving.',
                '選出符合的商品，存之前會再讓你確認數值。',
              ),
              style: Theme.of(c).textTheme.bodyMedium,
            ),
          if (triedText.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                '${t('Searched', '已搜尋')}: $triedText',
                style: Theme.of(c).textTheme.bodySmall
                    ?.copyWith(color: Theme.of(c).colorScheme.onSurfaceVariant),
              ),
            ),
          const SizedBox(height: 8),
          for (final (i, cand) in candidates.indexed)
            ListTile(
              minTileHeight: 58,
              contentPadding: EdgeInsets.zero,
              title: Text(
                cand.$2.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: Text(
                [
                  cand.$1,
                  if (cand.$2.brand != null) cand.$2.brand!,
                  if (cand.$2.kcal100g != null)
                    '${_n(cand.$2.kcal100g!)} kcal/100${cand.$2.unit}',
                ].join(' · '),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.pop(c, i),
            ),
          ListTile(
            minTileHeight: 52,
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.edit_outlined),
            title: Text(t('Manual entry', '手動輸入')),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.pop(c, candidates.length),
          ),
          if (canScan)
            ListTile(
              minTileHeight: 52,
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.document_scanner_outlined),
              title: Text(t('Label OCR', '標示辨識')),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.pop(c, candidates.length + 1),
            ),
        ],
      ),
    );
    if (!mounted || choice == null) return null;
    if (choice < candidates.length) {
      // 候選一律進確認/編輯畫面，綁定這個條碼後才存。
      return review(db, code: value, initial: candidates[choice].$2);
    }
    return choice == candidates.length
        ? review(db, code: value, initial: food)
        : scanLabel(db, code: value, initial: food);
  }

  Future<ForgeFood?> recipe(FoodCatalog db) async {
    final items = <(String, ForgeFood, String)>[];
    String name = '', weight = '', servings = '1';
    ForgeFood? buildRecipe() {
      final portions = valid(servings) ?? 0.0;
      final dish = ForgeRecipe(
        name: name,
        cookedWeightGrams: valid(weight),
        servings: portions,
        ingredients: [
          for (final item in items)
            RecipeIngredient(
              name: item.$2.name,
              grams: valid(item.$3) ?? 0,
              per100g: item.$2.nutrientsForGrams(100),
            ),
        ],
      );
      final calc = dish.calculate();
      final ok =
          name.trim().isNotEmpty &&
          items.isNotEmpty &&
          portions > 0 &&
          items.every((e) => (valid(e.$3) ?? 0) > 0) &&
          (weight.isEmpty || (valid(weight) ?? 0) > 0) &&
          calc.hasCore;
      if (!ok) return null;
      final n = calc.per100g;
      return ForgeFood(
        id: const Uuid().v4(),
        name: name.trim(),
        source: FoodSource.custom,
        servingGrams: (valid(weight) ?? dish.rawWeightGrams) / portions,
        kcal100g: n['kcal'],
        protein100g: n['protein'],
        carbs100g: n['carbs'],
        fat100g: n['fat'],
        fiber100g: n['fiber'],
        sugar100g: n['sugar'],
        saturatedFat100g: n['saturatedFat'],
        transFat100g: n['transFat'],
        sodiumMg100g: n['sodiumMg'],
      );
    }

    final result = await panel<ForgeFood>(
      t('Recipe builder', '食譜拆解'),
      (c, update) {
        final portions = valid(servings) ?? 0.0;
        final dish = ForgeRecipe(
          name: name,
          cookedWeightGrams: valid(weight),
          servings: portions,
          ingredients: [
            for (final item in items)
              RecipeIngredient(
                name: item.$2.name,
                grams: valid(item.$3) ?? 0,
                per100g: item.$2.nutrientsForGrams(100),
              ),
          ],
        );
        final calc = dish.calculate();
        final ok =
            name.trim().isNotEmpty &&
            items.isNotEmpty &&
            portions > 0 &&
            items.every((e) => (valid(e.$3) ?? 0) > 0) &&
            (weight.isEmpty || (valid(weight) ?? 0) > 0) &&
            calc.hasCore;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            field(
              t('Recipe name', '食譜名稱'),
              name,
              (v) => update(() => name = v),
              number: false,
            ),
            for (final (i, x) in items.indexed)
              Row(
                key: ValueKey(x.$1),
                children: [
                  Expanded(child: Text(x.$2.name)),
                  SizedBox(
                    width: 96,
                    child: field(
                      'g',
                      x.$3,
                      (v) => update(() => items[i] = (x.$1, x.$2, v)),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => update(() => items.removeAt(i)),
                  ),
                ],
              ),
            OutlinedButton.icon(
              onPressed: () async {
                final f = await pick(db);
                if (c.mounted && f != null) {
                  if (f.unit != 'g') {
                    message(
                      t('Recipes require a weight in grams.', '食譜需使用以克為單位的食品。'),
                    );
                    return;
                  }
                  update(() => items.add((const Uuid().v4(), f, '100')));
                }
              },
              icon: const Icon(Icons.add),
              label: Text(t('Add ingredient', '加入食材')),
            ),
            const SizedBox(height: 14),
            field(
              t('Cooked weight (g), optional', '熟重（克，可留空）'),
              weight,
              (v) => update(() => weight = v),
            ),
            field(
              t('Servings', '份數'),
              servings,
              (v) => update(() => servings = v),
            ),
            if (items.isNotEmpty) ...[
              for (final w in calc.warnings) Text(w),
              if (ok)
                Text(
                  '${_n(calc.totals["kcal"]!)} kcal  ·  ${_n(calc.perServing["kcal"]!)} kcal / ${t("serving", "份")}',
                ),
              if (weight.isEmpty)
                Text(t('Using total ingredient weight', '以食材總重估算濃度')),
            ],
          ],
        );
      },
      footer: (c, update) => FilledButton(
        style: FilledButton.styleFrom(minimumSize: const Size(0, 52)),
        onPressed: buildRecipe() == null
            ? null
            : () => Navigator.pop(c, buildRecipe()),
        child: Text(t('Save as food', '儲存為食品')),
      ),
    );
    if (result != null) db.save(result);
    return result;
  }

  Future<void> add(int mode, [String? meal]) => guard(() async {
    final targetMeal = meal ?? autoMeal;
    final db = await openCatalog();
    if (!mounted) return;
    // Barcode logging can loop: Add & scan next reopens the camera
    // for the next item without returning to this page.
    while (mounted) {
      final Future<ForgeFood?> task = switch (mode) {
        1 => barcode(db),
        2 => scanLabel(db),
        3 => recipe(db),
        _ => pick(db, quickAddMeal: targetMeal),
      };
      final f = await task;
      if (!mounted || f == null) return;
      final scanNext = await logFood(f, targetMeal, offerScanNext: mode == 1);
      if (!scanNext) return;
    }
  });
  Future<void> options() async {
    // Only settings-y things live here now; logging paths are all
    // behind the one "Log food" button.
    final i = await menu(t('Nutrition settings', '營養設定'), [
      t('Daily target', '每日目標'),
      t('Estimate my daily burn', '估算我一天消耗多少'),
      if (!kIsWeb) t('Update Taiwan food data', '更新台灣食物資料'),
    ]);
    if (!mounted) return;
    switch (i) {
      case 0:
        await _targets();
      case 1:
        await _targets(wizard: true);
      case 2:
        await guard(() async {
          final count = await (await openCatalog()).refresh();
          if (mounted) message('${t("Imported", "已匯入")} $count');
        });
      default:
        return;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context), c = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final total = repo.totals(day),
        foods = repo.foods(day),
        goal = repo.targetsForDay(date);
    // targetsForDay: a phase plan covering this day wins, otherwise
    // the manually set targets apply. Name the source in the hero so
    // the target never looks like it came from nowhere.
    final plan = repo.planForDay(date);
    final goalSource = goal == null
        ? t('No daily target', '未設定每日目標')
        : plan != null
        ? t(
            '${goalTitle(context, plan.phase.goal)} plan · '
                'Week ${plan.index(date) + 1} of ${plan.phase.weeks}',
            '${goalTitle(context, plan.phase.goal)}計畫 · '
                '第 ${plan.index(date) + 1}/${plan.phase.weeks} 週',
          )
        : t('Manually set daily target', '手動設定的每日目標');
    final surface = dark ? const Color(0xff151815) : c.surface;
    BoxDecoration box(double radius) => BoxDecoration(
      color: surface,
      border: Border.all(color: c.outlineVariant),
      borderRadius: BorderRadius.circular(radius),
    );
    return Material(
      color: dark ? const Color(0xff0c0e0d) : c.surface,
      child: SafeArea(
        bottom: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
              children: [
                if (busy) ...[
                  // Static bar, not an indeterminate spinner: panels opened
                  // via guard() keep busy=true the whole time they're up.
                  Semantics(
                    label: t('In progress', '處理中'),
                    child: Container(
                      height: 3,
                      decoration: BoxDecoration(
                        color: c.primary.withValues(alpha: .45),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                ],

                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${MaterialLocalizations.of(context).formatMediumDate(date)}'
                        '${isToday ? ' · ${t('Today', '今天')}' : ''}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium,
                      ),
                    ),
                    for (final n in [-1, 1])
                      IconButton(
                        tooltip: n < 0
                            ? t('Previous day', '前一天')
                            : t('Next day', '後一天'),
                        constraints: const BoxConstraints(
                          minWidth: 44,
                          minHeight: 44,
                        ),
                        onPressed: () => setState(
                          () => date = DateTime(
                            date.year,
                            date.month,
                            date.day + n,
                          ),
                        ),
                        icon: Icon(
                          n < 0 ? Icons.chevron_left : Icons.chevron_right,
                        ),
                      ),
                    IconButton(
                      onPressed: busy ? null : options,
                      constraints: const BoxConstraints(
                        minWidth: 44,
                        minHeight: 44,
                      ),
                      tooltip: t('Nutrition settings', '營養設定'),
                      icon: const Icon(Icons.tune),
                    ),
                  ],
                ),
                SkipLogRow(
                  db: widget.database,
                  kind: SkipKind.nutrition,
                  day: day,
                  logged: foods.isNotEmpty,
                  onChanged: () => setState(() {}),
                ),
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                  decoration: box(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  isToday
                                      ? t('Eaten today', '今天已吃')
                                      : t('Logged energy', '已記錄熱量'),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.bodySmall,
                                ),
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    _n(total.kcal),
                                    style: const TextStyle(
                                      fontSize: 32,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: -1.0,
                                      fontFeatures: [
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                                  ),
                                ),
                                Text(
                                  goal == null
                                      ? 'kcal'
                                      : '/ ${_n(goal.kcal)} kcal',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                                // The number the next meal is planned
                                // around: no mental subtraction needed.
                                if (goal != null) ...[
                                  const SizedBox(height: 6),
                                  Builder(
                                    builder: (_) {
                                      final left = goal.kcal - total.kcal;
                                      final over = left < 0;
                                      final isToday =
                                          day == dayKey(DateTime.now());
                                      return Text(
                                        over
                                            ? '${_n(-left)} ${isToday ? t('kcal over today', 'kcal 今日超出') : t('kcal over', 'kcal 超出')}'
                                            : '${_n(left)} ${isToday ? t('kcal left today', 'kcal 今日剩餘') : t('kcal left', 'kcal 剩餘')}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: theme.textTheme.labelLarge
                                            ?.copyWith(
                                              color: over ? c.error : c.primary,
                                              fontWeight: FontWeight.w700,
                                              fontFeatures: const [
                                                FontFeature.tabularFigures(),
                                              ],
                                            ),
                                      );
                                    },
                                  ),
                                ],
                                const SizedBox(height: 4),
                                Text(
                                  goalSource,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: c.onSurfaceVariant,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          TweenAnimationBuilder<double>(
                            duration: MediaQuery.disableAnimationsOf(context)
                                ? Duration.zero
                                : const Duration(milliseconds: 350),
                            tween: Tween(
                              end: goal == null || goal.kcal <= 0
                                  ? 0.0
                                  : total.kcal / goal.kcal,
                            ),
                            builder: (ctx, v, _) => Semantics(
                              container: true,
                              excludeSemantics: true,
                              label: goal == null
                                  ? '${_n(total.kcal)} kcal'
                                  : '${_n(total.kcal)} / ${_n(goal.kcal)} kcal'
                                        ' · ${(v * 100).round()}%',
                              child: SizedBox(
                                width: 88,
                                height: 88,
                                child: Stack(
                                  alignment: Alignment.center,
                                  children: [
                                    SizedBox.expand(
                                      child: CircularProgressIndicator(
                                        value: v.clamp(0.0, 1.0).toDouble(),
                                        strokeWidth: 7,
                                        strokeCap: StrokeCap.round,
                                        color:
                                            goal != null &&
                                                total.kcal > goal.kcal
                                            ? c.error
                                            : c.primary,
                                        backgroundColor: c.outlineVariant
                                            .withValues(alpha: .55),
                                      ),
                                    ),
                                    Text(
                                      goal == null
                                          ? '—'
                                          : '${(v * 100).round()}%',
                                      style: theme.textTheme.titleMedium
                                          ?.copyWith(
                                            fontWeight: FontWeight.w700,
                                            fontFeatures: const [
                                              FontFeature.tabularFigures(),
                                            ],
                                          ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const Divider(height: 16),
                      _macroSection(
                        total: total,
                        target: goal,
                        display: nutritionDisplayOf(widget.database),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 52),
                    textStyle: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  onPressed: busy ? null : () => logFoodSheet(),
                  icon: const Icon(Icons.add, size: 22),
                  label: Text(t('Log food', '記錄食物')),
                ),
                if (foods.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      t(
                        'First time? Scan a barcode or search a name — '
                            'that is all it takes.',
                        '第一次記？掃條碼或搜尋名字就好，不用想太多。',
                      ),
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: c.onSurfaceVariant,
                      ),
                    ),
                  ),
                quick(),
                if (goal == null) ...[
                  const SizedBox(height: 12),
                  ForgePanel(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          t('No daily target yet', '尚未設定每日目標'),
                          style: theme.textTheme.titleMedium,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          t(
                            'Create a plan to get calorie and macro targets, or set them manually.',
                            '建立計畫取得熱量與三大營養素目標，或手動設定。',
                          ),
                          style: theme.textTheme.bodySmall,
                        ),
                        const SizedBox(height: 12),
                        FilledButton.icon(
                          style: FilledButton.styleFrom(
                            minimumSize: const Size(0, 52),
                          ),
                          onPressed: busy ? null : () => _targets(wizard: true),
                          icon: const Icon(Icons.auto_awesome, size: 18),
                          label: Text(t('Create nutrition plan', '建立營養計畫')),
                        ),
                        TextButton(
                          style: TextButton.styleFrom(
                            minimumSize: const Size(0, 48),
                          ),
                          onPressed: busy ? null : () => _targets(),
                          child: Text(t('Set targets manually', '手動設定目標')),
                        ),
                      ],
                    ),
                  ),
                ],
                ForgeSection(
                  title: isToday
                      ? t('What you ate today', '今天吃的')
                      : t('Food that day', '這天吃的'),
                  action: foods.isEmpty
                      ? null
                      : Text(
                          '${_n(total.kcal)} kcal',
                          maxLines: 1,
                          style: theme.textTheme.titleSmall?.copyWith(
                            color: c.onSurfaceVariant,
                            fontWeight: FontWeight.w700,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                ),
                for (final m in WellnessRepository.meals)
                  Builder(
                    builder: (_) {
                      final list = foods.where((x) => x.meal == m).toList();
                      final key = '$day/$m';
                      final open = expandedMeals.contains(key);
                      double sum(double Function(FoodEntry) pick) =>
                          list.fold(0, (a, x) => a + pick(x));
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Material(
                          color: surface,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                            side: BorderSide(color: c.outlineVariant),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: Column(
                            children: [
                              // Uniform card background: no tinted header
                              // band and no press rectangle. The tap area
                              // only covers the left half, so any splash /
                              // highlight showed as a grey-green block.
                              Material(
                                color: Colors.transparent,
                                child: Padding(
                                  padding: const EdgeInsets.only(left: 16),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: InkWell(
                                          splashColor: Colors.transparent,
                                          highlightColor: Colors.transparent,
                                          hoverColor: Colors.transparent,
                                          focusColor: Colors.transparent,
                                          onTap: busy
                                              ? null
                                              : () {
                                                  if (list.isEmpty) {
                                                    logFoodSheet(m);
                                                    return;
                                                  }
                                                  setState(() {
                                                    if (open) {
                                                      expandedMeals.remove(key);
                                                    } else {
                                                      expandedMeals.add(key);
                                                    }
                                                  });
                                                },
                                          child: Padding(
                                            padding: EdgeInsets.symmetric(
                                              vertical: list.isEmpty ? 8 : 11,
                                            ),
                                            child: Row(
                                              children: [
                                                Flexible(
                                                  child: Column(
                                                    crossAxisAlignment:
                                                        CrossAxisAlignment
                                                            .start,
                                                    mainAxisSize:
                                                        MainAxisSize.min,
                                                    children: [
                                                      Text(
                                                        _mealLabel(context, m),
                                                        maxLines: 1,
                                                        overflow: TextOverflow
                                                            .ellipsis,
                                                        style: TextStyle(
                                                          fontWeight:
                                                              FontWeight.w700,
                                                          fontSize: 14,
                                                          color: list.isEmpty
                                                              ? c.onSurfaceVariant
                                                              : null,
                                                        ),
                                                      ),
                                                      Text(
                                                        list.isEmpty
                                                            ? t(
                                                                'Tap to add',
                                                                '點按新增',
                                                              )
                                                            : t(
                                                                '${list.length} ${list.length == 1 ? 'item' : 'items'}',
                                                                '${list.length} 筆',
                                                              ),
                                                        maxLines: 1,
                                                        overflow: TextOverflow
                                                            .ellipsis,
                                                        style: theme
                                                            .textTheme
                                                            .bodySmall,
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                                if (list.isNotEmpty)
                                                  AnimatedRotation(
                                                    turns: open ? .5 : 0,
                                                    duration:
                                                        MediaQuery.disableAnimationsOf(
                                                          context,
                                                        )
                                                        ? Duration.zero
                                                        : const Duration(
                                                            milliseconds: 220,
                                                          ),
                                                    curve: Curves.easeOutCubic,
                                                    child: const Icon(
                                                      Icons.expand_more,
                                                      size: 17,
                                                    ),
                                                  ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                      Flexible(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.end,
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            if (list.isEmpty)
                                              Text(
                                                '—',
                                                maxLines: 1,
                                                style: theme.textTheme.bodySmall
                                                    ?.copyWith(
                                                      color: c.onSurfaceVariant,
                                                    ),
                                              )
                                            else
                                              Text.rich(
                                                TextSpan(
                                                  children: [
                                                    TextSpan(
                                                      text:
                                                          '${_n(sum((x) => x.kcal))} kcal',
                                                    ),
                                                    if (total.kcal > 0)
                                                      TextSpan(
                                                        text:
                                                            ' · ${(sum((x) => x.kcal) / total.kcal * 100).round()}%',
                                                        style: theme
                                                            .textTheme
                                                            .bodySmall
                                                            ?.copyWith(
                                                              color: c
                                                                  .onSurfaceVariant,
                                                            ),
                                                      ),
                                                  ],
                                                ),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: theme
                                                    .textTheme
                                                    .titleSmall
                                                    ?.copyWith(
                                                      fontWeight:
                                                          FontWeight.w700,
                                                      fontFeatures: const [
                                                        FontFeature.tabularFigures(),
                                                      ],
                                                    ),
                                              ),
                                            if (list.isNotEmpty)
                                              Text(
                                                t(
                                                  'P ${_n(sum((x) => x.protein))} · '
                                                      'C ${_n(sum((x) => x.carbs))} · '
                                                      'F ${_n(sum((x) => x.fat))} g',
                                                  '蛋白 ${_n(sum((x) => x.protein))} · '
                                                      '碳水 ${_n(sum((x) => x.carbs))} · '
                                                      '脂肪 ${_n(sum((x) => x.fat))} g',
                                                ),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: theme.textTheme.bodySmall
                                                    ?.copyWith(
                                                      color: c.onSurfaceVariant,
                                                      fontFeatures: const [
                                                        FontFeature.tabularFigures(),
                                                      ],
                                                    ),
                                              ),
                                          ],
                                        ),
                                      ),
                                      IconButton(
                                        tooltip:
                                            '${t('Add to', '加入')} '
                                            '${_mealLabel(context, m)}',
                                        constraints: const BoxConstraints(
                                          minWidth: 44,
                                          minHeight: 44,
                                        ),
                                        onPressed: busy
                                            ? null
                                            : () => logFoodSheet(m),
                                        icon: Icon(
                                          Icons.add,
                                          color: c.primary,
                                          size: 20,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              AnimatedSize(
                                // 1ms, not zero: a zero-duration
                                // AnimatedSize re-dirties itself in layout
                                // when a swipe removes a row.
                                duration:
                                    MediaQuery.disableAnimationsOf(context)
                                    ? const Duration(milliseconds: 1)
                                    : const Duration(milliseconds: 260),
                                curve: Curves.easeOutCubic,
                                alignment: Alignment.topCenter,
                                child: !open
                                    ? const SizedBox(width: double.infinity)
                                    : Column(
                                        children: [
                                          for (final f in list)
                                            Dismissible(
                                              key: ValueKey('food-${f.id}'),
                                              direction:
                                                  DismissDirection.endToStart,
                                              background: Container(
                                                alignment:
                                                    Alignment.centerRight,
                                                padding: const EdgeInsets.only(
                                                  right: 16,
                                                ),
                                                color: c.errorContainer,
                                                child: Row(
                                                  mainAxisSize:
                                                      MainAxisSize.min,
                                                  children: [
                                                    Icon(
                                                      Icons.delete_outline,
                                                      size: 19,
                                                      color: c.onErrorContainer,
                                                    ),
                                                    const SizedBox(width: 6),
                                                    Text(
                                                      t('Delete', '刪除'),
                                                      style: TextStyle(
                                                        color:
                                                            c.onErrorContainer,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                              onDismissed: (_) =>
                                                  _swipeDelete(f),
                                              child: ListTile(
                                                minTileHeight: 52,
                                                contentPadding:
                                                    const EdgeInsets.only(
                                                      left: 16,
                                                    ),
                                                title: Text(
                                                  f.name,
                                                  maxLines: 2,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                ),
                                                subtitle: Text(
                                                  '${_n(f.kcal)} kcal · P ${_n(f.protein)} · C ${_n(f.carbs)} · F ${_n(f.fat)} g',
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: theme
                                                      .textTheme
                                                      .bodySmall
                                                      ?.copyWith(
                                                        fontFeatures: const [
                                                          FontFeature.tabularFigures(),
                                                        ],
                                                      ),
                                                ),
                                                onTap: () => _edit(f),
                                                trailing: IconButton(
                                                  tooltip: t('Delete', '刪除'),
                                                  constraints:
                                                      const BoxConstraints(
                                                        minWidth: 44,
                                                        minHeight: 44,
                                                      ),
                                                  icon: const Icon(
                                                    Icons.delete_outline,
                                                    size: 19,
                                                  ),
                                                  onPressed: () => _delete(f),
                                                ),
                                              ),
                                            ),
                                        ],
                                      ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                if (goal != null) ...[
                  const SizedBox(height: 10),
                  PlanSummary(repo: repo, date: date, open: () => _targets()),
                ],
                const SizedBox(height: 12),
                // Week view (read-only): 7-day average ending on the
                // selected day; empty days are excluded, not zeroed.
                NutritionWeekSummary(
                  repo: repo,
                  endDay: date,
                  onSelectDay: (d) => setState(() => date = d),
                ),
                const SizedBox(height: 12),
                // Local one-week meal frame against phase targets
                // (moved here from the removed Connect page).
                MealPlanSection(database: widget.database),
                ExpansionTile(
                  key: const PageStorageKey('nutrition-calorie-trend'),
                  tilePadding: EdgeInsets.zero,
                  childrenPadding: const EdgeInsets.only(bottom: 8),
                  title: Text(
                    t('Calorie trend', '熱量趨勢'),
                    style: theme.textTheme.titleMedium,
                  ),
                  children: [
                    ForgeTrendCard(
                      points: repo.calorieHistory(day),
                      unit: 'kcal',
                      description: t(
                        'Last 30 days · logged days only',
                        '近 30 日 · 僅已紀錄日期',
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RecentFoodDialog extends StatefulWidget {
  const _RecentFoodDialog({required this.entries});
  final List<FoodEntry> entries;
  @override
  State<_RecentFoodDialog> createState() => _RecentFoodDialogState();
}

class _RecentFoodDialogState extends State<_RecentFoodDialog> {
  String query = '';
  final controller = TextEditingController();
  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final matches = widget.entries
        .where((f) => f.name.toLowerCase().contains(query.trim().toLowerCase()))
        .toList();
    return AlertDialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      title: Text(tr(context, 'Ate it before', '最近吃過')),
      content: SizedBox(
        width: 440,
        height: 360,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: controller,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => FocusScope.of(context).unfocus(),
              decoration: InputDecoration(
                hintText: tr(context, 'Search what you ate before', '找之前吃過的'),
                prefixIcon: const Icon(Icons.search),
                suffixIcon: query.isEmpty
                    ? null
                    : IconButton(
                        tooltip: tr(context, 'Clear search', '清除搜尋'),
                        constraints: const BoxConstraints(
                          minWidth: 44,
                          minHeight: 44,
                        ),
                        icon: const Icon(Icons.close),
                        onPressed: () => setState(() {
                          query = '';
                          controller.clear();
                        }),
                      ),
              ),
              onChanged: (v) => setState(() => query = v),
            ),
            const SizedBox(height: 8),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  if (matches.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 24),
                      child: Column(
                        children: [
                          Icon(
                            Icons.history,
                            size: 28,
                            color: Theme.of(context)
                                .colorScheme
                                .onSurfaceVariant,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            query.trim().isEmpty
                                ? tr(
                                    context,
                                    'Nothing here yet. Log a food first and it will show up here.',
                                    '還沒有喔。先記一樣食物，之後就會出現在這裡。',
                                  )
                                : tr(
                                    context,
                                    'No matches for “$query”.',
                                    '查無「$query」。',
                                  ),
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    ),
                  for (final f in matches)
                    ListTile(
                      minTileHeight: 56,
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        f.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(
                        '${_n(f.kcal)} kcal · P ${_n(f.protein)} g',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      onTap: () => Navigator.pop(context, (f, false)),
                      trailing: IconButton(
                        tooltip: tr(context, 'Quick add', '快速加入'),
                        constraints: const BoxConstraints(
                          minWidth: 44,
                          minHeight: 44,
                        ),
                        icon: Icon(
                          Icons.add_circle,
                          color: Theme.of(context).colorScheme.primary,
                          size: 26,
                        ),
                        onPressed: () => Navigator.pop(context, (f, true)),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(tr(context, 'Cancel', '取消')),
        ),
      ],
    );
  }
}

/// One form field inside a panel: tapping selects the whole value so
/// typing replaces it, and the keyboard's next key moves on. The
/// controller follows external value changes (quick chips) without
/// fighting the cursor while typing.
class _PanelField extends StatefulWidget {
  const _PanelField({
    required this.label,
    required this.value,
    required this.onChanged,
    required this.number,
    this.hint,
    this.helper,
    this.suffix,
    this.autofocus = false,
    this.action = TextInputAction.next,
  });
  final String label, value;
  final ValueChanged<String> onChanged;
  final bool number, autofocus;
  final String? hint, helper, suffix;
  final TextInputAction action;
  @override
  State<_PanelField> createState() => _PanelFieldState();
}

class _PanelFieldState extends State<_PanelField> {
  late final controller = TextEditingController(text: widget.value);
  final focus = FocusNode();
  @override
  void initState() {
    super.initState();
    focus.addListener(() {
      if (focus.hasFocus && controller.text.isNotEmpty) {
        // Select all after the tap lands, so the next keystroke
        // replaces the old number instead of appending to it.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && focus.hasFocus) {
            controller.selection = TextSelection(
              baseOffset: 0,
              extentOffset: controller.text.length,
            );
          }
        });
      }
    });
  }

  @override
  void didUpdateWidget(_PanelField old) {
    super.didUpdateWidget(old);
    if (widget.value != controller.text && !focus.hasFocus) {
      controller.text = widget.value;
    }
  }

  @override
  void dispose() {
    controller.dispose();
    focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TextField(
    controller: controller,
    focusNode: focus,
    autofocus: widget.autofocus,
    keyboardType: widget.number
        ? const TextInputType.numberWithOptions(decimal: true)
        : TextInputType.text,
    textInputAction: widget.action,
    onSubmitted: (_) {
      if (widget.action == TextInputAction.next) {
        FocusScope.of(context).nextFocus();
      } else {
        FocusScope.of(context).unfocus();
      }
    },
    decoration: InputDecoration(
      labelText: widget.label,
      hintText: widget.hint,
      helperText: widget.helper,
      helperMaxLines: 2,
      suffixText: widget.suffix,
    ),
    onChanged: widget.onChanged,
  );
}

class _FoodDialog extends StatefulWidget {
  const _FoodDialog({required this.day, this.existing, this.isCopy = false});
  final String day;
  final FoodEntry? existing;
  final bool isCopy;
  @override
  State<_FoodDialog> createState() => _FoodDialogState();
}

class _FoodDialogState extends State<_FoodDialog> {
  final form = GlobalKey<FormState>();
  late final name = TextEditingController(text: widget.existing?.name ?? '');
  late final values = [
    widget.existing?.kcal,
    widget.existing?.protein,
    widget.existing?.carbs,
    widget.existing?.fat,
  ].map((v) => TextEditingController(text: v == null ? '' : _n(v))).toList();
  late String meal =
      widget.existing?.meal ??
      (widget.day == WellnessRepository.dateKey(DateTime.now())
          ? mealForTime(DateTime.now())
          : 'Breakfast');
  double? multiplier;
  @override
  void dispose() {
    name.dispose();
    for (final c in values) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
    title: Text(
      tr(
        context,
        widget.existing == null || widget.isCopy
            ? 'Type it myself'
            : 'Edit food',
        widget.existing == null || widget.isCopy ? '自己輸入' : '編輯食物',
      ),
    ),
    content: Form(
      key: form,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              controller: name,
              autofocus: widget.existing == null,
              textInputAction: TextInputAction.next,
              decoration: InputDecoration(
                labelText: tr(context, 'What did you eat?', '吃了什麼？'),
              ),
              validator: (v) => v == null || v.trim().isEmpty
                  ? tr(context, 'Required', '必填')
                  : null,
            ),
            if (widget.existing == null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  tr(
                    context,
                    'Name and calories are enough. '
                        'Protein, carbs and fat can stay blank.',
                    '填名字和熱量就好，蛋白、碳水、脂肪可以留空。',
                  ),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              isExpanded: true,
              initialValue: meal,
              decoration: InputDecoration(labelText: tr(context, 'Meal', '餐別')),
              items: WellnessRepository.meals
                  .map(
                    (m) => DropdownMenuItem(
                      value: m,
                      child: Text(_mealLabel(context, m)),
                    ),
                  )
                  .toList(),
              onChanged: (v) {
                if (v != null) setState(() => meal = v);
              },
            ),
            if (widget.isCopy)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Wrap(
                  spacing: 8,
                  children: [
                    for (final m in [0.5, 1.0, 1.5, 2.0])
                      ChoiceChip(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 8,
                        ),
                        label: Text('× $m'),
                        selected: multiplier == m,
                        onSelected: (_) {
                          final original = widget.existing!;
                          final amounts = [
                            original.kcal,
                            original.protein,
                            original.carbs,
                            original.fat,
                          ];
                          setState(() {
                            multiplier = m;
                            for (var i = 0; i < values.length; i++) {
                              values[i].text = _n(amounts[i] * m);
                            }
                          });
                        },
                      ),
                  ],
                ),
              ),
            for (final item in [
              tr(context, 'Calories (kcal)', '熱量 (kcal)'),
              tr(context, 'Protein (g)', '蛋白質 (g)'),
              tr(context, 'Carbs (g)', '碳水 (g)'),
              tr(context, 'Fat (g)', '脂肪 (g)'),
            ].indexed)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: TextFormField(
                  controller: values[item.$1],
                  onTap: () => values[item.$1].selection = TextSelection(
                    baseOffset: 0,
                    extentOffset: values[item.$1].text.length,
                  ),
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  textInputAction: item.$1 == 3
                      ? TextInputAction.done
                      : TextInputAction.next,
                  decoration: InputDecoration(
                    labelText: item.$2,
                    suffixText: item.$1 == 0 ? 'kcal' : 'g',
                  ),
                  validator: (v) {
                    // Only calories are required; macros may stay
                    // blank (counted as 0) so logging stays easy.
                    if (item.$1 > 0 && (v == null || v.trim().isEmpty)) {
                      return null;
                    }
                    final x = double.tryParse(v ?? '');
                    return x == null ||
                            !x.isFinite ||
                            x < 0 ||
                            x > (item.$1 == 0 ? 100000 : 10000)
                        ? tr(context, 'Invalid number', '數值無效')
                        : null;
                  },
                ),
              ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(tr(context, 'Cancel', '取消')),
      ),
      FilledButton(
        onPressed: () {
          if (!form.currentState!.validate()) return;
          final n = values
              .map((c) => double.tryParse(c.text.trim()) ?? 0)
              .toList();
          Navigator.pop(
            context,
            FoodEntry(
              id: widget.existing?.id ?? const Uuid().v4(),
              day: widget.day,
              meal: meal,
              name: name.text,
              kcal: n[0],
              protein: n[1],
              carbs: n[2],
              fat: n[3],
            ),
          );
        },
        child: Text(
          tr(
            context,
            widget.existing == null ? 'Log it' : 'Save',
            widget.existing == null ? '記下來' : '儲存',
          ),
        ),
      ),
    ],
  );
}

class _TargetsDialog extends StatefulWidget {
  const _TargetsDialog({this.initial});
  final NutritionTargets? initial;
  @override
  State<_TargetsDialog> createState() => _TargetsDialogState();
}

class _TargetsDialogState extends State<_TargetsDialog> {
  final form = GlobalKey<FormState>();
  late final fields = [
    widget.initial?.kcal,
    widget.initial?.protein,
    widget.initial?.carbs,
    widget.initial?.fat,
  ].map((v) => TextEditingController(text: v == null ? '' : _n(v))).toList();
  @override
  void dispose() {
    for (final f in fields) {
      f.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
    title: Text(tr(context, 'Review & apply targets', '確認並套用目標')),
    content: Form(
      key: form,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              tr(
                context,
                'Review these estimates or enter your own targets. Nothing changes until you apply.',
                '確認估算結果或自行輸入目標，按下套用前不會變更。',
              ),
            ),
            for (final x in [
              tr(context, 'Energy (kcal)', '熱量 (kcal)'),
              tr(context, 'Protein (g)', '蛋白質 (g)'),
              tr(context, 'Carbs (g)', '碳水 (g)'),
              tr(context, 'Fat (g)', '脂肪 (g)'),
            ].indexed)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: TextFormField(
                  controller: fields[x.$1],
                  onTap: () => fields[x.$1].selection = TextSelection(
                    baseOffset: 0,
                    extentOffset: fields[x.$1].text.length,
                  ),
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  textInputAction: x.$1 == 3
                      ? TextInputAction.done
                      : TextInputAction.next,
                  decoration: InputDecoration(labelText: x.$2),
                  validator: (v) {
                    final n = double.tryParse(v ?? '');
                    return n == null ||
                            !n.isFinite ||
                            n < 0 ||
                            (x.$1 == 0 ? (n <= 0 || n > 20000) : n > 2000)
                        ? tr(context, 'Invalid target', '目標無效')
                        : null;
                  },
                ),
              ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(tr(context, 'Cancel', '取消')),
      ),
      FilledButton(
        onPressed: () {
          if (!form.currentState!.validate()) return;
          final v = fields.map((f) => double.parse(f.text)).toList();
          Navigator.pop(context, NutritionTargets(v[0], v[1], v[2], v[3]));
        },
        child: Text(tr(context, 'Apply', '套用')),
      ),
    ],
  );
}
