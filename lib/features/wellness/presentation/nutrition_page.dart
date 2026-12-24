import 'dart:async';

import 'phase_graph.dart';

import 'dart:convert';

import '../application/phase_plan.dart';
import '../data/weekly_plan.dart';
import '../../../core/today_art.dart';

import 'package:flutter/foundation.dart'
    show kIsWeb, defaultTargetPlatform, TargetPlatform, compute;
import 'package:mobile_scanner/mobile_scanner.dart';

import '../foods/catalog.dart';
import '../foods/barcode_lookup.dart';
import '../foods/food_search.dart';
import '../foods/label_ocr_scanner.dart';
import '../foods/recipe.dart';

import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../../core/forge_components.dart';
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

class NutritionCard extends StatelessWidget {
  const NutritionCard({
    super.key,
    required this.total,
    this.targets,
    required this.onWizard,
    required this.onManual,
    this.onRecent,
  });
  final NutritionTargets total;
  final NutritionTargets? targets;
  final VoidCallback onWizard, onManual;
  final VoidCallback? onRecent;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context), c = theme.colorScheme;
    final target = targets;
    final remaining = target == null ? null : target.kcal - total.kcal;
    return ForgePanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  tr(context, 'Nutrition', '營養'),
                  style: theme.textTheme.titleMedium,
                ),
              ),
              TextButton.icon(
                onPressed: onWizard,
                icon: const Icon(Icons.auto_awesome, size: 17),
                label: Text(tr(context, 'TDEE estimate', '估算每日消耗')),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              SizedBox(
                width: 106,
                height: 106,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    SizedBox.expand(
                      child: CircularProgressIndicator(
                        value: target == null
                            ? 0
                            : (total.kcal / target.kcal)
                                  .clamp(0.0, 1.0)
                                  .toDouble(),
                        strokeWidth: 7,
                        backgroundColor: c.outlineVariant,
                      ),
                    ),
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(_n(total.kcal), style: theme.textTheme.titleLarge),
                        Text('kcal', style: theme.textTheme.bodySmall),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tr(context, 'DAILY TARGET', '每日目標'),
                      style: theme.textTheme.bodySmall,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      target == null ? '—' : '${_n(target.kcal)} kcal',
                      style: theme.textTheme.titleLarge,
                    ),
                    const SizedBox(height: 8),
                    // The number beginners actually plan the next meal
                    // around, so it reads as a pill, not a footnote.
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          color:
                              (remaining != null && remaining < 0
                                      ? c.error
                                      : c.primary)
                                  .withValues(alpha: .14),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color:
                                (remaining != null && remaining < 0
                                        ? c.error
                                        : c.primary)
                                    .withValues(alpha: .45),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              remaining == null
                                  ? Icons.flag_outlined
                                  : remaining >= 0
                                  ? Icons.restaurant_outlined
                                  : Icons.warning_amber_outlined,
                              size: 16,
                              color: remaining != null && remaining < 0
                                  ? c.error
                                  : c.primary,
                            ),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                remaining == null
                                    ? tr(context, 'Set your target', '設定目標')
                                    : remaining >= 0
                                    ? '${_n(remaining)} ${tr(context, 'kcal left today', 'kcal 今日剩餘')}'
                                    : '${_n(-remaining)} ${tr(context, 'kcal over today', 'kcal 今日超出')}',
                                style: theme.textTheme.titleSmall?.copyWith(
                                  color: remaining != null && remaining < 0
                                      ? c.error
                                      : c.primary,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              for (final m in [
                (
                  tr(context, 'Protein', '蛋白質'),
                  total.protein,
                  target?.protein,
                  const Color(0xff60a5fa),
                ),
                (
                  tr(context, 'Carbs', '碳水'),
                  total.carbs,
                  target?.carbs,
                  const Color(0xfff87171),
                ),
                (
                  tr(context, 'Fat', '脂肪'),
                  total.fat,
                  target?.fat,
                  const Color(0xffeacc55),
                ),
              ].indexed) ...[
                if (m.$1 > 0) const SizedBox(width: 8),
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.all(9),
                    decoration: BoxDecoration(
                      color: m.$2.$4.withValues(alpha: .08),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: m.$2.$4.withValues(alpha: .25)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(m.$2.$1, style: theme.textTheme.bodySmall),
                        const SizedBox(height: 5),
                        Text(
                          '${_n(m.$2.$2)} g',
                          style: theme.textTheme.titleMedium?.copyWith(
                            color: theme.brightness == Brightness.dark
                                ? m.$2.$4
                                : c.onSurface,
                          ),
                        ),
                        Text(
                          m.$2.$3 == null ? '—' : '/ ${_n(m.$2.$3!)} g',
                          style: theme.textTheme.bodySmall,
                        ),
                        const SizedBox(height: 7),
                        LinearProgressIndicator(
                          value: m.$2.$3 == null || m.$2.$3 == 0
                              ? 0
                              : (m.$2.$2 / m.$2.$3!).clamp(0.0, 1.0).toDouble(),
                          color: m.$2.$4,
                          backgroundColor: c.outlineVariant,
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              if (onRecent != null) ...[
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: onRecent,
                    icon: const Icon(Icons.history, size: 18),
                    label: Text(tr(context, 'Recent', '最近')),
                  ),
                ),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: OutlinedButton.icon(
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
  const NutritionPage({super.key, required this.database, this.initialAction});
  final String? initialAction;
  final ForgeDatabase database;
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
  Future<void> _edit([FoodEntry? existing]) async {
    final result = await showDialog<FoodEntry>(
      context: context,
      builder: (_) => _FoodDialog(day: day, existing: existing),
    );
    if (!mounted || result == null) return;
    _save(() => repo.saveFood(result));
  }

  Future<void> _recent() async {
    final entries = repo.recentFoods();
    final chosen = await showDialog<FoodEntry>(
      context: context,
      builder: (_) => _RecentFoodDialog(entries: entries),
    );
    if (!mounted || chosen == null) return;
    final copy = FoodEntry(
      id: const Uuid().v4(),
      day: day,
      meal: chosen.meal,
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
    if (mounted && result != null) _save(() => repo.saveFood(result));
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

  void _save(VoidCallback action) {
    try {
      action();
      setState(() {});
    } catch (_) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            tr(context, 'Could not save. Check the values.', '無法儲存，請檢查數值。'),
          ),
        ),
      );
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

  Future<T?> panel<T>(
    String title,
    Widget Function(BuildContext, StateSetter) body,
  ) {
    return showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (c) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(c).bottom),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(title, style: Theme.of(c).textTheme.titleLarge),
                const SizedBox(height: 14),
                StatefulBuilder(builder: body),
              ],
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
            title: Text(label),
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
  }) => Padding(
    key: key,
    padding: const EdgeInsets.only(bottom: 12),
    child: TextFormField(
      initialValue: value,
      keyboardType: number
          ? const TextInputType.numberWithOptions(decimal: true)
          : TextInputType.text,
      decoration: InputDecoration(labelText: label),
      onChanged: change,
    ),
  );
  double? valid(String raw) {
    final x = double.tryParse(raw.trim().replaceAll(',', '.'));
    return x != null && x.isFinite && x >= 0 && x <= 100000 ? x : null;
  }

  String nutrient(String k) => t(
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
    final result = await panel<ForgeFood>(t('Search foods', '搜尋食品'), (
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
      final hits = query.trim().isEmpty
          ? FoodSearch.recentFirst(list).take(30)
          : FoodSearch.search(list, query).map((h) => h.food);
      final hasRecent = hits.any((f) => f.lastUsedAt != null);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: queryController,
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search),
              hintText: t('Name, brand or alias', '名稱、品牌或俗名'),
            ),
            onChanged: (v) => update(() => query = v),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final f in <FoodSource?>[null, ...FoodSource.values])
                  Padding(
                    padding: const EdgeInsets.only(right: 5),
                    child: ChoiceChip(
                      label: Text(f == null ? t('All', '全部') : source(f)),
                      selected: filter == f,
                      onSelected: (_) => update(() => filter = f),
                    ),
                  ),
              ],
            ),
          ),
          // 還沒輸入就不要顯示 No matches；有最近記錄就標「最近」，否則給提示。
          if (query.trim().isEmpty && hasRecent)
            Text(t('Recent', '最近'), style: Theme.of(c).textTheme.titleSmall)
          else if (query.trim().isEmpty)
            Text(
              t(
                'Type a food name to search, e.g. chicken or egg.',
                '輸入食品名稱搜尋，例如雞胸肉或雞蛋。',
              ),
            )
          else if (hits.isEmpty)
            Text(
              kIsWeb
                  ? t('No matches. You can create a food.', '查無資料，可新增食品。')
                  : t(
                      'No matches. Create a food or import Taiwan FDA from the menu.',
                      '查無資料。可建立食品或從選單匯入食藥署資料。',
                    ),
            ),
          TextButton.icon(
            onPressed: () async {
              final f = await review(db);
              if (c.mounted && f != null) Navigator.pop(c, f);
            },
            icon: const Icon(Icons.add),
            label: Text(t('Create food', '新增每 食品')),
          ),
          for (final f in hits)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(f.name),
              subtitle: Text(
                '${f.lastUsedAt == null ? '' : '${t('Recent', '最近')} · '}'
                '${source(f.source)} · ${f.kcal100g == null ? "—" : _n(f.kcal100g!)} kcal / 100 ${f.unit}',
              ),
              leading: IconButton(
                tooltip: t('Favorite', '收藏'),
                icon: Icon(library.starred(f) ? Icons.star : Icons.star_border),
                onPressed: () {
                  db.save(f, favorite: !library.starred(f));
                  update(() => library = db.library);
                  if (mounted) setState(() {});
                },
              ),
              trailing: PopupMenuButton<String>(
                itemBuilder: (_) => [
                  PopupMenuItem(value: 'edit', child: Text(t('Edit', '編輯'))),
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
              onTap: () async {
                final chosen = f.hasCore ? f : await review(db, initial: f);
                if (c.mounted && chosen != null) Navigator.pop(c, chosen);
              },
            ),
        ],
      );
    });
    queryController.dispose();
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
    final raw = [for (final k in keys) values?[k]?.toString() ?? ''];
    var serving =
        (scan?.parsed.servingGrams ?? initial?.servingGrams)?.toString() ?? '';
    final food = await panel<ForgeFood>(
      t('Review nutrition', '核對營養標示'),
      (c, update) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (scan != null) ...[
            SizedBox(
              height: 210,
              child: InteractiveViewer(child: Image.memory(scan.original)),
            ),
            Text(
              t(
                'Verify all values against the label before saving.',
                '儲存前請逐項核對標示及每份換算。',
              ),
            ),
            if (scan.parsed.uncertain || !scan.parsed.hasCore)
              Text(
                t('Check columns, units and missing fields.', '請核對欄位、單位與缺漏數值。'),
                style: TextStyle(color: Theme.of(c).colorScheme.error),
              ),
            ExpansionTile(
              title: Text(t('Detected text', '辨識原文')),
              children: [Text(scan.rawLines.join('\n'))],
            ),
          ],
          field(t('Food name', '食品名稱'), name, (v) => name = v, number: false),
          field(
            t('Barcode (optional)', '條碼（選填）'),
            barcode,
            (v) => barcode = v.trim(),
            number: false,
          ),
          Wrap(
            children: [
              for (final u in ['g', 'ml'])
                ChoiceChip(
                  label: Text(u),
                  selected: unit == u,
                  onSelected: (_) => update(() => unit = u),
                ),
              ChoiceChip(
                label: Text('100 $unit'),
                selected: !perServing,
                onSelected: (_) => update(() => perServing = false),
              ),
              ChoiceChip(
                label: Text(t('Per serving', '每份')),
                selected: perServing,
                onSelected: (_) => update(() => perServing = true),
              ),
            ],
          ),
          field(t('Servings per pack', '每包份數'), pack, (v) => pack = v),
          for (final (i, k) in keys.indexed)
            field(
              '${nutrient(k)} (${i == 0
                  ? "kcal"
                  : k == "sodiumMg"
                  ? "mg"
                  : "g"})${i < 4 ? " *" : ""}',
              raw[i],
              (v) => raw[i] = v,
            ),
          field(
            '${t('Serving size', '每份容量或重量')} ($unit)',
            serving,
            (v) => serving = v,
          ),
          if (error.isNotEmpty)
            Text(error, style: TextStyle(color: Theme.of(c).colorScheme.error)),
          FilledButton(
            onPressed: () {
              final owner = db.library.byCode(barcode);
              if (barcode.isNotEmpty &&
                  (!validBarcode(barcode) ||
                      owner != null && owner.dedupeKey != initial?.dedupeKey)) {
                update(
                  () =>
                      error = t('Invalid or assigned barcode', '條碼無效或已綁定其他食品'),
                );
                return;
              }
              final size = valid(serving) ?? 0;
              if (perServing && size <= 0 ||
                  pack.isNotEmpty && (valid(pack) ?? 0) <= 0) {
                update(
                  () => error = t('Check serving size and count', '請檢查每份大小及份數'),
                );
                return;
              }
              final n = raw.map((s) {
                final v = valid(s);
                return perServing && v != null ? v * 100 / size : v;
              }).toList();
              if (name.trim().isEmpty ||
                  n.take(4).contains(null) ||
                  (n.first ?? 0) > 1000 ||
                  n.skip(1).take(7).any((x) => (x ?? 0) > 100.01) ||
                  (n.last ?? 0) > 100000 ||
                  raw.any((v) => v.isNotEmpty && valid(v) == null) ||
                  (serving.isNotEmpty && (valid(serving) ?? 0) <= 0)) {
                update(
                  () => error = t(
                    'Check required fields and numbers',
                    '請檢查必填欄位與數值',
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
                  protein100g: n[1],
                  carbs100g: n[2],
                  fat100g: n[3],
                  fiber100g: n[4],
                  sugar100g: n[5],
                  saturatedFat100g: n[6],
                  transFat100g: n[7],
                  sodiumMg100g: n[8],
                  servingGrams: valid(serving),
                ),
              );
            },
            child: Text(t('Save food', '儲存食品')),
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

  Future<void> logFood(ForgeFood f, String meal) async {
    final catalog = await FoodCatalog.open(widget.database);
    if (!mounted) return;
    String weight = catalog.library.amount(f).toString();
    // Bumped only when a quick chip sets the amount, so the text field
    // re-reads its initial value without losing the cursor while typing.
    var amountRevision = 0;
    final entry = await panel<FoodEntry>(f.name, (c, update) {
      final grams = valid(weight) ?? 0.0;
      final n = f.nutrientsForGrams(grams);
      final serving = f.servingGrams;
      final quickAmounts = <double>[
        50,
        100,
        150,
        200,
        if (serving != null &&
            serving > 0 &&
            ![50.0, 100.0, 150.0, 200.0].contains(serving))
          serving,
      ];
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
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
                    visualDensity: VisualDensity.compact,
                    label: Text(
                      amount == serving
                          ? '${t('1 serving', '1 份')} · ${_n(amount)} ${f.unit}'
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
          DropdownButtonFormField<String>(
            initialValue: meal,
            items: [
              for (final m in WellnessRepository.meals)
                DropdownMenuItem(value: m, child: Text(_mealLabel(c, m))),
            ],
            onChanged: (v) => meal = v ?? meal,
          ),
          const SizedBox(height: 14),
          Text(
            [
              'kcal',
              'protein',
              'carbs',
              'fat',
            ].map((k) => '${nutrient(k)} ${_n(n[k]!)}').join('  ·  '),
          ),
          const SizedBox(height: 14),
          FilledButton(
            onPressed: grams <= 0
                ? null
                : () => Navigator.pop(
                    c,
                    FoodEntry(
                      id: const Uuid().v4(),
                      day: day,
                      meal: meal,
                      name: '${f.name} · ${_n(grams)} ${f.unit}',
                      kcal: n['kcal']!,
                      protein: n['protein']!,
                      carbs: n['carbs']!,
                      fat: n['fat']!,
                    ),
                  ),
            child: Text(t('Add to log', '加入紀錄')),
          ),
        ],
      );
    });
    if (mounted && entry != null) {
      _save(() {
        repo.saveFood(entry);
        catalog.save(f, portion: valid(weight));
        undoEntry(entry);
      });
    }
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

  Future<ForgeFood?> barcode(FoodCatalog db) async {
    String raw = '';
    String? value;
    while (mounted) {
      final action = await panel<String>(
        t('Barcode', '商品條碼'),
        (c, update) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (canScan)
              Wrap(
                children: [
                  FilledButton.icon(
                    icon: const Icon(Icons.camera_alt_outlined),
                    label: Text(t('Scan barcode', '掃描條碼')),
                    onPressed: () => Navigator.pop(c, 'camera'),
                  ),
                  TextButton.icon(
                    icon: const Icon(Icons.photo_outlined),
                    label: Text(t('Gallery', '相簿')),
                    onPressed: () => Navigator.pop(c, 'photo'),
                  ),
                ],
              ),
            field(
              t('Barcode number', '條碼數字'),
              raw,
              (v) => update(() => raw = v.trim()),
              number: false,
            ),
            if (raw.isNotEmpty && !validBarcode(raw))
              Text(
                t(
                  'Check EAN or UPC digits and checksum',
                  '請檢查 EAN 或 UPC 位數及檢查碼',
                ),
              ),
            FilledButton(
              onPressed: validBarcode(raw) ? () => Navigator.pop(c, raw) : null,
              child: Text(t('Look up', '查詢')),
            ),
            Text(
              t(
                'Only uncached codes go to Open Food Facts.',
                '僅在本機找不到商品時將條碼送至 Open Food Facts。',
              ),
            ),
          ],
        ),
      );
      if (!mounted || action == null) return null;
      value = action == 'camera'
          ? await Navigator.push<String>(
              context,
              MaterialPageRoute(builder: (_) => const _ScanCode()),
            )
          : action;
      if (!mounted || value == null) return null;
      if (value == 'manual') continue;
      if (value == 'photo') {
        try {
          final photo = await ImagePicker().pickImage(
            source: ImageSource.gallery,
          );
          if (photo == null) continue;
          value = await decodePhoto(await photo.readAsBytes())
              .timeout(const Duration(seconds: 15));
        } catch (_) {
          value = null;
        }
        if (!mounted) return null;
        if (value == null || !validBarcode(value)) {
          message(t('No valid barcode. Try typing it.', '未偵測到有效條碼，請手動輸入。'));
          continue;
        }
      }
      break;
    }
    if (!mounted || value == null) return null;
    var food = db.library.byCode(value);
    BarcodeStatus status = BarcodeStatus.incomplete;
    if (food == null) {
      message(t('Checking product…', '正在查詢商品…'));
      final result = await BarcodeLookup(cache: db).lookup(value);
      if (!mounted) return null;
      status = result.status;
      food = db.library.byCode(value);
    }
    if (food != null && food.hasCore && food.name.trim().isNotEmpty) {
      return food;
    }
    final choice = await menu(
      food != null
          ? t('Incomplete product', '商品資料不完整')
          : status == BarcodeStatus.offline
          ? t('Network unavailable', '網路連線失敗')
          : t('Product not found', '查無商品'),
      [t('Manual entry', '手動輸入'), if (canScan) t('Label OCR', '標示辨識')],
    );
    if (!mounted || choice == null) return null;
    return choice == 0
        ? review(db, code: value, initial: food)
        : scanLabel(db, code: value, initial: food);
  }

  Future<ForgeFood?> recipe(FoodCatalog db) async {
    final items = <(String, ForgeFood, String)>[];
    String name = '', weight = '', servings = '1';
    final result = await panel<ForgeFood>(t('Recipe builder', '食譜拆解'), (
      c,
      update,
    ) {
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
          FilledButton(
            onPressed: !ok
                ? null
                : () {
                    final n = calc.per100g;
                    Navigator.pop(
                      c,
                      ForgeFood(
                        id: const Uuid().v4(),
                        name: name.trim(),
                        source: FoodSource.custom,
                        servingGrams:
                            (valid(weight) ?? dish.rawWeightGrams) / portions,
                        kcal100g: n['kcal'],
                        protein100g: n['protein'],
                        carbs100g: n['carbs'],
                        fat100g: n['fat'],
                        fiber100g: n['fiber'],
                        sugar100g: n['sugar'],
                        saturatedFat100g: n['saturatedFat'],
                        transFat100g: n['transFat'],
                        sodiumMg100g: n['sodiumMg'],
                      ),
                    );
                  },
            child: Text(t('Save as food', '儲存為食品')),
          ),
        ],
      );
    });
    if (result != null) db.save(result);
    return result;
  }

  Future<void> add(int mode, [String meal = 'Breakfast']) => guard(() async {
    final db = await FoodCatalog.open(widget.database);
    if (!mounted) return;
    final Future<ForgeFood?> task = switch (mode) {
      1 => barcode(db),
      2 => scanLabel(db),
      3 => recipe(db),
      _ => pick(db),
    };
    final f = await task;
    if (mounted && f != null) await logFood(f, meal);
  });
  Future<void> options() async {
    final i = await menu(t('Nutrition tools', '營養工具'), [
      t('Manual entry', '手動記錄'),
      t('Recent foods', '最近食品'),
      t('Targets', '目標'),
      t('TDEE estimate', '估算每日消耗'),
      t('Copy meals', '複製餐點'),
      if (!kIsWeb) t('Import / update Taiwan FDA online', '連線匯入／更新食藥署資料'),
      t('Meal templates', '餐點範本'),
    ]);
    if (!mounted) return;
    switch (i) {
      case 0:
        await _edit();
      case 1:
        await _recent();
      case 5:
        if (kIsWeb) {
          await guard(_mealTemplates);
          return;
        }
        await guard(() async {
          final count = await (await FoodCatalog.open(widget.database))
              .refresh();
          if (mounted) message('${t("Imported", "已匯入")} $count');
        });
      case 2:
        await _targets();
      case 3:
        await _targets(wizard: true);
      case 4:
        await _copyDay();
      case 6:
        await guard(_mealTemplates);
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
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
              children: [
                if (busy) Text(t('In progress…', '處理中…')),

                Row(
                  children: [
                    Expanded(
                      child: Text(
                        MaterialLocalizations.of(context)
                            .formatMediumDate(date),
                        style: theme.textTheme.titleMedium,
                      ),
                    ),
                    for (final n in [-1, 1])
                      IconButton(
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
                      tooltip: t('Tools & database', '工具與資料庫'),
                      icon: const Icon(Icons.tune),
                    ),
                  ],
                ),
                TextButton.icon(
                  onPressed: busy ? null : () => guard(_mealTemplates),
                  icon: const Icon(Icons.bookmarks_outlined),
                  label: Text(t('Meal templates', '餐點範本')),
                ),
                Material(
                  color: box(12).color,
                  borderRadius: BorderRadius.circular(12),
                  child: ListTile(
                    dense: true,
                    leading: const Icon(Icons.search),
                    title: Text(t('Search foods', '搜尋食品')),
                    onTap: busy ? null : () => add(0),
                  ),
                ),
                const SizedBox(height: 9),
                Row(
                  children: [
                    for (final a in [
                      (Icons.qr_code_scanner, t('Barcode', '條碼'), 1),
                      if (canScan)
                        (
                          Icons.document_scanner_outlined,
                          t('Label OCR', '標示辨識'),
                          2,
                        ),
                      (Icons.rice_bowl_outlined, t('Recipe', '食譜'), 3),
                    ]) ...[
                      if (a.$3 > 1) const SizedBox(width: 8),
                      Expanded(
                        child: Container(
                          decoration: box(11),
                          child: InkWell(
                            onTap: busy ? null : () => add(a.$3),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 11),
                              child: Column(
                                children: [
                                  Icon(a.$1, color: c.primary, size: 20),
                                  const SizedBox(height: 6),
                                  Text(
                                    a.$2,
                                    style: theme.textTheme.bodySmall,
                                    textAlign: TextAlign.center,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                quick(),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: dark
                          ? const [Color(0xff222c1d), Color(0xff181e17)]
                          : [c.primaryContainer, c.surface],
                    ),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: c.primary.withValues(alpha: .24)),
                  ),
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
                                  t('Logged energy', '已記錄熱量'),
                                  style: theme.textTheme.bodySmall,
                                ),
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    _n(total.kcal),
                                    style: const TextStyle(
                                      fontSize: 35,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: -1.2,
                                    ),
                                  ),
                                ),
                                Text(
                                  goal == null
                                      ? 'kcal'
                                      : '/ ${_n(goal.kcal)} kcal',
                                  style: theme.textTheme.bodySmall,
                                ),
                                // The number the next meal is planned
                                // around: no mental subtraction needed.
                                if (goal != null) ...[
                                  const SizedBox(height: 8),
                                  Builder(
                                    builder: (_) {
                                      final left = goal.kcal - total.kcal;
                                      final over = left < 0;
                                      final tint = over ? c.error : c.primary;
                                      return Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                          vertical: 6,
                                        ),
                                        decoration: BoxDecoration(
                                          // Glassy lime wash over the hero
                                          // gradient; solid enough to read.
                                          color: tint.withValues(
                                            alpha: dark ? .16 : .12,
                                          ),
                                          borderRadius: BorderRadius.circular(
                                            999,
                                          ),
                                          border: Border.all(
                                            color: tint.withValues(alpha: .45),
                                          ),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(
                                              over
                                                  ? Icons.warning_amber_outlined
                                                  : Icons.restaurant_outlined,
                                              size: 15,
                                              color: tint,
                                            ),
                                            const SizedBox(width: 5),
                                            Flexible(
                                              child: Text(
                                                over
                                                    ? '${_n(-left)} ${t('kcal over today', 'kcal 今日超出')}'
                                                    : '${_n(left)} ${t('kcal left today', 'kcal 今日剩餘')}',
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: theme
                                                    .textTheme
                                                    .labelMedium
                                                    ?.copyWith(
                                                      color: tint,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                    ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      );
                                    },
                                  ),
                                ],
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
                            builder: (ctx, v, _) => CustomPaint(
                              painter: CitrusArt(v.clamp(0.0, 1.0).toDouble()),
                              child: SizedBox(
                                width: 110,
                                height: 90,
                                child: Center(
                                  child: Transform.translate(
                                    offset: const Offset(4, 0),
                                    child: SizedBox(
                                      width: 42,
                                      child: FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: Text(
                                          goal == null
                                              ? '—'
                                              : '${(v * 100).round()}%',
                                          style: const TextStyle(
                                            color: Color(0xfffff9e7),
                                            fontSize: 15,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const Divider(height: 23),
                      Row(
                        children: [
                          for (final m in [
                            (
                              t('Protein', '蛋白質'),
                              total.protein,
                              0xffb2ee61,
                              goal?.protein,
                            ),
                            (
                              t('Carbs', '碳水'),
                              total.carbs,
                              0xffe1b56b,
                              goal?.carbs,
                            ),
                            (t('Fat', '脂肪'), total.fat, 0xffa8baf9, goal?.fat),
                          ])
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Icon(
                                        Icons.circle,
                                        size: 7,
                                        color: Color(m.$3),
                                      ),
                                      const SizedBox(width: 5),
                                      Flexible(
                                        child: Text(
                                          m.$1,
                                          style: theme.textTheme.bodySmall,
                                        ),
                                      ),
                                    ],
                                  ),
                                  FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text(
                                      '${_n(m.$2)} g',
                                      style: const TextStyle(
                                        fontSize: 20,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                  if (m.$4 != null)
                                    FittedBox(
                                      fit: BoxFit.scaleDown,
                                      alignment: Alignment.centerLeft,
                                      child: Text(
                                        m.$4! - m.$2 >= 0
                                            ? '${_n(m.$4! - m.$2)} ${t('g left', 'g 剩餘')} · / ${_n(m.$4!)} g'
                                            : '${_n(m.$2 - m.$4!)} ${t('g over', 'g 超出')} · / ${_n(m.$4!)} g',
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(
                                              color: m.$2 > m.$4!
                                                  ? c.error
                                                  : null,
                                              fontWeight: m.$2 > m.$4!
                                                  ? FontWeight.w700
                                                  : null,
                                            ),
                                      ),
                                    ),
                                  Padding(
                                    padding: const EdgeInsets.only(
                                      top: 8,
                                      right: 9,
                                    ),
                                    child: LinearProgressIndicator(
                                      value: (m.$4 ?? 0) <= 0
                                          ? 0
                                          : (m.$2 / m.$4!)
                                                .clamp(0.0, 1.0)
                                                .toDouble(),
                                      color: Color(m.$3),
                                      backgroundColor: c.outlineVariant,
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                if (goal == null) ...[
                  const SizedBox(height: 16),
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
                          onPressed: busy ? null : () => _targets(wizard: true),
                          icon: const Icon(Icons.auto_awesome, size: 18),
                          label: Text(t('Create nutrition plan', '建立營養計畫')),
                        ),
                        TextButton(
                          onPressed: busy ? null : () => _targets(),
                          child: Text(t('Set targets manually', '手動設定目標')),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                PlanSummary(repo: repo, date: date, open: () => _targets()),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        t('Food log', '飲食紀錄'),
                        style: theme.textTheme.titleMedium,
                      ),
                    ),
                    TextButton(
                      onPressed: _recent,
                      child: Text(t('Recent', '最近')),
                    ),
                    TextButton(
                      onPressed: () => _edit(),
                      child: Text(t('Manual', '手動')),
                    ),
                  ],
                ),
                for (final m in WellnessRepository.meals)
                  Builder(
                    builder: (_) {
                      final list = foods.where((x) => x.meal == m).toList();
                      final key = '$day/$m';
                      final open = expandedMeals.contains(key);
                      double sum(double Function(FoodEntry) pick) =>
                          list.fold(0, (a, x) => a + pick(x));
                      return Card(
                        margin: const EdgeInsets.only(bottom: 9),
                        color: box(14).color,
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
                                padding: const EdgeInsets.only(left: 12),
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
                                                  add(0, m);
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
                                          padding: const EdgeInsets.symmetric(
                                            vertical: 14,
                                          ),
                                          child: Row(
                                            children: [
                                              // Meal glyph for fast scanning;
                                              // lime once the meal has food,
                                              // quiet while it is empty.
                                              Container(
                                                width: 34,
                                                height: 34,
                                                decoration: BoxDecoration(
                                                  color: list.isEmpty
                                                      ? c.surfaceContainerHigh
                                                      : c.primary.withValues(
                                                          alpha: .16,
                                                        ),
                                                  borderRadius:
                                                      BorderRadius.circular(10),
                                                ),
                                                child: Icon(
                                                  switch (m) {
                                                    'Breakfast' =>
                                                      Icons.egg_alt_outlined,
                                                    'Lunch' =>
                                                      Icons
                                                          .lunch_dining_outlined,
                                                    'Dinner' =>
                                                      Icons
                                                          .dinner_dining_outlined,
                                                    'Snack' =>
                                                      Icons.cookie_outlined,
                                                    'Pre-workout' =>
                                                      Icons.bolt_outlined,
                                                    'Post-workout' =>
                                                      Icons
                                                          .fitness_center_outlined,
                                                    _ =>
                                                      Icons.restaurant_outlined,
                                                  },
                                                  size: 18,
                                                  color: list.isEmpty
                                                      ? c.onSurfaceVariant
                                                      : c.primary,
                                                ),
                                              ),
                                              const SizedBox(width: 10),
                                              Flexible(
                                                child: Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  mainAxisSize:
                                                      MainAxisSize.min,
                                                  children: [
                                                    Text(
                                                      _mealLabel(context, m),
                                                      maxLines: 1,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                      style: const TextStyle(
                                                        fontWeight:
                                                            FontWeight.w700,
                                                        fontSize: 14,
                                                      ),
                                                    ),
                                                    Text(
                                                      list.isEmpty
                                                          ? t(
                                                              'Nothing yet · tap to add',
                                                              '尚未記錄 · 點按新增',
                                                            )
                                                          : t(
                                                              '${list.length} ${list.length == 1 ? 'item' : 'items'}',
                                                              '${list.length} 筆',
                                                            ),
                                                      maxLines: 1,
                                                      overflow:
                                                          TextOverflow.ellipsis,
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
                                    Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.end,
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          '${_n(sum((x) => x.kcal))} kcal',
                                          style: list.isEmpty
                                              ? theme.textTheme.bodySmall
                                              : theme.textTheme.titleSmall
                                                    ?.copyWith(
                                                      fontWeight:
                                                          FontWeight.w700,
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
                                            style: theme.textTheme.bodySmall
                                                ?.copyWith(
                                                  color: c.onSurfaceVariant,
                                                ),
                                          ),
                                      ],
                                    ),
                                    IconButton(
                                      onPressed: busy ? null : () => add(0, m),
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
                              duration: MediaQuery.disableAnimationsOf(context)
                                  ? Duration.zero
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
                                              alignment: Alignment.centerRight,
                                              padding: const EdgeInsets.only(
                                                right: 16,
                                              ),
                                              color: c.errorContainer,
                                              child: Row(
                                                mainAxisSize: MainAxisSize.min,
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
                                                      color: c.onErrorContainer,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                            onDismissed: (_) => _swipeDelete(f),
                                            child: ListTile(
                                              dense: true,
                                              contentPadding:
                                                  const EdgeInsets.only(
                                                    left: 12,
                                                  ),
                                              title: Text(f.name),
                                              subtitle: Text(
                                                '${_n(f.kcal)} kcal · P ${_n(f.protein)} · C ${_n(f.carbs)} · F ${_n(f.fat)}',
                                              ),
                                              onTap: () => _edit(f),
                                              trailing: IconButton(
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
                      );
                    },
                  ),
                ExpansionTile(
                  key: const PageStorageKey('nutrition-calorie-trend'),
                  title: Text(t('Calorie trend', '熱量趨勢')),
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
  @override
  Widget build(BuildContext context) {
    final matches = widget.entries
        .where((f) => f.name.toLowerCase().contains(query.trim().toLowerCase()))
        .toList();
    return AlertDialog(
      title: Text(tr(context, 'Recent foods', '最近食品')),
      content: SizedBox(
        width: 440,
        height: 360,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              decoration: InputDecoration(
                hintText: tr(context, 'Search logged foods', '搜尋已紀錄食品'),
                prefixIcon: const Icon(Icons.search),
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
                      padding: const EdgeInsets.all(12),
                      child: Text(
                        tr(
                          context,
                          'No matching foods. Log food manually first.',
                          '沒有符合食品，請先手動新增。',
                        ),
                      ),
                    ),
                  for (final f in matches)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(f.name),
                      subtitle: Text(
                        '${_n(f.kcal)} kcal · P ${_n(f.protein)} g',
                      ),
                      onTap: () => Navigator.pop(context, f),
                      trailing: const Icon(Icons.chevron_right),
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
  late String meal = widget.existing?.meal ?? 'Breakfast';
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
    title: Text(
      tr(
        context,
        widget.existing == null || widget.isCopy ? 'Add food' : 'Edit food',
        widget.existing == null || widget.isCopy ? '新增食品' : '編輯食品',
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
              decoration: InputDecoration(
                labelText: tr(context, 'Food name', '食品名稱'),
              ),
              validator: (v) => v == null || v.trim().isEmpty
                  ? tr(context, 'Required', '必填')
                  : null,
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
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
                    for (final multiplier in [0.5, 1.0, 1.5, 2.0])
                      ActionChip(
                        label: Text('× $multiplier'),
                        onPressed: () {
                          final original = widget.existing!;
                          final amounts = [
                            original.kcal,
                            original.protein,
                            original.carbs,
                            original.fat,
                          ];
                          for (var i = 0; i < values.length; i++) {
                            values[i].text = (amounts[i] * multiplier)
                                .toStringAsFixed(2);
                          }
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
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: InputDecoration(labelText: item.$2),
                  validator: (v) {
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
          final n = values.map((c) => double.parse(c.text)).toList();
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
        child: Text(tr(context, 'Save', '儲存')),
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
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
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
