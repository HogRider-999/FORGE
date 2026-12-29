import 'equipment_icon.dart';
import '../../wellness/presentation/phase_graph.dart';

import 'package:material_ui/material_ui.dart';

import '../../../core/forge_components.dart';
import '../../../core/strings.dart';
import '../../../infrastructure/forge_database.dart';
import '../application/progression.dart';
import 'workout_page.dart';

/// The one range selector on Progress: it drives the weight graph,
/// strength trend, stats, PRs, analytics and history alike.
/// 0 means all time.
const progressRangeOptions = [7, 30, 90, 0];
const progressRangePreferenceKey = 'progress_range_days_v1';

/// Calendar-day window: [rangeDays] includes today, so 7 is today plus
/// the previous 6 days regardless of the time of day. Future-dated
/// records stay included, as before.
bool progressInRange(DateTime at, int rangeDays, DateTime now) {
  if (rangeDays <= 0) return true;
  final a = at.toLocal(), n = now.toLocal();
  final day = DateTime(a.year, a.month, a.day);
  final start = DateTime(n.year, n.month, n.day - (rangeDays - 1));
  return !day.isBefore(start);
}

class ProgressPage extends StatefulWidget {
  const ProgressPage({super.key, required this.database});
  final ForgeDatabase database;
  @override
  State<ProgressPage> createState() => _ProgressPageState();
}

class _ProgressPageState extends State<ProgressPage> {
  int tab = 0;
  int range = 30;
  String? selectedExercise;
  bool estimatedMax = false;

  /// Exercise whose PR history is expanded on the PRs tab.
  String? expandedPr;

  /// PRs tab lookup: search text plus sort (0 heaviest, 1 newest
  /// record first, 2 name). Only shown once the list is long enough
  /// that scanning it stops being the fastest way to find one.
  String prQuery = '';
  int prSort = 0;
  final prSearch = TextEditingController();

  @override
  void dispose() {
    prSearch.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    final saved = int.tryParse(
      widget.database.preference(progressRangePreferenceKey) ?? '',
    );
    if (saved != null && progressRangeOptions.contains(saved)) {
      range = saved;
    }
  }

  void _setRange(int days) {
    setState(() => range = days);
    widget.database.setPreference(progressRangePreferenceKey, '$days');
  }

  @override
  Widget build(BuildContext context) {
    final s = ForgeStrings.of(context),
        theme = Theme.of(context),
        colors = theme.colorScheme;
    final repo = WorkoutRepository(widget.database), all = repo.history();
    final now = DateTime.now();
    final sessions = all
        .where((x) => progressInRange(x.startedAt, range, now))
        .toList();
    final records =
        <
          String,
          ({String id, String name, double kg, int reps, DateTime at})
        >{};
    final counts = <String, int>{};
    final names = <String, String>{};
    int sets = 0, minutes = 0, workingSets = 0, failureSets = 0;
    final muscleCounts = <String, int>{};
    final muscles = {
      for (final e in ExerciseRepository(
        widget.database,
      ).list(includeArchived: true))
        e.id: e.muscle,
    };
    double volume = 0;
    for (final session in sessions) {
      minutes +=
          session.finishedAt?.difference(session.startedAt).inMinutes ?? 0;
      for (final e in repo.exercises(session.id)) {
        names[e.exerciseId] = movementLabel(context, e.exerciseId, e.name);
        for (final set in repo.sets(e.id).where((x) => x.completed)) {
          sets++;
          if (set.type != TrainingSetType.warmup) {
            counts.update(e.exerciseId, (n) => n + 1, ifAbsent: () => 1);
          }
          if (set.type != TrainingSetType.warmup) {
            workingSets++;
            final muscle = muscles[e.exerciseId];
            final group = muscle == null || muscle.isEmpty
                ? tr(context, 'Unclassified', '未分類')
                : gearLabel(context, muscle);
            muscleCounts.update(group, (v) => v + 1, ifAbsent: () => 1);
            if (set.failure) failureSets++;
          }
          if (e.measurement != ExerciseMeasurement.loadReps ||
              set.type == TrainingSetType.warmup) {
            continue;
          }
          final kg = set.loadKg, reps = set.repetitions;
          if (kg == null || reps == null || reps <= 0) continue;
          volume += kg * reps;
          final old = records[e.exerciseId];
          // Sessions run newest first; >= on a tie keeps walking back
          // to the day the record was first achieved.
          if (old == null ||
              kg > old.kg ||
              (kg == old.kg && reps >= old.reps)) {
            records[e.exerciseId] = (
              id: e.exerciseId,
              name: names[e.exerciseId]!,
              kg: kg,
              reps: reps,
              at: session.startedAt,
            );
          }
        }
      }
    }
    // Record-breaking sets per exercise, judged against all-time history
    // (so a break inside the selected range is a real break, not just
    // the best of the window). Display filters them to the range.
    final prEvents = <String, List<PrEvent>>{};
    for (final session in all) {
      for (final e in repo.exercises(session.id)) {
        if (e.measurement != ExerciseMeasurement.loadReps) continue;
        for (final set in repo.sets(e.id)) {
          if (!set.completed ||
              set.type == TrainingSetType.warmup ||
              set.loadKg == null ||
              set.loadKg! <= 0 ||
              set.repetitions == null ||
              set.repetitions! <= 0) {
            continue;
          }
          prEvents
              .putIfAbsent(e.exerciseId, () => [])
              .add(PrEvent(session.startedAt, set.loadKg!, set.repetitions!));
        }
      }
    }
    final prBreaks = {
      for (final entry in prEvents.entries) entry.key: prHistory(entry.value),
    };
    String format(double x) =>
        x == x.roundToDouble() ? x.toStringAsFixed(0) : x.toStringAsFixed(1);
    Future<void> detail(WorkoutSession x) async {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => WorkoutRecordPage(workouts: repo, session: x),
        ),
      );
      if (mounted) setState(() {});
    }

    final trends = <String, List<(DateTime, double)>>{};
    for (final session in sessions.reversed) {
      final maxes = <String, double>{};
      for (final e in repo.exercises(session.id)) {
        if (e.measurement != ExerciseMeasurement.loadReps) continue;
        for (final v
            in repo
                .sets(e.id)
                .where(
                  (s) =>
                      s.completed &&
                      s.loadKg != null &&
                      s.repetitions != null &&
                      s.repetitions! > 0 &&
                      s.type != TrainingSetType.warmup,
                )) {
          if (estimatedMax && v.repetitions! > 10) continue;
          final value = estimatedMax
              ? v.loadKg! * (v.repetitions == 1 ? 1 : 1 + v.repetitions! / 30)
              : v.loadKg!;
          final current = maxes[e.exerciseId];
          if (current == null || value > current) maxes[e.exerciseId] = value;
        }
      }
      for (final entry in maxes.entries) {
        trends.putIfAbsent(entry.key, () => []).add((
          session.startedAt,
          entry.value,
        ));
      }
    }
    final chosen = trends.containsKey(selectedExercise)
        ? selectedExercise
        : trends.keys.firstOrNull;
    Widget strengthTrend() => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 16,
          children: [
            _TextChoice(
              label: tr(context, 'Max load', '最高重量'),
              selected: !estimatedMax,
              onTap: () => setState(() => estimatedMax = false),
            ),
            _TextChoice(
              label: 'e1RM',
              selected: estimatedMax,
              onTap: () => setState(() => estimatedMax = true),
            ),
          ],
        ),
        if (estimatedMax) ...[
          const SizedBox(height: 2),
          Text(s.e1rmHint, style: theme.textTheme.bodySmall),
        ],
        const SizedBox(height: 10),
        if (chosen != null) ...[
          DropdownButtonFormField<String>(
            key: ValueKey(chosen),
            initialValue: chosen,
            isExpanded: true,
            decoration: InputDecoration(
              labelText: tr(context, 'Exercise', '動作'),
            ),
            items: trends.keys
                .map(
                  (k) => DropdownMenuItem(
                    value: k,
                    child: Text(names[k] ?? k, overflow: TextOverflow.ellipsis),
                  ),
                )
                .toList(),
            onChanged: (v) => setState(() => selectedExercise = v),
          ),
          const SizedBox(height: 10),
        ],
        if (chosen != null && trends[chosen]!.isNotEmpty) ...[
          Builder(
            builder: (context) {
              final points = [...trends[chosen]!]
                ..sort((a, b) => a.$1.compareTo(b.$1));
              final latest = points.last.$2;
              final best = points
                  .map((e) => e.$2)
                  .reduce((a, b) => a > b ? a : b);
              final delta = latest - points.first.$2;
              final pct = points.first.$2 > 0
                  ? delta / points.first.$2 * 100
                  : 0.0;
              Widget stat(String label, String value, {Color? color}) =>
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          label,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          value,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: color,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  );
              if (points.length == 1) {
                return Text(
                  tr(
                    context,
                    'First record: ${format(latest)} kg. Log this exercise again to see your change.',
                    '第一筆紀錄：${format(latest)} kg。再記錄一次這個動作，就能看到變化。',
                  ),
                  style: theme.textTheme.bodyMedium,
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  stat(tr(context, 'Latest', '最近'), '${format(latest)} kg'),
                  stat(tr(context, 'Best', '最佳'), '${format(best)} kg'),
                  stat(
                    tr(context, 'Change', '變化'),
                    '${delta > 0
                        ? '+'
                        : delta < 0
                        ? '−'
                        : '±'}${format(delta.abs())} kg (${pct.abs().toStringAsFixed(0)}%)',
                    color: delta > 0
                        ? colors.primary
                        : delta < 0
                        ? colors.onSurfaceVariant
                        : null,
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 10),
        ],
        ForgeTrendCard(
          points: chosen == null ? const [] : trends[chosen]!,
          unit: 'kg',
          description: estimatedMax
              ? tr(
                  context,
                  'Epley estimate · 1–10 reps, non-warm-up sets',
                  'Epley 估算 · 1–10 次、非暖身組',
                )
              : tr(
                  context,
                  'Heaviest non-warm-up set by session',
                  '每次訓練最重非暖身組',
                ),
        ),
      ],
    );
    final labels = [
      s.overview,
      tr(context, 'History', '紀錄'),
      tr(context, 'PRs', '紀錄最佳'),
      tr(context, 'Analytics', '分析'),
    ];
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 800),
        child: ListView(
          padding: EdgeInsets.fromLTRB(
            14,
            10,
            14,
            // Tracks the floating bar height (size setting).
            MediaQuery.paddingOf(context).bottom + 20,
          ),
          children: [
            ForgeHeading(title: s.progress),
            if (all.isEmpty) ...[
              const SizedBox(height: 12),
              Text(
                s.progressEmptyCta,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ],
            const SizedBox(height: 4),
            // One selector for the whole page, above the weight graph
            // it also controls; the choice is remembered.
            Wrap(
              spacing: 16,
              children: [
                for (final d in progressRangeOptions)
                  _TextChoice(
                    label: d == 0
                        ? tr(context, 'All', '全部')
                        : d == 7
                        ? '1W'
                        : d == 30
                        ? '1M'
                        : '3M',
                    selected: range == d,
                    onTap: () => _setRange(d),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            PlanProgress(
              repo: WellnessRepository(widget.database),
              rangeDays: range,
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                for (var i = 0; i < labels.length; i++)
                  Expanded(
                    child: Semantics(
                      button: true,
                      selected: i == tab,
                      label: labels[i],
                      child: InkWell(
                        splashColor: Colors.transparent,
                        highlightColor: Colors.transparent,
                        onTap: () => setState(() => tab = i),
                        child: Column(
                          children: [
                            ConstrainedBox(
                              constraints: const BoxConstraints(minHeight: 46),
                              child: Center(
                                child: ExcludeSemantics(
                                  child: Text(
                                    labels[i],
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: i == tab
                                          ? FontWeight.w700
                                          : FontWeight.w600,
                                      color: i == tab
                                          ? colors.primary
                                          : colors.onSurfaceVariant,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            AnimatedContainer(
                              duration: MediaQuery.disableAnimationsOf(context)
                                  ? Duration.zero
                                  : const Duration(milliseconds: 220),
                              curve: Curves.easeOut,
                              height: 2,
                              color: i == tab
                                  ? colors.primary
                                  : colors.outlineVariant,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            if (tab == 0) ...[
              Builder(
                builder: (ctx) {
                  final now = DateTime.now();
                  final today = DateTime(now.year, now.month, now.day);
                  final monday = today.subtract(
                    Duration(days: today.weekday - 1),
                  );
                  final week = all.where((x) {
                    final d = x.startedAt.toLocal();
                    return !DateTime(d.year, d.month, d.day).isBefore(monday);
                  }).toList();
                  final weekMinutes = week.fold<int>(
                    0,
                    (n, x) =>
                        n +
                        (x.finishedAt?.difference(x.startedAt).inMinutes ?? 0),
                  );
                  final trainedDays = {
                    for (final x in all)
                      () {
                        final d = x.startedAt.toLocal();
                        return DateTime(d.year, d.month, d.day);
                      }(),
                  };
                  final last14 = [
                    for (var i = 13; i >= 0; i--)
                      today.subtract(Duration(days: i)),
                  ];
                  final active14 = last14.where(trainedDays.contains).length;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          tr(ctx, 'This week', '本週'),
                          style: theme.textTheme.titleMedium,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          '${week.length} ${tr(ctx, week.length == 1 ? 'session' : 'sessions', '堂')} · '
                          '$weekMinutes ${tr(ctx, 'min', '分鐘')} · '
                          '$active14/14 ${tr(ctx, 'active days', '天有訓練')}',
                          style: theme.textTheme.bodyMedium,
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          children: [
                            for (final d in last14)
                              Tooltip(
                                message: '${d.month}/${d.day}',
                                child: AnimatedContainer(
                                  duration:
                                      MediaQuery.disableAnimationsOf(context)
                                      ? Duration.zero
                                      : const Duration(milliseconds: 300),
                                  width: 10,
                                  height: 10,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: trainedDays.contains(d)
                                        ? colors.primary
                                        : colors.surfaceContainerHighest,
                                    border: d == today
                                        ? Border.all(
                                            color: colors.primary,
                                            width: 1.5,
                                          )
                                        : null,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          tr(
                            ctx,
                            'Last 14 days · ring = today',
                            '近 14 天 · 外圈＝今天',
                          ),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
              const Divider(height: 1),
              Builder(
                builder: (context) {
                  final stats = [
                    (s.finishedSessions, '${sessions.length}'),
                    (s.finishedSets, '$sets'),
                    (tr(context, 'Training time', '訓練時間'), '$minutes min'),
                    (
                      tr(context, 'Working volume', '正式組訓練量'),
                      '${format(volume)} kg',
                    ),
                  ];
                  Widget cell((String, String) m) => Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          m.$1,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          m.$2,
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w700,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  );
                  return Column(
                    children: [
                      for (var i = 0; i < stats.length; i += 2) ...[
                        if (i > 0) const Divider(height: 1),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(child: cell(stats[i])),
                            Expanded(
                              child: i + 1 < stats.length
                                  ? cell(stats[i + 1])
                                  : const SizedBox.shrink(),
                            ),
                          ],
                        ),
                      ],
                    ],
                  );
                },
              ),
              const SizedBox(height: 20),
              ForgeSection(title: tr(context, 'Strength progress', '力量進度')),
              strengthTrend(),
              const SizedBox(height: 20),
              ForgeSection(title: s.recentWorkouts),
              if (sessions.isEmpty)
                Text(s.noHistory, style: theme.textTheme.bodySmall),
              for (final x in sessions.take(3))
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  minTileHeight: 52,
                  title: Text(
                    x.templateName ?? s.history,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(
                    MaterialLocalizations.of(context)
                        .formatMediumDate(x.startedAt.toLocal()),
                    style: const TextStyle(
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => detail(x),
                ),
            ],
            if (tab == 1) ...[
              ForgeSection(title: s.history),
              if (sessions.isEmpty)
                Text(
                  all.isEmpty
                      ? s.noHistory
                      : tr(context, 'No workouts in this period.', '這段期間尚無訓練。'),
                  style: theme.textTheme.bodySmall,
                ),
              for (final x in sessions) ...[
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  minTileHeight: 52,
                  title: Text(
                    x.templateName ?? s.history,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(
                    MaterialLocalizations.of(context)
                        .formatMediumDate(x.startedAt.toLocal()),
                    style: const TextStyle(
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => detail(x),
                ),
                const Divider(height: 1),
              ],
              TextButton(
                onPressed: () async {
                  await Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) =>
                          WorkoutHistoryPage(database: widget.database),
                    ),
                  );
                  if (mounted) setState(() {});
                },
                child: Text(s.calendar),
              ),
            ],
            if (tab == 2) ...[
              ForgeSection(
                title: tr(context, 'Heaviest completed sets', '最重完成組'),
              ),
              if (records.isEmpty)
                Text(
                  tr(
                    context,
                    'Log a weighted set and your heaviest set per exercise lands here.',
                    '完成重量訓練組後，每個動作的最重一組會顯示在這裡。',
                  ),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              if (records.isNotEmpty)
                Builder(
                  builder: (context) {
                    final ranked = records.values.toList()
                      ..sort(
                        (a, b) => b.kg != a.kg
                            ? b.kg.compareTo(a.kg)
                            : b.reps.compareTo(a.reps),
                      );
                    final top = ranked.first;
                    String dateLabel(DateTime at) =>
                        MaterialLocalizations.of(context)
                            .formatMediumDate(at.toLocal());
                    // Record-breaking sets in range, newest first; the
                    // first-ever record is labelled as such.
                    Widget prHistoryList(String exerciseId) {
                      final breaks = [
                        for (final b in prBreaks[exerciseId] ?? const [])
                          if (progressInRange(b.at, range, now)) b,
                      ].reversed.toList();
                      if (breaks.isEmpty) {
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: Text(
                            tr(
                              context,
                              'No new record in this period.',
                              '這段期間沒有新紀錄。',
                            ),
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        );
                      }
                      final allBreaks = prBreaks[exerciseId]!;
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (final b in breaks)
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 5,
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        dateLabel(b.at),
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(
                                              color: colors.onSurfaceVariant,
                                              fontFeatures: const [
                                                FontFeature.tabularFigures(),
                                              ],
                                            ),
                                      ),
                                    ),
                                    if (b == allBreaks.first)
                                      Padding(
                                        padding: const EdgeInsets.only(
                                          right: 8,
                                        ),
                                        child: Text(
                                          tr(context, 'First record', '首次紀錄'),
                                          style: theme.textTheme.bodySmall
                                              ?.copyWith(
                                                color: colors.onSurfaceVariant,
                                              ),
                                        ),
                                      ),
                                    Text(
                                      '${format(b.loadKg)} kg × ${b.repetitions}',
                                      style: theme.textTheme.bodyMedium
                                          ?.copyWith(
                                            fontWeight: FontWeight.w600,
                                            fontFeatures: const [
                                              FontFeature.tabularFigures(),
                                            ],
                                          ),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      );
                    }

                    Widget expandToggle(String exerciseId) => Icon(
                      expandedPr == exerciseId
                          ? Icons.expand_less
                          : Icons.expand_more,
                      size: 20,
                      color: colors.onSurfaceVariant,
                    );
                    void toggle(String exerciseId) => setState(
                      () => expandedPr = expandedPr == exerciseId
                          ? null
                          : exerciseId,
                    );
                    final query = prQuery.trim().toLowerCase();
                    final visible = ranked
                        .where(
                          (r) =>
                              query.isEmpty ||
                              r.name.toLowerCase().contains(query) ||
                              r.id
                                  .toLowerCase()
                                  .replaceAll('-', ' ')
                                  .contains(query),
                        )
                        .toList();
                    if (prSort == 1) {
                      visible.sort((a, b) {
                        final byDate = b.at.compareTo(a.at);
                        return byDate != 0 ? byDate : b.kg.compareTo(a.kg);
                      });
                    } else if (prSort == 2) {
                      visible.sort(
                        (a, b) => a.name.toLowerCase().compareTo(
                          b.name.toLowerCase(),
                        ),
                      );
                    }
                    // Searching or re-sorting drops the Top PR hero and
                    // the rank numbers: neither means anything then.
                    final browsing = query.isNotEmpty || prSort != 0;
                    Widget prRow(
                      ({
                        String id,
                        String name,
                        double kg,
                        int reps,
                        DateTime at,
                      })
                      r, {
                      int? rank,
                    }) => Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        InkWell(
                          splashColor: Colors.transparent,
                          highlightColor: Colors.transparent,
                          onTap: () => toggle(r.id),
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(minHeight: 52),
                            child: Row(
                              children: [
                                if (rank != null)
                                  SizedBox(
                                    width: 32,
                                    child: Text(
                                      '$rank',
                                      style: theme.textTheme.bodyMedium
                                          ?.copyWith(
                                            color: colors.onSurfaceVariant,
                                            fontFeatures: const [
                                              FontFeature.tabularFigures(),
                                            ],
                                          ),
                                    ),
                                  ),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Text(
                                        r.name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      Text(
                                        dateLabel(r.at),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(
                                              color: colors.onSurfaceVariant,
                                              fontFeatures: const [
                                                FontFeature.tabularFigures(),
                                              ],
                                            ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 12),
                                // Shrinks instead of squeezing the name
                                // out at 320px with large text.
                                Flexible(
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    alignment: Alignment.centerRight,
                                    child: Text(
                                      '${format(r.kg)} kg × ${r.reps}',
                                      maxLines: 1,
                                      softWrap: false,
                                      style: theme.textTheme.labelLarge
                                          ?.copyWith(
                                            fontFeatures: const [
                                              FontFeature.tabularFigures(),
                                            ],
                                          ),
                                    ),
                                  ),
                                ),
                                expandToggle(r.id),
                              ],
                            ),
                          ),
                        ),
                        if (expandedPr == r.id)
                          Padding(
                            padding: EdgeInsets.only(
                              left: rank == null ? 0 : 32,
                            ),
                            child: prHistoryList(r.id),
                          ),
                      ],
                    );
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (ranked.length >= 4) ...[
                          TextField(
                            controller: prSearch,
                            onChanged: (v) => setState(() => prQuery = v),
                            textInputAction: TextInputAction.search,
                            decoration: InputDecoration(
                              hintText: tr(context, 'Search exercise', '搜尋動作'),
                              prefixIcon: const Icon(Icons.search, size: 20),
                              suffixIcon: prQuery.isEmpty
                                  ? null
                                  : IconButton(
                                      tooltip: tr(context, 'Clear', '清除'),
                                      icon: const Icon(Icons.clear, size: 20),
                                      onPressed: () => setState(() {
                                        prSearch.clear();
                                        prQuery = '';
                                      }),
                                    ),
                            ),
                          ),
                          Wrap(
                            spacing: 16,
                            children: [
                              for (final (i, label) in [
                                (0, tr(context, 'Heaviest', '最重')),
                                (1, tr(context, 'Newest', '最新')),
                                (2, tr(context, 'Name', '名稱')),
                              ])
                                _TextChoice(
                                  label: label,
                                  selected: prSort == i,
                                  onTap: () => setState(() => prSort = i),
                                ),
                            ],
                          ),
                          const SizedBox(height: 8),
                        ],
                        if (visible.isEmpty)
                          Text(
                            tr(
                              context,
                              'No exercise matches “${prQuery.trim()}”.',
                              '沒有符合「${prQuery.trim()}」的動作。',
                            ),
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          )
                        else if (!browsing) ...[
                          Text(
                            tr(context, 'Top PR', '最高紀錄'),
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colors.primary,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 4),
                          InkWell(
                            splashColor: Colors.transparent,
                            highlightColor: Colors.transparent,
                            onTap: () => toggle(top.id),
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(minHeight: 44),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          top.name,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: theme.textTheme.titleMedium,
                                        ),
                                        Text(
                                          '${format(top.kg)} kg × ${top.reps}',
                                          style: theme.textTheme.headlineMedium
                                              ?.copyWith(
                                                fontWeight: FontWeight.w800,
                                                fontFeatures: const [
                                                  FontFeature.tabularFigures(),
                                                ],
                                              ),
                                        ),
                                        Text(
                                          dateLabel(top.at),
                                          style: theme.textTheme.bodySmall
                                              ?.copyWith(
                                                color: colors.onSurfaceVariant,
                                                fontFeatures: const [
                                                  FontFeature.tabularFigures(),
                                                ],
                                              ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  expandToggle(top.id),
                                ],
                              ),
                            ),
                          ),
                          if (expandedPr == top.id) prHistoryList(top.id),
                          const SizedBox(height: 12),
                          for (var i = 1; i < ranked.length; i++) ...[
                            const Divider(height: 1),
                            prRow(ranked[i], rank: i + 1),
                          ],
                        ] else
                          for (var i = 0; i < visible.length; i++) ...[
                            if (i > 0) const Divider(height: 1),
                            prRow(visible[i]),
                          ],
                      ],
                    );
                  },
                ),
            ],
            if (tab == 3) ...[
              ForgeSection(title: tr(context, 'Training intensity', '訓練強度')),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    s.nonWarmupSetCount(workingSets),
                    style: theme.textTheme.titleMedium,
                  ),
                  Text(
                    '$failureSets ${tr(context, 'marked failure', '標記力竭')}'
                    '${workingSets == 0 ? '' : ' · ${(failureSets / workingSets * 100).round()}%'}',
                  ),
                  const SizedBox(height: 8),
                  LinearProgressIndicator(
                    value: workingSets == 0 ? 0 : failureSets / workingSets,
                    minHeight: 5,
                    borderRadius: BorderRadius.circular(99),
                    backgroundColor: colors.surfaceContainerHighest,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    tr(
                      context,
                      'Based on your failure flags — not a recovery score.',
                      '依力竭標記統計，不代表恢復評分。',
                    ),
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ),
              const SizedBox(height: 18),
              ForgeSection(title: tr(context, 'Sets by muscle group', '各肌群組數')),
              Text(
                tr(context, 'Non-warm-up sets only.', '僅統計非暖身組。'),
                style: theme.textTheme.bodySmall,
              ),
              if (muscleCounts.isEmpty)
                Text(tr(context, 'No completed sets', '尚無完成組別')),
              for (final m
                  in (muscleCounts.entries.toList()
                    ..sort((a, b) => b.value.compareTo(a.value))))
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              m.key,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Text(
                            '${m.value}${workingSets == 0 ? '' : ' · ${(m.value / workingSets * 100).round()}%'}',
                            style: const TextStyle(
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      LinearProgressIndicator(
                        value: workingSets == 0 ? 0 : m.value / workingSets,
                        minHeight: 5,
                        borderRadius: BorderRadius.circular(99),
                        backgroundColor: colors.surfaceContainerHighest,
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 18),
              ForgeSection(title: tr(context, 'Sets by exercise', '各動作組數')),
              if (counts.isEmpty)
                Text(
                  tr(
                    context,
                    'Complete a workout to see analysis.',
                    '完成訓練後即可查看分析。',
                  ),
                  style: theme.textTheme.bodySmall,
                ),
              for (final e
                  in (counts.entries.toList()
                    ..sort((a, b) => b.value.compareTo(a.value))))
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 9),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              names[e.key] ?? e.key,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Text(
                            '${e.value}${workingSets == 0 ? '' : ' · ${(e.value / workingSets * 100).round()}%'}',
                            style: const TextStyle(
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      LinearProgressIndicator(
                        value:
                            e.value /
                            counts.values.reduce((a, b) => a > b ? a : b),
                        minHeight: 5,
                        borderRadius: BorderRadius.circular(99),
                        backgroundColor: colors.surfaceContainerHighest,
                      ),
                    ],
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Plain text selector: bold + underline when selected, no pill.
class _TextChoice extends StatelessWidget {
  const _TextChoice({
    required this.label,
    required this.selected,
    required this.onTap,
  });
  final String label;
  final bool selected;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: InkWell(
        splashColor: Colors.transparent,
        highlightColor: Colors.transparent,
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44, minWidth: 44),
          child: Align(
            alignment: Alignment.centerLeft,
            widthFactor: 1,
            child: ExcludeSemantics(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: selected ? c.primary : c.onSurfaceVariant,
                  decoration: selected ? TextDecoration.underline : null,
                  decorationColor: c.primary,
                  decorationThickness: 2,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
