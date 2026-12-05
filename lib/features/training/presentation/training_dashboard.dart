import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../../app/app_shell.dart';
import '../../../core/strings.dart';
import '../../../core/theme.dart';
import '../../../infrastructure/forge_database.dart';
import 'workout_page.dart';

class TrainingDashboard extends StatefulWidget {
  const TrainingDashboard({
    super.key,
    required this.database,
    required this.tools,
  });
  final ForgeDatabase database;
  final List<ShellDestination> tools;
  @override
  State<TrainingDashboard> createState() => _TrainingDashboardState();
}

class _TrainingDashboardState extends State<TrainingDashboard>
    with WidgetsBindingObserver {
  bool opening = false;
  Timer? midnight;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    scheduleRefresh();
  }

  void scheduleRefresh() {
    midnight?.cancel();
    final now = DateTime.now();
    midnight = Timer(
      DateTime(now.year, now.month, now.day + 1).difference(now),
      refresh,
    );
  }

  void refresh() {
    if (!mounted) return;
    setState(() {});
    scheduleRefresh();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) refresh();
  }

  @override
  void dispose() {
    midnight?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> open(String title, Widget page) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          appBar: AppBar(title: Text(title)),
          body: page,
        ),
      ),
    );
    if (mounted) setState(() {});
  }

  Future<void> train({String? templateId}) async {
    if (opening) return;
    opening = true;
    final s = ForgeStrings.of(context);
    try {
      final repo = WorkoutRepository(widget.database);
      if (repo.active() == null) {
        final id = const Uuid().v4();
        if (templateId == null) {
          repo.start(id, DateTime.now());
        } else {
          ProgramRepository(widget.database)
              .startTemplate(id, templateId, DateTime.now());
        }
      }
      await open(s.training, WorkoutPage(database: widget.database));
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(s.workoutStartError)));
      }
    } finally {
      opening = false;
    }
  }

  Widget panel(Widget child) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: scheme.surface,
        border: Border.all(color: scheme.outlineVariant),
        borderRadius: ForgeTheme.radius,
      ),
      child: child,
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = ForgeStrings.of(context);
    final theme = Theme.of(context);
    final now = DateTime.now();
    final workouts = WorkoutRepository(widget.database);
    final active = workouts.active();
    final recent = workouts.latestFinished();
    final schedule = ProgramRepository(widget.database).dashboardSchedule(now);
    final week = workouts.weekTotals(now);
    final history = workouts.history();
    final monday = DateTime(now.year, now.month, now.day - now.weekday + 1);
    final today = panel(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            MaterialLocalizations.of(context).formatFullDate(now),
            style: theme.textTheme.labelLarge?.copyWith(
              color: theme.colorScheme.primary,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            active?.templateName ??
                (active == null ? s.todayTraining : s.activeTraining),
            style: theme.textTheme.headlineMedium,
          ),
          if (active != null)
            Text(
              '${s.started} · ${MaterialLocalizations.of(context).formatTimeOfDay(TimeOfDay.fromDateTime(active.startedAt.toLocal()))}',
            ),
          for (final slot in schedule)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(slot.templateName ?? s.restDay),
              subtitle: Text(slot.programName),
              trailing: slot.templateId != null && active == null
                  ? IconButton(
                      tooltip: s.startScheduled,
                      icon: const Icon(Icons.play_arrow),
                      onPressed: () => train(templateId: slot.templateId),
                    )
                  : null,
            ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: train,
            icon: const Icon(Icons.play_arrow_rounded),
            label: Text(active == null ? s.startWorkout : s.resumeWorkout),
          ),
        ],
      ),
    );
    final weekly = panel(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(s.thisWeek, style: theme.textTheme.titleLarge),
          const SizedBox(height: 12),
          Wrap(
            spacing: 24,
            runSpacing: 12,
            children: [
              for (final metric in [
                (week.sessions, s.finishedSessions),
                (week.sets, s.finishedSets),
                (week.minutes, s.minutes),
              ])
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      metric.$1.toString(),
                      style: theme.textTheme.headlineMedium,
                    ),
                    Text(
                      metric.$2,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ],
      ),
    );
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1080),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
          children: [
            Text(s.overview, style: theme.textTheme.headlineMedium),
            Text(
              MaterialLocalizations.of(context).formatFullDate(now),
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 24),
            panel(
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(s.calendar, style: theme.textTheme.titleMedium),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      for (var i = 0; i < 7; i++)
                        Expanded(
                          child: Builder(
                            builder: (context) {
                              final date = DateTime(
                                monday.year,
                                monday.month,
                                monday.day + i,
                              );
                              final trained = history.any(
                                (session) => DateUtils.isSameDay(
                                  session.startedAt.toLocal(),
                                  date,
                                ),
                              );
                              return Column(
                                children: [
                                  Text(
                                    MaterialLocalizations.of(context)
                                        .narrowWeekdays[(i + 1) % 7],
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    '${date.day}',
                                    style: TextStyle(
                                      color: DateUtils.isSameDay(now, date)
                                          ? theme.colorScheme.primary
                                          : theme.colorScheme.onSurface,
                                    ),
                                  ),
                                  Icon(
                                    trained
                                        ? Icons.circle
                                        : Icons.circle_outlined,
                                    size: 8,
                                    color: trained
                                        ? theme.colorScheme.primary
                                        : theme.colorScheme.outlineVariant,
                                  ),
                                ],
                              );
                            },
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            LayoutBuilder(
              builder: (_, box) => box.maxWidth >= 760
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(flex: 3, child: today),
                        const SizedBox(width: 12),
                        Expanded(flex: 2, child: weekly),
                      ],
                    )
                  : Column(
                      children: [today, const SizedBox(height: 12), weekly],
                    ),
            ),
            const SizedBox(height: 12),
            if (recent != null) ...[
              panel(
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(s.lastWorkout, style: theme.textTheme.titleLarge),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        recent.templateName ??
                            MaterialLocalizations.of(context)
                                .formatMediumDate(recent.startedAt.toLocal()),
                      ),
                      subtitle: Text(
                        recent.templateName != null
                            ? MaterialLocalizations.of(context)
                                  .formatFullDate(recent.startedAt.toLocal())
                            : MaterialLocalizations.of(context).formatTimeOfDay(
                                TimeOfDay.fromDateTime(
                                  recent.startedAt.toLocal(),
                                ),
                              ),
                      ),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () async {
                        await Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => WorkoutRecordPage(
                              workouts: workouts,
                              session: recent,
                            ),
                          ),
                        );
                        if (mounted) setState(() {});
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
            ] else ...[
              panel(
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(s.recentWorkouts, style: theme.textTheme.titleMedium),
                    const SizedBox(height: 8),
                    Text(
                      s.recentWorkoutsEmpty,
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
            ],
            LayoutBuilder(
              builder: (_, box) {
                final width = (box.maxWidth - 8) / 2;
                return Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final tool in widget.tools)
                      SizedBox(
                        width: width,
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            alignment: Alignment.centerLeft,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 12,
                            ),
                          ),
                          onPressed: () => open(tool.label, tool.page),
                          child: Row(
                            children: [
                              Icon(tool.icon, size: 20),
                              const SizedBox(width: 8),
                              Flexible(child: Text(tool.label)),
                            ],
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
