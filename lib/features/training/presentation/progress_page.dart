import 'equipment_icon.dart';
import '../../wellness/presentation/phase_graph.dart';

import 'package:material_ui/material_ui.dart';

import '../../../core/forge_components.dart';
import '../../../core/strings.dart';
import '../../../infrastructure/forge_database.dart';
import 'workout_page.dart';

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
  @override
  Widget build(BuildContext context) {
    final s = ForgeStrings.of(context),
        theme = Theme.of(context),
        colors = theme.colorScheme;
    final repo = WorkoutRepository(widget.database), all = repo.history();
    final cutoff = DateTime.now().subtract(Duration(days: range));
    final sessions = all
        .where((x) => range == 0 || !x.startedAt.isBefore(cutoff))
        .toList();
    final records = <String, ({String name, double kg, int reps})>{};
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
          if (old == null || kg > old.kg || (kg == old.kg && reps > old.reps)) {
            records[e.exerciseId] = (
              name: names[e.exerciseId]!,
              kg: kg,
              reps: reps,
            );
          }
        }
      }
    }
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
          spacing: 8,
          children: [
            ChoiceChip(
              label: Text(tr(context, 'Max load', '最高重量')),
              selected: !estimatedMax,
              onSelected: (_) => setState(() => estimatedMax = false),
            ),
            ChoiceChip(
              label: const Text('e1RM'),
              selected: estimatedMax,
              onSelected: (_) => setState(() => estimatedMax = true),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(s.e1rmHint, style: theme.textTheme.bodySmall),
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
              Widget stat(String label, String value, {IconData? icon}) =>
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(label, style: theme.textTheme.bodySmall),
                        const SizedBox(height: 3),
                        Row(
                          children: [
                            if (icon != null) ...[
                              Icon(icon, size: 16, color: colors.primary),
                              const SizedBox(width: 2),
                            ],
                            Flexible(
                              child: Text(
                                value,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  );
              return Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      colors.primary.withValues(alpha: .16),
                      colors.primary.withValues(alpha: .04),
                    ],
                  ),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: colors.primary.withValues(alpha: .35),
                  ),
                ),
                child: points.length == 1
                    ? Row(
                        children: [
                          Icon(Icons.flag_outlined, color: colors.primary),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              tr(
                                context,
                                'First record: ${format(latest)} kg. Log this exercise again to see your change.',
                                '第一筆紀錄：${format(latest)} kg。再記錄一次這個動作，就能看到變化。',
                              ),
                            ),
                          ),
                        ],
                      )
                    : Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          stat(
                            tr(context, 'Latest', '最近'),
                            '${format(latest)} kg',
                          ),
                          stat(tr(context, 'Best', '最佳'), '${format(best)} kg'),
                          stat(
                            tr(context, 'Change', '變化'),
                            '${delta > 0
                                ? '+'
                                : delta < 0
                                ? '−'
                                : '±'}${format(delta.abs())} kg (${pct.abs().toStringAsFixed(0)}%)',
                            icon: delta > 0
                                ? Icons.trending_up
                                : delta < 0
                                ? Icons.trending_down
                                : Icons.trending_flat,
                          ),
                        ],
                      ),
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
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          children: [
            ForgeHeading(
              title: s.progress,
              subtitle: tr(
                context,
                'Training history and performance',
                '訓練歷史與表現',
              ),
            ),
            if (all.isEmpty) ...[
              const SizedBox(height: 12),
              ForgePanel(
                child: Row(
                  children: [
                    Icon(Icons.flag_outlined, color: colors.primary),
                    const SizedBox(width: 12),
                    Expanded(child: Text(s.progressEmptyCta)),
                  ],
                ),
              ),
            ],
            PlanProgress(repo: WellnessRepository(widget.database)),
            const SizedBox(height: 16),
            Row(
              children: [
                for (var i = 0; i < labels.length; i++)
                  Expanded(
                    child: InkWell(
                      splashColor: Colors.transparent,
                      highlightColor: Colors.transparent,
                      onTap: () => setState(() => tab = i),
                      child: Column(
                        children: [
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            child: Text(
                              labels[i],
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: i == tab
                                    ? colors.primary
                                    : colors.onSurfaceVariant,
                              ),
                            ),
                          ),
                          AnimatedContainer(
                            duration: MediaQuery.disableAnimationsOf(context)
                                ? Duration.zero
                                : const Duration(milliseconds: 220),
                            curve: Curves.easeOut,
                            height: i == tab ? 3 : 2,
                            decoration: BoxDecoration(
                              color: i == tab
                                  ? colors.primary
                                  : colors.outlineVariant,
                              borderRadius: BorderRadius.circular(999),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            if (tab != 1) ...[
              Wrap(
                spacing: 8,
                children: [
                  for (final d in [7, 30, 90, 0])
                    ChoiceChip(
                      label: Text(
                        d == 0
                            ? tr(context, 'All', '全部')
                            : d == 7
                            ? '1W'
                            : d == 30
                            ? '1M'
                            : '3M',
                      ),
                      selected: range == d,
                      onSelected: (_) => setState(() => range = d),
                    ),
                ],
              ),
              const SizedBox(height: 16),
            ],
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
                    padding: const EdgeInsets.only(bottom: 16),
                    child: ForgePanel(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            tr(ctx, 'This week', '本週'),
                            style: theme.textTheme.titleMedium,
                          ),
                          const SizedBox(height: 6),
                          Text(
                            '${week.length} ${tr(ctx, week.length == 1 ? 'session' : 'sessions', '堂')} · $weekMinutes min · '
                            '$active14/14 ${tr(ctx, 'active days', '天有訓練')}',
                            style: theme.textTheme.bodyMedium,
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 6,
                            children: [
                              for (final d in last14)
                                Tooltip(
                                  message: '${d.month}/${d.day}',
                                  child: AnimatedContainer(
                                    duration:
                                        MediaQuery.disableAnimationsOf(context)
                                        ? Duration.zero
                                        : const Duration(milliseconds: 300),
                                    width: 18,
                                    height: 18,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: trainedDays.contains(d)
                                          ? colors.primary
                                          : colors.surfaceContainerHighest,
                                      border: d == today
                                          ? Border.all(
                                              color: colors.primary,
                                              width: 2,
                                            )
                                          : null,
                                    ),
                                    child: trainedDays.contains(d)
                                        ? Icon(
                                            Icons.check,
                                            size: 12,
                                            color: colors.onPrimary,
                                          )
                                        : null,
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            tr(
                              ctx,
                              'Filled = trained · ring = today (last 14 days)',
                              '實心＝有訓練 · 外圈＝今天（近 14 天）',
                            ),
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
              LayoutBuilder(
                builder: (_, b) => Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    for (final m in [
                      (
                        s.finishedSessions,
                        '${sessions.length}',
                        Icons.event_available_outlined,
                      ),
                      (s.finishedSets, '$sets', Icons.layers_outlined),
                      (
                        tr(context, 'Training time', '訓練時間'),
                        '$minutes min',
                        Icons.timer_outlined,
                      ),
                      (
                        tr(context, 'Working volume', '正式組訓練量'),
                        '${format(volume)} kg',
                        Icons.fitness_center,
                      ),
                    ])
                      SizedBox(
                        width: (b.maxWidth - 12) / 2,
                        child: ForgePanel(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Icon(m.$3, size: 16, color: colors.primary),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      m.$1,
                                      style: theme.textTheme.bodySmall,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Text(
                                m.$2,
                                style: theme.textTheme.titleLarge?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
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
                  title: Text(x.templateName ?? s.history),
                  subtitle: Text(
                    MaterialLocalizations.of(context)
                        .formatMediumDate(x.startedAt.toLocal()),
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => detail(x),
                ),
            ],
            if (tab == 1) ...[
              ForgeSection(title: s.history),
              if (all.isEmpty) ForgePanel(child: Text(s.noHistory)),
              for (final x in all) ...[
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.fitness_center),
                  title: Text(x.templateName ?? s.history),
                  subtitle: Text(
                    MaterialLocalizations.of(context)
                        .formatMediumDate(x.startedAt.toLocal()),
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => detail(x),
                ),
                const Divider(),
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
                ForgePanel(
                  child: Row(
                    children: [
                      Icon(
                        Icons.emoji_events_outlined,
                        color: colors.primary,
                        size: 28,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              tr(
                                context,
                                'Log weighted sets to see records.',
                                '完成重量訓練組後會顯示紀錄。',
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              tr(
                                context,
                                'Your heaviest set for each exercise will be celebrated here.',
                                '每個動作的最重一組，都會在這裡被記錄下來。',
                              ),
                              style: theme.textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                    ],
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
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(18),
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [
                                colors.primary.withValues(alpha: .28),
                                colors.primary.withValues(alpha: .06),
                              ],
                            ),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: colors.primary.withValues(alpha: .45),
                            ),
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 52,
                                height: 52,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: colors.primary,
                                ),
                                child: Icon(
                                  Icons.emoji_events,
                                  color: colors.onPrimary,
                                  size: 28,
                                ),
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      tr(context, 'Top PR', '最高紀錄'),
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(color: colors.primary),
                                    ),
                                    Text(
                                      top.name,
                                      style: theme.textTheme.titleMedium,
                                    ),
                                    Text(
                                      '${format(top.kg)} kg × ${top.reps}',
                                      style: theme.textTheme.headlineSmall
                                          ?.copyWith(
                                            fontWeight: FontWeight.w800,
                                          ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        for (var i = 1; i < ranked.length; i++) ...[
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                CircleAvatar(
                                  radius: 14,
                                  backgroundColor: colors.primary.withValues(
                                    alpha: .14,
                                  ),
                                  child: Text(
                                    '${i + 1}',
                                    style: TextStyle(
                                      color: colors.primary,
                                      fontWeight: FontWeight.w700,
                                      fontSize: 12,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(ranked[i].name),
                                      const SizedBox(height: 6),
                                      LinearProgressIndicator(
                                        value: top.kg == 0
                                            ? 0
                                            : ranked[i].kg / top.kg,
                                        minHeight: 5,
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Text(
                                  '${format(ranked[i].kg)} kg × ${ranked[i].reps}',
                                  style: theme.textTheme.labelLarge,
                                ),
                              ],
                            ),
                          ),
                          const Divider(height: 1),
                        ],
                      ],
                    );
                  },
                ),
            ],
            if (tab == 3) ...[
              ForgeSection(title: tr(context, 'Training intensity', '訓練強度')),
              ForgePanel(
                child: Column(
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
                    ),
                    Text(
                      tr(
                        context,
                        'Recorded flags, not a recovery or stimulus score.',
                        '實際紀錄標記，不代表恢復或刺激評分。',
                      ),
                      style: theme.textTheme.bodySmall,
                    ),
                    const SizedBox(height: 4),
                    Text(s.rpeHint, style: theme.textTheme.bodySmall),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              ForgeSection(
                title: tr(context, 'Primary muscle group sets', '主要肌群組數'),
              ),
              Text(
                tr(
                  context,
                  'Non-warm-up sets grouped by current exercise metadata.',
                  '依目前動作肌群分類統計非暖身組。',
                ),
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
                          Expanded(child: Text(m.key)),
                          Text(
                            '${m.value}${workingSets == 0 ? '' : ' · ${(m.value / workingSets * 100).round()}%'}',
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      LinearProgressIndicator(
                        value: workingSets == 0 ? 0 : m.value / workingSets,
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 18),
              ForgeSection(
                title: tr(context, 'Completed sets by exercise', '各動作完成組數'),
              ),
              if (counts.isEmpty)
                ForgePanel(
                  child: Text(
                    tr(
                      context,
                      'Complete a workout to see analysis.',
                      '完成訓練後即可查看分析。',
                    ),
                  ),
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
                          Expanded(child: Text(names[e.key] ?? e.key)),
                          Text(
                            '${e.value}${workingSets == 0 ? '' : ' · ${(e.value / workingSets * 100).round()}%'}',
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      LinearProgressIndicator(
                        value:
                            e.value /
                            counts.values.reduce((a, b) => a > b ? a : b),
                        borderRadius: BorderRadius.circular(4),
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
