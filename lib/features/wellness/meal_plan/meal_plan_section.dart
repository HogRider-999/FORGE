import 'package:material_ui/material_ui.dart';

import '../../../core/forge_components.dart';
import '../../../infrastructure/forge_database.dart';
import 'meal_plan.dart';

String _mealLabel(BuildContext context, String meal) =>
    tr(context, meal, switch (meal) {
      'Breakfast' => '早餐',
      'Lunch' => '午餐',
      'Dinner' => '晚餐',
      'Snack' => '點心',
      'Pre-workout' => '練前',
      'Post-workout' => '練後',
      _ => meal,
    });

/// Weekly meal plan, usable every week: switch weeks (this/next/any),
/// each week generated from that week's phase targets and saved
/// independently, single foods swappable, portions adjustable, a day
/// applies to its own date's log. Estimates are labelled; applying
/// only adds entries and deletes nothing.
class MealPlanSection extends StatefulWidget {
  const MealPlanSection({super.key, required this.database});
  final ForgeDatabase database;

  @override
  State<MealPlanSection> createState() => _MealPlanSectionState();
}

class _MealPlanSectionState extends State<MealPlanSection> {
  late final store = MealPlanStore(widget.database);
  late DateTime monday = mealPlanMonday(DateTime.now());
  MealPlanWeek? week;
  int weekday = DateTime.now().weekday;

  @override
  void initState() {
    super.initState();
    week = store.loadWeek(monday);
  }

  bool get zh => Localizations.localeOf(context).languageCode == 'zh';

  DateTime get selectedDate => monday.add(Duration(days: weekday - 1));
  bool get isThisWeek => monday == mealPlanMonday(DateTime.now());
  bool get isNextWeek =>
      monday == mealPlanMonday(DateTime.now()).add(const Duration(days: 7));

  void message(String value) {
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(value)));
    }
  }

  void goWeek(int deltaWeeks) {
    setState(() {
      monday = monday.add(Duration(days: 7 * deltaWeeks));
      week = store.loadWeek(monday);
    });
  }

  void generate() {
    final generated = store.generateForWeek(monday, zh: zh);
    if (generated == null) {
      message(
        tr(context, 'Set daily targets in Nutrition first.', '請先在飲食頁設定每日目標。'),
      );
      return;
    }
    setState(() => week = generated);
  }

  void copyLastWeek() {
    final copied = store.copyWeek(
      monday.subtract(const Duration(days: 7)),
      monday,
    );
    if (copied == null) {
      message(tr(context, 'No plan last week to copy.', '上週沒有菜單可複製。'));
      return;
    }
    setState(() => week = copied);
    message(tr(context, 'Copied last week\'s plan.', '已複製上週菜單。'));
  }

  void updateDay(MealPlanDay day) {
    final current = week;
    if (current == null) return;
    final next = current.replaceDay(day);
    store.saveWeek(next);
    setState(() => week = next);
  }

  Future<void> applyToDate() async {
    final current = week;
    if (current == null) return;
    final day = current.dayFor(weekday);
    if (day.items.isEmpty) return;
    final dateKey = WellnessRepository.dateKey(selectedDate);
    final isToday = dateKey == WellnessRepository.dateKey(DateTime.now());
    final existing = WellnessRepository(widget.database).foods(dateKey).length;
    final approved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          isToday
              ? tr(ctx, 'Add to today?', '加入今天？')
              : tr(ctx, 'Add to $dateKey?', '加入 $dateKey？'),
        ),
        content: Text(
          tr(
            ctx,
            'Adds ${day.items.length} foods to that day\'s log'
                '${existing == 0 ? '' : ' (already has $existing)'}. Nothing is deleted.',
            '將 ${day.items.length} 項食物加入該日紀錄'
                '${existing == 0 ? '' : '（已有 $existing 項）'}，不會刪除任何紀錄。',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(tr(ctx, 'Cancel', '取消')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(tr(ctx, 'Add', '加入')),
          ),
        ],
      ),
    );
    if (!mounted || approved != true) return;
    final added = store.applyItems(day.items, dateKey);
    message(
      isToday
          ? tr(context, 'Added $added foods to today.', '已加入 $added 項食物到今天。')
          : tr(
              context,
              'Added $added foods to $dateKey.',
              '已加入 $added 項食物到 $dateKey。',
            ),
    );
  }

  Future<void> swapItem(MealPlanDay day, MealPlanItem item) async {
    final options = mealSwapOptions(item, zh: zh).take(12).toList();
    final picked = await showModalBottomSheet<MealPlanItem>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          children: [
            Text(
              tr(ctx, 'Swap ${item.name}', '更換 ${item.name}'),
              style: Theme.of(ctx).textTheme.titleMedium,
            ),
            const SizedBox(height: 4),
            Text(
              tr(
                ctx,
                'Portioned to about the same kcal. Estimates.',
                '份量約同熱量，數值為估算。',
              ),
              style: Theme.of(ctx).textTheme.bodySmall
                  ?.copyWith(color: Theme.of(ctx).colorScheme.onSurfaceVariant),
            ),
            for (final option in options)
              ListTile(
                contentPadding: EdgeInsets.zero,
                minTileHeight: 52,
                title: Text(
                  option.grams == null
                      ? option.name
                      : '${option.name} · ${option.grams!.round()} g',
                ),
                subtitle: Text(
                  '${option.kcal.round()} kcal · P ${option.protein.round()} · '
                  'C ${option.carbs.round()} · F ${option.fat.round()}',
                  style: const TextStyle(
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
                onTap: () => Navigator.pop(ctx, option),
              ),
          ],
        ),
      ),
    );
    if (picked == null || !mounted) return;
    final items = [...day.items];
    items[items.indexOf(item)] = picked;
    updateDay(MealPlanDay(weekday: day.weekday, items: items));
  }

  String _weekLabel(BuildContext context) {
    final end = monday.add(const Duration(days: 6));
    String md(DateTime d) => '${d.month}/${d.day}';
    final range = '${md(monday)}–${md(end)}';
    if (isThisWeek) return tr(context, 'This week · $range', '本週 · $range');
    if (isNextWeek) return tr(context, 'Next week · $range', '下週 · $range');
    return range;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final current = week;
    final day = current?.dayFor(weekday);
    final weekdayLabels = zh
        ? ['一', '二', '三', '四', '五', '六', '日']
        : ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    final hasLastWeek = store.hasWeek(monday.subtract(const Duration(days: 7)));
    return ForgePanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  tr(context, 'Meal plan', '一週菜單'),
                  style: theme.textTheme.titleMedium,
                ),
              ),
              if (current != null)
                TextButton.icon(
                  onPressed: generate,
                  icon: const Icon(Icons.refresh, size: 18),
                  label: Text(tr(context, 'Regenerate', '重新產生')),
                ),
            ],
          ),
          Text(
            tr(
              context,
              'Built on-device from your targets, frequent foods and Taiwan staples. Values are estimates.',
              '依你的目標、常吃食物與台灣常備食材在本機組合，數值為估算。',
            ),
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              height: 1.45,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              IconButton(
                tooltip: tr(context, 'Previous week', '上一週'),
                icon: const Icon(Icons.chevron_left),
                onPressed: () => goWeek(-1),
              ),
              Expanded(
                child: Text(
                  _weekLabel(context),
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              IconButton(
                tooltip: tr(context, 'Next week', '下一週'),
                icon: const Icon(Icons.chevron_right),
                onPressed: () => goWeek(1),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (current == null || day == null) ...[
            FilledButton.icon(
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
              ),
              onPressed: generate,
              icon: const Icon(Icons.restaurant_menu_outlined),
              label: Text(tr(context, 'Generate week', '產生一週菜單')),
            ),
            if (hasLastWeek) ...[
              const SizedBox(height: 8),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                ),
                onPressed: copyLastWeek,
                icon: const Icon(Icons.copy_outlined, size: 18),
                label: Text(tr(context, 'Copy last week', '複製上週')),
              ),
            ],
          ] else ...[
            Wrap(
              spacing: 6,
              children: [
                for (var d = 1; d <= 7; d++)
                  ChoiceChip(
                    label: Text(weekdayLabels[d - 1]),
                    selected: weekday == d,
                    onSelected: (_) => setState(() => weekday = d),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              tr(
                context,
                '${day.totals.kcal.round()} / ${current.targets.kcal.round()} kcal · '
                    'protein ${day.totals.protein.round()} / ${current.targets.protein.round()} g (est.)',
                '${day.totals.kcal.round()} / ${current.targets.kcal.round()} kcal · '
                    '蛋白質 ${day.totals.protein.round()} / ${current.targets.protein.round()} g（估算）',
              ),
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            const SizedBox(height: 4),
            for (final meal in WellnessRepository.meals)
              if (day.items.any((i) => i.meal == meal)) ...[
                Padding(
                  padding: const EdgeInsets.only(top: 10, bottom: 2),
                  child: Text(
                    _mealLabel(context, meal),
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
                for (final item in day.items.where((i) => i.meal == meal))
                  _itemRow(context, day, item),
              ],
            if (day.items.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  tr(
                    context,
                    'No foods this day. Regenerate to refill.',
                    '這天沒有食物，重新產生可補回。',
                  ),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            const SizedBox(height: 12),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
              ),
              onPressed: day.items.isEmpty ? null : applyToDate,
              icon: const Icon(Icons.add_task_outlined),
              label: Text(
                selectedDate ==
                        DateTime(
                          DateTime.now().year,
                          DateTime.now().month,
                          DateTime.now().day,
                        )
                    ? tr(context, 'Add this day to today', '把這天加入今天')
                    : tr(
                        context,
                        'Add to ${WellnessRepository.dateKey(selectedDate)}',
                        '加入 ${WellnessRepository.dateKey(selectedDate)}',
                      ),
              ),
            ),
            if (hasLastWeek)
              TextButton.icon(
                style: TextButton.styleFrom(
                  minimumSize: const Size.fromHeight(44),
                ),
                onPressed: copyLastWeek,
                icon: const Icon(Icons.copy_outlined, size: 18),
                label: Text(tr(context, 'Copy last week instead', '改用複製上週')),
              ),
          ],
        ],
      ),
    );
  }

  Widget _itemRow(BuildContext context, MealPlanDay day, MealPlanItem item) {
    final theme = Theme.of(context);
    final index = day.items.indexOf(item);
    void replace(MealPlanItem? next) {
      final items = [...day.items];
      if (next == null) {
        items.removeAt(index);
      } else {
        items[index] = next;
      }
      updateDay(MealPlanDay(weekday: day.weekday, items: items));
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.grams == null
                      ? item.name
                      : '${item.name} · ${item.grams!.round()} g',
                  style: theme.textTheme.bodyMedium,
                ),
                Text(
                  '${item.kcal.round()} kcal · P ${item.protein.round()} · '
                  'C ${item.carbs.round()} · F ${item.fat.round()}'
                  '${item.estimated ? tr(context, ' · est.', ' · 估算') : ''}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: tr(context, 'Swap food', '換食物'),
            icon: const Icon(Icons.swap_horiz, size: 18),
            onPressed: () => swapItem(day, item),
          ),
          IconButton(
            tooltip: tr(context, 'Smaller portion', '份量減少'),
            icon: const Icon(Icons.remove, size: 18),
            onPressed: () => replace(item.scaled(0.8)),
          ),
          IconButton(
            tooltip: tr(context, 'Larger portion', '份量增加'),
            icon: const Icon(Icons.add, size: 18),
            onPressed: () => replace(item.scaled(1.25)),
          ),
          IconButton(
            tooltip: tr(context, 'Remove', '移除'),
            icon: const Icon(Icons.close, size: 18),
            onPressed: () => replace(null),
          ),
        ],
      ),
    );
  }
}
