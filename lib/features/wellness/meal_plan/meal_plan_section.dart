import 'package:material_ui/material_ui.dart';

import '../../../core/forge_components.dart';
import '../../../infrastructure/forge_database.dart';
import '../data/weekly_plan.dart';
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

const _tabular = [FontFeature.tabularFigures()];

/// Weekly meal plan, usable every week: a 7-day kcal overview against
/// the daily target (tap a day to open it), week switching with a
/// back-to-this-week shortcut, each week generated from that week's
/// phase targets and saved independently, single foods swappable,
/// portions adjustable, a day applies to its own date's log.
/// Estimates are labelled; applying only adds entries and deletes
/// nothing. Regenerating or copying a new plan replaces the shown
/// week directly (no confirmation step); a SnackBar offers Undo to
/// restore the previous week.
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
  bool get isLastWeek =>
      monday ==
      mealPlanMonday(DateTime.now()).subtract(const Duration(days: 7));
  bool get selectedIsToday =>
      WellnessRepository.dateKey(selectedDate) ==
      WellnessRepository.dateKey(DateTime.now());

  List<String> get weekdayLabels => zh
      ? const ['一', '二', '三', '四', '五', '六', '日']
      : const ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

  /// `12/28（週一）` / `Mon 12/28`.
  String dateLabel(DateTime date) => zh
      ? '${date.month}/${date.day}（週${weekdayLabels[date.weekday - 1]}）'
      : '${weekdayLabels[date.weekday - 1]} ${date.month}/${date.day}';

  void message(String value) {
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(value)));
    }
  }

  /// A new plan just replaced [previous] for the week starting
  /// [replacedMonday]: say so and offer Undo, which restores the
  /// previous week exactly (adjustments included). Undo writes to
  /// the store even if the user has since switched weeks; the shown
  /// week only refreshes when it is still that week.
  void messageReplaced(
    String value, {
    required MealPlanWeek previous,
    required DateTime replacedMonday,
  }) {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context)..clearSnackBars();
    messenger.showSnackBar(
      SnackBar(
        content: Text(value),
        action: SnackBarAction(
          label: tr(context, 'Undo', '復原'),
          onPressed: () {
            store.saveWeek(previous);
            if (mounted && monday == replacedMonday) {
              setState(() => week = previous);
            }
          },
        ),
      ),
    );
  }

  void goWeek(int deltaWeeks) {
    setState(() {
      monday = monday.add(Duration(days: 7 * deltaWeeks));
      week = store.loadWeek(monday);
    });
  }

  void backToThisWeek() {
    setState(() {
      monday = mealPlanMonday(DateTime.now());
      weekday = DateTime.now().weekday;
      week = store.loadWeek(monday);
    });
  }

  /// Regenerate / copy replace the shown week directly, including
  /// any portion and swap adjustments — Andrew asked for the new
  /// plan to just take over, no confirmation step. The SnackBar
  /// Undo restores the replaced week.
  void generate() {
    final previous = week;
    final replacedMonday = monday;
    final generated = store.generateForWeek(monday, zh: zh);
    if (generated == null) {
      message(
        tr(context, 'Set daily targets in Nutrition first.', '請先在飲食頁設定每日目標。'),
      );
      return;
    }
    setState(() => week = generated);
    if (previous != null) {
      messageReplaced(
        tr(context, 'New plan replaced this week.', '新菜單已取代這週。'),
        previous: previous,
        replacedMonday: replacedMonday,
      );
    }
  }

  void copyLastWeek() {
    final previous = week;
    final replacedMonday = monday;
    final copied = store.copyWeek(
      monday.subtract(const Duration(days: 7)),
      monday,
    );
    if (copied == null) {
      message(tr(context, 'No plan last week to copy.', '上週沒有菜單可複製。'));
      return;
    }
    setState(() => week = copied);
    if (previous == null) {
      message(tr(context, 'Copied last week\'s plan.', '已複製上週菜單。'));
    } else {
      messageReplaced(
        tr(context, 'Last week\'s plan replaced this week.', '上週菜單已取代這週。'),
        previous: previous,
        replacedMonday: replacedMonday,
      );
    }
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
    final existing = WellnessRepository(widget.database).foods(dateKey).length;
    final totals = day.totals;
    final approved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          selectedIsToday
              ? tr(
                  ctx,
                  'Add to today, ${dateLabel(selectedDate)}?',
                  '加入今天 ${dateLabel(selectedDate)}？',
                )
              : tr(
                  ctx,
                  'Add to ${dateLabel(selectedDate)}?',
                  '加入 ${dateLabel(selectedDate)}？',
                ),
        ),
        content: Text(
          tr(
            ctx,
            '${day.items.length} foods · ${totals.kcal.round()} kcal · '
                'protein ${totals.protein.round()} g (est.)\n'
                '${existing == 0 ? 'Nothing logged that day yet.' : 'That day already has $existing ${existing == 1 ? 'entry' : 'entries'}; this adds on top.'} '
                'Nothing is deleted.',
            '共 ${day.items.length} 項 · ${totals.kcal.round()} kcal · '
                '蛋白質 ${totals.protein.round()} g（估算）\n'
                '${existing == 0 ? '該日目前沒有紀錄。' : '該日已有 $existing 項紀錄，將加在既有紀錄之上。'}'
                '不會刪除任何紀錄。',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(tr(ctx, 'Cancel', '取消')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(
              tr(
                ctx,
                'Add ${day.items.length} foods',
                '加入 ${day.items.length} 項',
              ),
            ),
          ),
        ],
      ),
    );
    if (!mounted || approved != true) return;
    final added = store.applyItems(day.items, dateKey);
    message(
      selectedIsToday
          ? tr(context, 'Added $added foods to today.', '已加入 $added 項食物到今天。')
          : tr(
              context,
              'Added $added foods to ${dateLabel(selectedDate)}.',
              '已加入 $added 項食物到 ${dateLabel(selectedDate)}。',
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
                  style: const TextStyle(fontFeatures: _tabular),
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
    if (isLastWeek) return tr(context, 'Last week · $range', '上週 · $range');
    return range;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final current = week;
    final day = current?.dayFor(weekday);
    final hasLastWeek = store.hasWeek(monday.subtract(const Duration(days: 7)));
    return ForgePanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            tr(context, 'Meal plan', '一週菜單'),
            style: theme.textTheme.titleMedium,
          ),
          const SizedBox(height: 2),
          Text(
            tr(
              context,
              'Built on-device from your targets and frequent foods. Values are estimates.',
              '依你的目標與常吃食物在本機組合，數值為估算。',
            ),
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              height: 1.45,
            ),
          ),
          const SizedBox(height: 6),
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
                    fontFeatures: _tabular,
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
          if (!isThisWeek)
            Align(
              child: TextButton.icon(
                style: TextButton.styleFrom(minimumSize: const Size(0, 44)),
                onPressed: backToThisWeek,
                icon: const Icon(Icons.today_outlined, size: 18),
                label: Text(tr(context, 'Back to this week', '回到本週')),
              ),
            ),
          const SizedBox(height: 6),
          if (current == null || day == null)
            _emptyState(context, hasLastWeek: hasLastWeek)
          else ...[
            _weekOverview(context, current),
            const SizedBox(height: 14),
            _dayHeader(context, current, day),
            const SizedBox(height: 2),
            for (final meal in WellnessRepository.meals)
              if (day.items.any((i) => i.meal == meal))
                _mealGroup(context, day, meal),
            if (day.items.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 14),
                child: Text(
                  tr(
                    context,
                    'No foods this day. Regenerate below to refill the week, or pick another day above.',
                    '這天沒有食物。用下方「重新產生」補回整週，或點上方其他天。',
                  ),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    height: 1.45,
                  ),
                ),
              ),
            const SizedBox(height: 14),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
              ),
              onPressed: day.items.isEmpty ? null : applyToDate,
              icon: const Icon(Icons.add_task_outlined),
              label: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  selectedIsToday
                      ? tr(
                          context,
                          'Add to today · ${dateLabel(selectedDate)}',
                          '加入今天 · ${dateLabel(selectedDate)}',
                        )
                      : tr(
                          context,
                          'Add to ${dateLabel(selectedDate)}',
                          '加入 ${dateLabel(selectedDate)}',
                        ),
                  maxLines: 1,
                ),
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 48),
                  ),
                  onPressed: generate,
                  icon: const Icon(Icons.refresh, size: 18),
                  label: Text(tr(context, 'Regenerate', '重新產生')),
                ),
                if (hasLastWeek)
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 48),
                    ),
                    onPressed: copyLastWeek,
                    icon: const Icon(Icons.copy_outlined, size: 18),
                    label: Text(tr(context, 'Copy last week', '複製上週')),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _emptyState(BuildContext context, {required bool hasLastWeek}) {
    final theme = Theme.of(context);
    final repo = WellnessRepository(widget.database);
    final hasTargets = [
      for (var i = 0; i < 7; i++)
        repo.targetsForDay(monday.add(Duration(days: i))),
    ].any((t) => t != null);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 6),
        Text(
          tr(context, 'No plan for this week yet', '這週還沒有菜單'),
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          hasTargets
              ? tr(
                  context,
                  'Generate a week, then adjust portions or swap foods day by day before adding a day to its log.',
                  '產生一週後，可逐日調整份量、換食物，再把某天加入該日紀錄。',
                )
              : tr(
                  context,
                  'Set daily kcal and protein targets in Nutrition first — the plan is built from them, with no invented numbers.',
                  '請先在飲食頁設定每日熱量與蛋白質目標，菜單會依目標組合，不會捏造數字。',
                ),
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
            height: 1.45,
          ),
        ),
        const SizedBox(height: 12),
        FilledButton.icon(
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
          onPressed: hasTargets ? generate : null,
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
      ],
    );
  }

  /// Seven tappable day columns: kcal bar against the target line
  /// (excess above the line is red), kcal and protein under each bar.
  Widget _weekOverview(BuildContext context, MealPlanWeek current) {
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    final target = current.targets.kcal;
    final maxKcal = [
      target,
      for (final d in current.days) d.totals.kcal,
    ].reduce((a, b) => a > b ? a : b);
    final scale = maxKcal <= 0 ? 1.0 : maxKcal * 1.04;
    const barHeight = 54.0;
    final targetY = target <= 0 ? barHeight : barHeight * target / scale;
    final today = DateTime.now();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                tr(context, 'Daily kcal vs target', '每日熱量 vs 目標'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: c.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerRight,
                child: Text(
                  tr(
                    context,
                    'Target ${target.round()} kcal',
                    '目標 ${target.round()} kcal',
                  ),
                  maxLines: 1,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: c.onSurfaceVariant,
                    fontFeatures: _tabular,
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var d = 1; d <= 7; d++)
              Expanded(
                child: Builder(
                  builder: (context) {
                    final planDay = current.dayFor(d);
                    final totals = planDay.totals;
                    final date = monday.add(Duration(days: d - 1));
                    final isToday =
                        WellnessRepository.dateKey(date) ==
                        WellnessRepository.dateKey(today);
                    final selected = weekday == d;
                    final within = totals.kcal <= target ? totals.kcal : target;
                    final excess = totals.kcal > target
                        ? totals.kcal - target
                        : 0.0;
                    double h(double v) => v <= 0
                        ? 0
                        : (barHeight * v / scale).clamp(3, barHeight);
                    return Semantics(
                      button: true,
                      selected: selected,
                      label: tr(
                        context,
                        '${dateLabel(date)}${isToday ? ', today' : ''}, '
                            '${totals.kcal.round()} kcal, protein ${totals.protein.round()} g',
                        '${dateLabel(date)}${isToday ? '，今天' : ''}，'
                            '${totals.kcal.round()} kcal，蛋白質 ${totals.protein.round()} g',
                      ),
                      child: InkWell(
                        key: ValueKey('meal-plan-day-$d'),
                        borderRadius: BorderRadius.circular(10),
                        onTap: () => setState(() => weekday = d),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            vertical: 6,
                            horizontal: 2,
                          ),
                          decoration: BoxDecoration(
                            color: selected
                                ? c.surfaceContainerHigh
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: selected
                                  ? c.outlineVariant
                                  : Colors.transparent,
                            ),
                          ),
                          child: Column(
                            children: [
                              Text(
                                weekdayLabels[d - 1],
                                maxLines: 1,
                                softWrap: false,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: isToday
                                      ? c.primary
                                      : c.onSurfaceVariant,
                                  fontWeight: selected || isToday
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                ),
                              ),
                              Text(
                                '${date.day}',
                                maxLines: 1,
                                softWrap: false,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: isToday
                                      ? c.primary
                                      : c.onSurfaceVariant,
                                  fontWeight: isToday
                                      ? FontWeight.w700
                                      : FontWeight.w400,
                                  fontFeatures: _tabular,
                                ),
                              ),
                              const SizedBox(height: 3),
                              SizedBox(
                                height: 5,
                                child: isToday
                                    ? Container(
                                        width: 5,
                                        height: 5,
                                        decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          color: c.primary,
                                        ),
                                      )
                                    : null,
                              ),
                              const SizedBox(height: 5),
                              SizedBox(
                                height: barHeight,
                                child: Stack(
                                  alignment: Alignment.bottomCenter,
                                  children: [
                                    Container(
                                      width: 16,
                                      height: barHeight,
                                      decoration: BoxDecoration(
                                        color: c.outlineVariant.withValues(
                                          alpha: .4,
                                        ),
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                    ),
                                    if (within > 0)
                                      Container(
                                        width: 16,
                                        height: h(within),
                                        decoration: BoxDecoration(
                                          color: c.primary.withValues(
                                            alpha: selected ? 1 : .5,
                                          ),
                                          borderRadius: BorderRadius.circular(
                                            4,
                                          ),
                                        ),
                                      ),
                                    if (excess > 0)
                                      Positioned(
                                        bottom: h(within),
                                        child: Container(
                                          width: 16,
                                          height: h(excess),
                                          decoration: BoxDecoration(
                                            color: c.error.withValues(
                                              alpha: selected ? 1 : .65,
                                            ),
                                            borderRadius:
                                                const BorderRadius.vertical(
                                                  top: Radius.circular(4),
                                                ),
                                          ),
                                        ),
                                      ),
                                    if (target > 0)
                                      Positioned(
                                        left: 0,
                                        right: 0,
                                        bottom: targetY,
                                        child: Container(
                                          height: 1,
                                          color: c.onSurfaceVariant.withValues(
                                            alpha: .75,
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 5),
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  '${totals.kcal.round()}',
                                  maxLines: 1,
                                  softWrap: false,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    fontWeight: selected
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                    fontFeatures: _tabular,
                                  ),
                                ),
                              ),
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  'P ${totals.protein.round()}',
                                  maxLines: 1,
                                  softWrap: false,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: c.onSurfaceVariant,
                                    fontFeatures: _tabular,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
          ],
        ),
      ],
    );
  }

  Widget _dayHeader(
    BuildContext context,
    MealPlanWeek current,
    MealPlanDay day,
  ) {
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    final totals = day.totals;
    final targets = current.targets;
    final pct = targets.kcal <= 0
        ? null
        : (totals.kcal / targets.kcal * 100).round();
    final over = targets.kcal > 0 && totals.kcal > targets.kcal;
    String macro(String en, String zhLabel, double v, double goal) =>
        '${tr(context, en, zhLabel)} ${v.round()}/${goal.round()} g';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Expanded(
              child: Text(
                selectedIsToday
                    ? tr(
                        context,
                        '${dateLabel(selectedDate)} · Today',
                        '${dateLabel(selectedDate)} · 今天',
                      )
                    : dateLabel(selectedDate),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerRight,
                child: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: '${totals.kcal.round()}',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: over ? c.error : null,
                          fontFeatures: _tabular,
                        ),
                      ),
                      TextSpan(
                        text:
                            ' / ${targets.kcal.round()} kcal'
                            '${pct == null ? '' : ' · $pct%'}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: c.onSurfaceVariant,
                          fontFeatures: _tabular,
                        ),
                      ),
                    ],
                  ),
                  maxLines: 1,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        if (targets.kcal > 0)
          LinearProgressIndicator(
            value: (totals.kcal / targets.kcal).clamp(0.0, 1.0).toDouble(),
            minHeight: 5,
            color: over ? c.error : c.primary,
            backgroundColor: c.outlineVariant.withValues(alpha: .55),
            borderRadius: BorderRadius.circular(6),
          ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 12,
          runSpacing: 2,
          children: [
            Text(
              macro('Protein', '蛋白質', totals.protein, targets.protein),
              style: theme.textTheme.bodySmall?.copyWith(
                color: totals.protein >= targets.protein
                    ? c.primary
                    : c.onSurfaceVariant,
                fontWeight: totals.protein >= targets.protein
                    ? FontWeight.w600
                    : FontWeight.w400,
                fontFeatures: _tabular,
              ),
            ),
            for (final (en, zhLabel, v, goal) in [
              ('Carbs', '碳水', totals.carbs, targets.carbs),
              ('Fat', '脂肪', totals.fat, targets.fat),
            ])
              Text(
                macro(en, zhLabel, v, goal),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: c.onSurfaceVariant,
                  fontFeatures: _tabular,
                ),
              ),
            Text(
              tr(context, 'est.', '估算'),
              style: theme.textTheme.bodySmall?.copyWith(
                color: c.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _mealGroup(BuildContext context, MealPlanDay day, String meal) {
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    final items = day.items.where((i) => i.meal == meal).toList();
    final kcal = items.fold(0.0, (s, i) => s + i.kcal);
    final protein = items.fold(0.0, (s, i) => s + i.protein);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 12),
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Expanded(
              child: Text(
                _mealLabel(context, meal),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerRight,
                child: Text(
                  '${kcal.round()} kcal · P ${protein.round()} g',
                  maxLines: 1,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: c.onSurfaceVariant,
                    fontFeatures: _tabular,
                  ),
                ),
              ),
            ),
          ],
        ),
        for (final (i, item) in items.indexed) ...[
          if (i > 0)
            Divider(height: 1, color: c.outlineVariant.withValues(alpha: .6)),
          _itemRow(context, day, item),
        ],
      ],
    );
  }

  Widget _itemRow(BuildContext context, MealPlanDay day, MealPlanItem item) {
    final theme = Theme.of(context);
    final c = theme.colorScheme;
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

    const touch = BoxConstraints(minWidth: 44, minHeight: 44);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  item.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium,
                ),
              ),
              const SizedBox(width: 10),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        '${item.kcal.round()} kcal',
                        maxLines: 1,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                          fontFeatures: _tabular,
                        ),
                      ),
                      Text(
                        'P ${item.protein.round()} · C ${item.carbs.round()} · '
                        'F ${item.fat.round()}',
                        maxLines: 1,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: c.onSurfaceVariant,
                          fontFeatures: _tabular,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          Row(
            children: [
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    '${item.grams == null ? tr(context, '1 portion', '1 份') : '${item.grams!.round()} g'}'
                    '${item.estimated ? tr(context, ' · est.', ' · 估算') : ''}',
                    maxLines: 1,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: c.onSurfaceVariant,
                      fontFeatures: _tabular,
                    ),
                  ),
                ),
              ),
              TextButton.icon(
                style: TextButton.styleFrom(
                  minimumSize: const Size(44, 44),
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  foregroundColor: c.onSurface,
                ),
                onPressed: () => swapItem(day, item),
                icon: const Icon(Icons.swap_horiz, size: 18),
                label: Text(tr(context, 'Swap', '換')),
              ),
              IconButton(
                tooltip: tr(context, 'Smaller portion', '份量減少'),
                constraints: touch,
                padding: EdgeInsets.zero,
                icon: const Icon(Icons.remove, size: 18),
                onPressed: () => replace(item.scaled(0.8)),
              ),
              IconButton(
                tooltip: tr(context, 'Larger portion', '份量增加'),
                constraints: touch,
                padding: EdgeInsets.zero,
                icon: const Icon(Icons.add, size: 18),
                onPressed: () => replace(item.scaled(1.25)),
              ),
              PopupMenuButton<String>(
                tooltip: tr(context, 'More actions', '更多操作'),
                constraints: touch,
                padding: EdgeInsets.zero,
                icon: const Icon(Icons.more_vert, size: 18),
                onSelected: (value) {
                  if (value == 'remove') replace(null);
                },
                itemBuilder: (ctx) => [
                  PopupMenuItem(
                    value: 'remove',
                    child: Row(
                      children: [
                        Icon(
                          Icons.delete_outline,
                          size: 18,
                          color: Theme.of(ctx).colorScheme.error,
                        ),
                        const SizedBox(width: 10),
                        Text(tr(ctx, 'Remove item', '移除這項')),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }
}
