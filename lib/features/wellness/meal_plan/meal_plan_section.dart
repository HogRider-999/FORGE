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

/// One-week meal frame against today's phase targets. Estimates are
/// labelled; applying copies foods into today's log and deletes nothing.
class MealPlanSection extends StatefulWidget {
  const MealPlanSection({super.key, required this.database});
  final ForgeDatabase database;

  @override
  State<MealPlanSection> createState() => _MealPlanSectionState();
}

class _MealPlanSectionState extends State<MealPlanSection> {
  late final store = MealPlanStore(widget.database);
  MealPlanWeek? week;
  int weekday = DateTime.now().weekday;

  @override
  void initState() {
    super.initState();
    week = store.load();
  }

  bool get zh => Localizations.localeOf(context).languageCode == 'zh';

  void message(String value) {
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(value)));
    }
  }

  void generate() {
    final generated = store.generateForToday(zh: zh);
    if (generated == null) {
      message(
        tr(context, 'Set daily targets in Nutrition first.', '請先在飲食頁設定每日目標。'),
      );
      return;
    }
    setState(() => week = generated);
  }

  void updateDay(MealPlanDay day) {
    final current = week;
    if (current == null) return;
    final next = current.replaceDay(day);
    store.save(next);
    setState(() => week = next);
  }

  Future<void> applyToday() async {
    final current = week;
    if (current == null) return;
    final day = current.dayFor(weekday);
    if (day.items.isEmpty) return;
    final today = WellnessRepository.dateKey(DateTime.now());
    final existing = WellnessRepository(widget.database).foods(today).length;
    final approved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr(ctx, 'Add to today?', '加入今天？')),
        content: Text(
          tr(
            ctx,
            'Adds ${day.items.length} foods to today\'s log'
                '${existing == 0 ? '' : ' (today already has $existing)'}. Nothing is deleted.',
            '將 ${day.items.length} 項食物加入今天的紀錄'
                '${existing == 0 ? '' : '（今天已有 $existing 項）'}，不會刪除任何紀錄。',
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
    final added = store.applyItems(day.items, today);
    message(
      tr(
        context,
        'Added $added foods to today. See them in Nutrition.',
        '已加入 $added 項食物到今天，可在飲食頁查看。',
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final current = week;
    final day = current?.dayFor(weekday);
    final weekdayLabels = zh
        ? ['一', '二', '三', '四', '五', '六', '日']
        : ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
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
          const SizedBox(height: 12),
          if (current == null || day == null)
            FilledButton.icon(
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
              ),
              onPressed: generate,
              icon: const Icon(Icons.restaurant_menu_outlined),
              label: Text(tr(context, 'Generate week', '產生一週菜單')),
            )
          else ...[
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
              onPressed: day.items.isEmpty ? null : applyToday,
              icon: const Icon(Icons.add_task_outlined),
              label: Text(tr(context, 'Add this day to today', '把這天加入今天')),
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
