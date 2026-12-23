import 'package:flutter/services.dart' show rootBundle;
import 'package:material_ui/material_ui.dart';

import '../../../core/forge_components.dart';
import '../../../core/strings.dart';
import '../../../infrastructure/forge_database.dart';

String _presetLevelLabel(BuildContext context, String level) => switch (level) {
  'beginner_intermediate' => tr(context, 'Beginner–Intermediate', '初學至中階'),
  'intermediate' => tr(context, 'Intermediate', '中階'),
  'advanced' => tr(context, 'Advanced', '進階'),
  _ => level,
};

String _presetFrequencyLabel(BuildContext context, int days) =>
    ForgeStrings.of(context).daysPerWeek(days);

/// Default-variant totals for a preset card: exercises and estimated minutes
/// per training day (work + prescribed rest, rounded to 5 minutes).
(int, int) _presetTotals(PresetCatalog catalog, PresetProgram program) {
  var exercises = 0, seconds = 0, days = 0;
  for (final day in program.days) {
    if (day.isRest) continue;
    final variant = catalog.dayGroups[day.groupId]!.variantByLabel(
      day.defaultVariant!,
    );
    days++;
    exercises += variant.exercises.length;
    for (final ex in variant.exercises) {
      seconds += ex.sets * (45 + ex.restSeconds);
    }
  }
  final perDay = days == 0 ? 0 : (seconds / days / 60 / 5).round() * 5;
  return (exercises, perDay);
}

class PresetProgramsPage extends StatefulWidget {
  const PresetProgramsPage({
    super.key,
    required this.database,
    this.catalogJson,
  });

  final ForgeDatabase database;
  final String? catalogJson;

  @override
  State<PresetProgramsPage> createState() => _PresetProgramsPageState();
}

class _PresetProgramsPageState extends State<PresetProgramsPage> {
  late Future<PresetCatalog> _catalogFuture;

  @override
  void initState() {
    super.initState();
    _catalogFuture = _loadCatalog();
  }

  Future<PresetCatalog> _loadCatalog() async {
    final raw =
        widget.catalogJson ??
        await rootBundle.loadString(PresetCatalog.assetPath);
    return PresetCatalog.parse(raw);
  }

  Future<void> _openProgram(
    PresetCatalog catalog,
    PresetProgram program,
  ) async {
    final created = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => PresetProgramDetailPage(
          database: widget.database,
          catalog: catalog,
          program: program,
        ),
      ),
    );
    if (mounted && created == true) {
      Navigator.of(context).pop(true);
    }
  }

  void _showGuide(PresetCatalog catalog) {
    final zh = Localizations.localeOf(context).languageCode == 'zh';
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.65,
          maxChildSize: 0.9,
          builder: (_, controller) => ListView(
            controller: controller,
            padding: const EdgeInsets.all(20),
            children: [
              Text(
                tr(ctx, 'Programming & technique guide', '課表與技巧說明'),
                style: Theme.of(ctx).textTheme.titleLarge,
              ),
              const SizedBox(height: 12),
              Text(
                tr(
                  ctx,
                  'All listed sets are working sets (warm-up sets excluded). RIR and rest times are targets. Optional final-set techniques are off by default.',
                  '表列組數皆為正式組（不含熱身組）。RIR 與組間休息為建議目標；選用末組強度技巧預設關閉。',
                ),
                style: Theme.of(ctx).textTheme.bodyMedium,
              ),
              const SizedBox(height: 8),
              Text(
                ForgeStrings.of(ctx).rirHint,
                style: Theme.of(ctx).textTheme.bodySmall,
              ),
              const SizedBox(height: 16),
              ForgeSection(title: tr(ctx, 'Techniques', '選用強度技巧')),
              for (final tech in catalog.techniques.values) ...[
                Text(
                  tech.localizedLabel(zh),
                  style: Theme.of(ctx).textTheme.titleSmall,
                ),
                const SizedBox(height: 4),
                Text(tech.guidance, style: Theme.of(ctx).textTheme.bodySmall),
                const SizedBox(height: 12),
              ],
              ForgeSection(title: tr(ctx, 'Guidelines', '訓練指引')),
              for (final entry in catalog.rules.entries) ...[
                Text(
                  '${entry.key}: ${entry.value}',
                  style: Theme.of(ctx).textTheme.bodySmall,
                ),
                const SizedBox(height: 8),
              ],
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final zh = Localizations.localeOf(context).languageCode == 'zh';
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(title: Text(tr(context, 'Presets', '預設課表庫'))),
      body: FutureBuilder<PresetCatalog>(
        future: _catalogFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError || !snapshot.hasData) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: ForgePanel(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        tr(
                          context,
                          'Could not load offline presets.',
                          '無法載入離線預設課表庫。',
                        ),
                        style: theme.textTheme.titleMedium,
                      ),
                      const SizedBox(height: 12),
                      OutlinedButton(
                        onPressed: () {
                          setState(() {
                            _catalogFuture = _loadCatalog();
                          });
                        },
                        child: Text(tr(context, 'Retry', '重試')),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }

          final catalog = snapshot.data!;
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 800),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                children: [
                  ForgeHeading(
                    title: tr(context, 'Offline preset programs', '離線預設課表'),
                    subtitle: tr(
                      context,
                      'Preview any 7-day plan, choose A/B/C per day, and create an editable local copy.',
                      '預覽七日課表、為每個訓練日選擇 A/B/C 變體，並建立可編輯的本機課表。',
                    ),
                    actions: [
                      IconButton(
                        tooltip: tr(
                          context,
                          'Programming & technique guide',
                          '課表與技巧說明',
                        ),
                        onPressed: () => _showGuide(catalog),
                        icon: const Icon(Icons.info_outline),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  for (final program in catalog.programs) ...[
                    Material(
                      color: colors.surface,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                        side: BorderSide(color: colors.outlineVariant),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: () => _openProgram(catalog, program),
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    child: Text(
                                      program.localizedName(zh),
                                      style: theme.textTheme.titleLarge,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Icon(
                                    Icons.chevron_right,
                                    color: colors.onSurfaceVariant,
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 8,
                                runSpacing: 6,
                                children: [
                                  _MetaBadge(
                                    label: _presetFrequencyLabel(
                                      context,
                                      program.trainingDaysCount,
                                    ),
                                    accent: true,
                                  ),
                                  _MetaBadge(
                                    label: _presetLevelLabel(
                                      context,
                                      program.level,
                                    ),
                                  ),
                                  _MetaBadge(
                                    label: ForgeStrings.of(context)
                                        .exerciseCount(
                                          _presetTotals(catalog, program).$1,
                                        ),
                                  ),
                                  _MetaBadge(
                                    label: tr(
                                      context,
                                      '≈${_presetTotals(catalog, program).$2} min / session',
                                      '每堂約 ${_presetTotals(catalog, program).$2} 分鐘',
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              Text(
                                'Focus on ${program.localizedFocus(zh)}',
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                              const SizedBox(height: 10),
                              Text(
                                _scheduleSummary(context, catalog, program, zh),
                                style: theme.textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  String _scheduleSummary(
    BuildContext context,
    PresetCatalog catalog,
    PresetProgram program,
    bool zh,
  ) {
    final labels = <String>[];
    for (final day in program.days) {
      if (day.isRest) {
        labels.add(ForgeStrings.of(context).restDay);
      } else {
        final group = catalog.dayGroups[day.groupId]!;
        labels.add('${group.localizedName(zh)} ${day.defaultVariant}');
      }
    }
    return labels.join(' · ');
  }
}

class _MetaBadge extends StatelessWidget {
  const _MetaBadge({required this.label, this.accent = false});
  final String label;
  final bool accent;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: accent
            ? colors.primary.withValues(alpha: 0.14)
            : colors.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: accent
              ? colors.primary.withValues(alpha: 0.45)
              : colors.outlineVariant,
        ),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
          color: accent ? colors.primary : colors.onSurface,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class PresetProgramDetailPage extends StatefulWidget {
  const PresetProgramDetailPage({
    super.key,
    required this.database,
    required this.catalog,
    required this.program,
  });

  final ForgeDatabase database;
  final PresetCatalog catalog;
  final PresetProgram program;

  @override
  State<PresetProgramDetailPage> createState() =>
      _PresetProgramDetailPageState();
}

class _PresetProgramDetailPageState extends State<PresetProgramDetailPage> {
  late final PresetProgramRepository _presetRepo;
  late Map<int, String> _selectedVariants;
  int _startWeekday = 1;
  final Map<String, String> _substitutions = {};
  bool _creating = false;

  @override
  void initState() {
    super.initState();
    _presetRepo = PresetProgramRepository(widget.database);
    _selectedVariants = PresetCatalog.defaultVariantsFor(widget.program);
  }

  Map<String, Exercise> _loadDbExercises() {
    final rows = ExerciseRepository(widget.database)
        .list(includeArchived: true);
    return {for (final e in rows) e.id: e};
  }

  void _applyAcrossPlan(String label) {
    setState(() {
      _selectedVariants = PresetCatalog.applyVariantAcrossPlan(
        widget.program,
        label,
      );
    });
  }

  Future<String?> _pickSubstitution(
    PresetExerciseIssue issue,
    List<Exercise> activeChoices,
    bool zh,
  ) {
    return showDialog<String>(
      context: context,
      builder: (ctx) => _SingleSubstitutionDialog(
        issue: issue,
        choices: activeChoices,
        zh: zh,
      ),
    );
  }

  Future<bool> _resolveMissingExercises(
    List<PresetExerciseIssue> issues,
    bool zh,
  ) async {
    final activeChoices = ExerciseRepository(widget.database)
        .list()
        .where(
          (e) =>
              e.measurement != ExerciseMeasurement.time &&
              e.measurement != ExerciseMeasurement.distance,
        )
        .toList(growable: false);
    if (activeChoices.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(ForgeStrings.of(context).noAvailableExercises),
          ),
        );
      }
      return false;
    }

    final resolved = await showDialog<Map<String, String>>(
      context: context,
      builder: (ctx) => _BatchSubstitutionDialog(
        issues: issues,
        choices: activeChoices,
        existingSubstitutions: _substitutions,
        zh: zh,
      ),
    );
    if (!mounted || resolved == null) return false;
    setState(() {
      _substitutions.addAll(resolved);
    });
    return true;
  }

  Future<void> _useProgram() async {
    if (_creating) return;
    final zh = Localizations.localeOf(context).languageCode == 'zh';
    final s = ForgeStrings.of(context);

    var issues = _presetRepo.findUnavailableExercises(
      widget.catalog,
      widget.program,
      _selectedVariants,
      substitutions: _substitutions,
    );
    if (issues.isNotEmpty) {
      final ok = await _resolveMissingExercises(issues, zh);
      if (!mounted || !ok) return;
      issues = _presetRepo.findUnavailableExercises(
        widget.catalog,
        widget.program,
        _selectedVariants,
        substitutions: _substitutions,
      );
      if (issues.isNotEmpty) return;
    }

    final confirmedName = await showDialog<String>(
      context: context,
      builder: (ctx) => _ConfirmUseProgramDialog(
        catalog: widget.catalog,
        program: widget.program,
        selectedVariants: _selectedVariants,
        startWeekday: _startWeekday,
        zh: zh,
      ),
    );
    if (!mounted || confirmedName == null) return;

    setState(() => _creating = true);
    try {
      final result = _presetRepo.materializeProgram(
        catalog: widget.catalog,
        program: widget.program,
        selectedVariants: _selectedVariants,
        startWeekday: _startWeekday,
        customName: confirmedName,
        traditionalChinese: zh,
        substitutions: _substitutions,
      );
      if (!mounted) return;
      await _showCreatedDialog(result);
    } on PresetExerciseUnavailableException catch (e) {
      if (!mounted) return;
      await _resolveMissingExercises(e.issues, zh);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(s.saveError)));
      }
    } finally {
      if (mounted) setState(() => _creating = false);
    }
  }

  Future<void> _showCreatedDialog(PresetMaterializeResult result) async {
    var activated = false;
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(tr(ctx, 'Program created', '課表已建立')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                tr(
                  ctx,
                  '"${result.programName}" was added to your programs with ${result.templateCount} training days and ${result.restSlotCount} rest days.',
                  '已將「${result.programName}」加入你的課表，包含 ${result.templateCount} 個訓練日與 ${result.restSlotCount} 個休息日。',
                ),
              ),
              const SizedBox(height: 10),
              Text(
                activated
                    ? tr(
                        ctx,
                        'Set as your active training program.',
                        '已設為目前的訓練課表。',
                      )
                    : tr(
                        ctx,
                        'Your current active program and workout history were not changed.',
                        '你目前的課表與訓練紀錄保持不變。',
                      ),
                style: Theme.of(ctx).textTheme.bodySmall,
              ),
            ],
          ),
          actions: [
            if (!activated)
              OutlinedButton(
                onPressed: () {
                  widget.database.setPreference(
                    'selected_training_program',
                    result.programId,
                  );
                  setDialogState(() => activated = true);
                },
                child: Text(tr(ctx, 'Set as active', '設為目前課表')),
              ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(tr(ctx, 'Done', '完成')),
            ),
          ],
        ),
      ),
    );
    if (mounted) {
      Navigator.of(context).pop(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final zh = Localizations.localeOf(context).languageCode == 'zh';
    final s = ForgeStrings.of(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dbMap = _loadDbExercises();
    final activeChoices =
        dbMap.values
            .where(
              (e) =>
                  !e.archived &&
                  e.measurement != ExerciseMeasurement.time &&
                  e.measurement != ExerciseMeasurement.distance,
            )
            .toList(growable: false)
          ..sort(
            (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
          );
    final issues = _presetRepo.findUnavailableExercises(
      widget.catalog,
      widget.program,
      _selectedVariants,
      substitutions: _substitutions,
    );
    final issuesById = {for (final i in issues) i.exerciseId: i};

    return Scaffold(
      appBar: AppBar(title: Text(widget.program.localizedName(zh))),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 800),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
            children: [
              ForgePanel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        _MetaBadge(
                          label: _presetFrequencyLabel(
                            context,
                            widget.program.trainingDaysCount,
                          ),
                          accent: true,
                        ),
                        _MetaBadge(
                          label: _presetLevelLabel(
                            context,
                            widget.program.level,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'Focus on ${widget.program.localizedFocus(zh)}',
                      style: theme.textTheme.bodyMedium,
                    ),
                    const SizedBox(height: 14),
                    DropdownButtonFormField<int>(
                      initialValue: _startWeekday,
                      isExpanded: true,
                      decoration: InputDecoration(
                        labelText: tr(context, 'Starting weekday', '每週起始日'),
                      ),
                      items: [
                        for (var day = 1; day <= 7; day++)
                          DropdownMenuItem(
                            value: day,
                            child: Text(s.weekdayName(day)),
                          ),
                      ],
                      onChanged: _creating
                          ? null
                          : (value) {
                              if (value != null) {
                                setState(() => _startWeekday = value);
                              }
                            },
                    ),
                    const SizedBox(height: 14),
                    Text(
                      tr(context, 'Apply A/B/C across plan', '套用 A/B/C 至整週課表'),
                      style: theme.textTheme.labelLarge,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      tr(
                        context,
                        'Shifts each training day cyclically from its default; edit any day below independently.',
                        '依各日預設循環切換 A/B/C；下方仍可逐日獨立調整。',
                      ),
                      style: theme.textTheme.bodySmall,
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final label in PresetCatalog.variantLabels)
                          OutlinedButton(
                            onPressed: _creating
                                ? null
                                : () => _applyAcrossPlan(label),
                            child: Text(
                              label == 'A'
                                  ? tr(context, 'Apply A (default)', '套用 A（預設）')
                                  : tr(context, 'Apply $label', '套用 $label'),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              if (issues.isNotEmpty) ...[
                const SizedBox(height: 12),
                ForgePanel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        tr(
                          context,
                          'Unavailable exercises in your library',
                          '動作庫中有無法使用的動作',
                        ),
                        style: theme.textTheme.titleSmall?.copyWith(
                          color: colors.error,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        tr(
                          context,
                          'Choose a substitute before creating the program, or tap Use program to resolve them.',
                          '建立課表前請先選擇替代動作，或點擊「使用此課表」一併替換。',
                        ),
                        style: theme.textTheme.bodySmall,
                      ),
                      const SizedBox(height: 8),
                      for (final issue in issues)
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  '${issue.localizedName(zh)} (${issue.isArchived ? tr(context, 'Archived', '已封存') : tr(context, 'Missing', '未收錄')})',
                                  style: theme.textTheme.bodySmall,
                                ),
                              ),
                              TextButton(
                                onPressed: _creating
                                    ? null
                                    : () async {
                                        final picked = await _pickSubstitution(
                                          issue,
                                          activeChoices,
                                          zh,
                                        );
                                        if (mounted && picked != null) {
                                          setState(() {
                                            _substitutions[issue.exerciseId] =
                                                picked;
                                          });
                                        }
                                      },
                                child: Text(tr(context, 'Substitute', '替換')),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 16),
              ForgeSection(title: tr(context, '7-day preview', '七日課表預覽')),
              for (final day in widget.program.days) ...[
                _buildDayCard(
                  context,
                  day,
                  zh,
                  dbMap,
                  issuesById,
                  activeChoices,
                ),
                const SizedBox(height: 12),
              ],
            ],
          ),
        ),
      ),
      bottomNavigationBar: DecoratedBox(
        decoration: BoxDecoration(
          color: colors.surface,
          border: Border(top: BorderSide(color: colors.outlineVariant)),
        ),
        child: SafeArea(
          minimum: const EdgeInsets.fromLTRB(16, 10, 16, 12),
          child: Center(
            heightFactor: 1,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 800),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _creating ? null : _useProgram,
                  icon: const Icon(Icons.playlist_add_check),
                  label: Text(
                    _creating ? s.working : tr(context, 'Use program', '使用此課表'),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDayCard(
    BuildContext context,
    PresetProgramDay day,
    bool zh,
    Map<String, Exercise> dbMap,
    Map<String, PresetExerciseIssue> issuesById,
    List<Exercise> activeChoices,
  ) {
    final s = ForgeStrings.of(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final mappedWeekday = PresetCatalog.remapWeekday(day.day, _startWeekday);
    final dayHeader = tr(
      context,
      'Day ${day.day} · ${s.weekdayName(mappedWeekday)}',
      '第 ${day.day} 天 · ${s.weekdayName(mappedWeekday)}',
    );

    if (day.isRest) {
      return ForgePanel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(dayHeader, style: theme.textTheme.bodySmall),
                ),
                _MetaBadge(label: s.restDay),
              ],
            ),
            const SizedBox(height: 6),
            Text(s.restDay, style: theme.textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(
              tr(
                context,
                'Recovery day — cannot start a workout.',
                '恢復日 — 無法從此日開始訓練。',
              ),
              style: theme.textTheme.bodySmall,
            ),
          ],
        ),
      );
    }

    final group = widget.catalog.dayGroups[day.groupId]!;
    final selectedLabel = _selectedVariants[day.day] ?? day.defaultVariant!;
    final variant = group.variantByLabel(selectedLabel);

    return ForgePanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(dayHeader, style: theme.textTheme.bodySmall),
              ),
              _MetaBadge(
                label: s.workingSetCount(variant.workingSets),
                accent: true,
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            '${group.localizedName(zh)} $selectedLabel',
            style: theme.textTheme.titleLarge,
          ),
          const SizedBox(height: 4),
          Text(
            'Focus on ${variant.localizedFocus(zh)}',
            style: theme.textTheme.bodyMedium?.copyWith(color: colors.primary),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: SegmentedButton<String>(
              key: ValueKey('preset_day_picker_${day.day}'),
              showSelectedIcon: false,
              segments: [
                for (final label in PresetCatalog.variantLabels)
                  ButtonSegment<String>(
                    value: label,
                    label: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        label == day.defaultVariant
                            ? '$label · ${tr(context, 'Default', '預設')}'
                            : label,
                        maxLines: 1,
                      ),
                    ),
                  ),
              ],
              selected: {selectedLabel},
              onSelectionChanged: _creating
                  ? null
                  : (selection) {
                      setState(() {
                        _selectedVariants[day.day] = selection.first;
                      });
                    },
            ),
          ),
          const SizedBox(height: 14),
          const Divider(),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Text(
                  tr(context, 'Exercise', '動作'),
                  style: theme.textTheme.labelLarge,
                ),
              ),
              SizedBox(
                width: 52,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    tr(context, 'Sets', '組數'),
                    textAlign: TextAlign.center,
                    style: theme.textTheme.labelLarge,
                  ),
                ),
              ),
              SizedBox(
                width: 68,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: AlignmentDirectional.centerEnd,
                  child: Text(
                    tr(context, 'Reps', '次數'),
                    textAlign: TextAlign.end,
                    style: theme.textTheme.labelLarge,
                  ),
                ),
              ),
            ],
          ),
          for (final ex in variant.exercises) ...[
            const SizedBox(height: 10),
            const Divider(),
            const SizedBox(height: 10),
            _buildExerciseRow(
              context,
              ex,
              zh,
              dbMap,
              issuesById[ex.exerciseId],
              activeChoices,
            ),
          ],
          const SizedBox(height: 12),
          const Divider(),
          Theme(
            data: theme.copyWith(dividerColor: Colors.transparent),
            child: Material(
              type: MaterialType.transparency,
              child: ExpansionTile(
                tilePadding: EdgeInsets.zero,
                childrenPadding: const EdgeInsets.only(bottom: 4),
                title: Text(
                  tr(context, 'Technique, RIR & rest notes', 'RIR、休息與選用技巧備註'),
                  style: theme.textTheme.labelLarge,
                ),
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      tr(
                        context,
                        'Working sets only (warm-ups excluded). Optional techniques are off by default; enable at most one per session.',
                        '僅計算正式組（不含熱身組）。選用強度技巧預設關閉，每次訓練建議最多啟用一項。',
                      ),
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(s.rirHint, style: theme.textTheme.bodySmall),
                  ),
                  const SizedBox(height: 8),
                  for (final ex in variant.exercises)
                    _buildExerciseDetailNote(context, ex, zh, dbMap),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildExerciseRow(
    BuildContext context,
    PresetExercise ex,
    bool zh,
    Map<String, Exercise> dbMap,
    PresetExerciseIssue? issue,
    List<Exercise> activeChoices,
  ) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final substitutedId = _substitutions[ex.exerciseId];
    final displayName = _presetRepo.resolveExerciseName(
      ex,
      traditionalChinese: zh,
      dbExercisesById: dbMap,
      substitutions: _substitutions,
    );

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(displayName),
              Text(
                '${ex.sets} × ${ex.repsLabel} · ${tr(context, 'Rest ${ex.restSeconds}s', '休息 ${ex.restSeconds} 秒')} · RIR ${ex.rir}',
                style: theme.textTheme.bodySmall,
              ),
              if (substitutedId != null && issue == null)
                Text(
                  tr(
                    context,
                    'Substituted for ${ex.localizedName(zh)}',
                    '已替換原動作：${ex.localizedName(zh)}',
                  ),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.primary,
                  ),
                ),
              if (issue != null)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Wrap(
                    spacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        issue.isArchived
                            ? tr(context, 'Archived in library', '動作庫中已封存')
                            : tr(context, 'Missing from library', '動作庫中找不到'),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.error,
                        ),
                      ),
                      TextButton(
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          minimumSize: const Size(48, 36),
                        ),
                        onPressed: _creating
                            ? null
                            : () async {
                                final picked = await _pickSubstitution(
                                  issue,
                                  activeChoices,
                                  zh,
                                );
                                if (mounted && picked != null) {
                                  setState(() {
                                    _substitutions[issue.exerciseId] = picked;
                                  });
                                }
                              },
                        child: Text(tr(context, 'Substitute', '替換')),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        SizedBox(
          width: 52,
          child: Text('${ex.sets}', textAlign: TextAlign.center),
        ),
        SizedBox(
          width: 68,
          child: Text(ex.repsLabel, textAlign: TextAlign.end),
        ),
      ],
    );
  }

  Widget _buildExerciseDetailNote(
    BuildContext context,
    PresetExercise ex,
    bool zh,
    Map<String, Exercise> dbMap,
  ) {
    final theme = Theme.of(context);
    final name = _presetRepo.resolveExerciseName(
      ex,
      traditionalChinese: zh,
      dbExercisesById: dbMap,
      substitutions: _substitutions,
    );
    final tech = ex.optionalFinalSetTechnique == null
        ? null
        : widget.catalog.techniques[ex.optionalFinalSetTechnique!];
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '$name · RIR ${ex.rir} · ${tr(context, 'Rest ${ex.restSeconds}s', '休息 ${ex.restSeconds}s')}',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurface,
              ),
            ),
            if (tech != null)
              Text(
                tr(
                  context,
                  'Optional final set (off by default): ${tech.label} — ${tech.guidance}',
                  '選用末組技巧（預設關閉）：${tech.localizedLabel(zh)} — ${tech.guidance}',
                ),
                style: theme.textTheme.bodySmall,
              ),
            if (ex.cue != null)
              Text(
                tr(context, 'Cue: ${ex.cue}', '提示：${ex.cue}'),
                style: theme.textTheme.bodySmall,
              ),
          ],
        ),
      ),
    );
  }
}

class _SingleSubstitutionDialog extends StatefulWidget {
  const _SingleSubstitutionDialog({
    required this.issue,
    required this.choices,
    required this.zh,
  });

  final PresetExerciseIssue issue;
  final List<Exercise> choices;
  final bool zh;

  @override
  State<_SingleSubstitutionDialog> createState() =>
      _SingleSubstitutionDialogState();
}

class _SingleSubstitutionDialogState extends State<_SingleSubstitutionDialog> {
  late String selectedId;

  @override
  void initState() {
    super.initState();
    selectedId = widget.choices.first.id;
  }

  @override
  Widget build(BuildContext context) {
    final s = ForgeStrings.of(context);
    return AlertDialog(
      title: Text(tr(context, 'Replace unavailable exercise', '替換無法使用的動作')),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              tr(
                context,
                '"${widget.issue.localizedName(widget.zh)}" is ${widget.issue.isArchived ? 'archived' : 'missing'} in your library. Select an active replacement:',
                '「${widget.issue.localizedName(widget.zh)}」在你的動作庫中${widget.issue.isArchived ? '已封存' : '不存在'}。請選擇替代動作：',
              ),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: selectedId,
              isExpanded: true,
              decoration: InputDecoration(labelText: s.chooseExercise),
              items: [
                for (final ex in widget.choices)
                  DropdownMenuItem(
                    value: ex.id,
                    child: Text(ex.name, overflow: TextOverflow.ellipsis),
                  ),
              ],
              onChanged: (v) {
                if (v != null) setState(() => selectedId = v);
              },
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(s.cancel),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, selectedId),
          child: Text(tr(context, 'Apply substitute', '套用替換')),
        ),
      ],
    );
  }
}

class _BatchSubstitutionDialog extends StatefulWidget {
  const _BatchSubstitutionDialog({
    required this.issues,
    required this.choices,
    required this.existingSubstitutions,
    required this.zh,
  });

  final List<PresetExerciseIssue> issues;
  final List<Exercise> choices;
  final Map<String, String> existingSubstitutions;
  final bool zh;

  @override
  State<_BatchSubstitutionDialog> createState() =>
      _BatchSubstitutionDialogState();
}

class _BatchSubstitutionDialogState extends State<_BatchSubstitutionDialog> {
  late final Map<String, String> selected;

  @override
  void initState() {
    super.initState();
    final choiceIds = {for (final c in widget.choices) c.id};
    selected = {
      for (final issue in widget.issues)
        issue.exerciseId:
            choiceIds.contains(widget.existingSubstitutions[issue.exerciseId])
            ? widget.existingSubstitutions[issue.exerciseId]!
            : widget.choices.first.id,
    };
  }

  @override
  Widget build(BuildContext context) {
    final s = ForgeStrings.of(context);
    return AlertDialog(
      title: Text(tr(context, 'Substitute unavailable exercises', '替換無法使用的動作')),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              tr(
                context,
                'Archived or missing catalog exercises are never unarchived automatically. Pick valid replacements or cancel:',
                '系統不會自動解除封存或建立重複動作。請為以下項目選擇替代動作或取消：',
              ),
            ),
            const SizedBox(height: 12),
            for (final issue in widget.issues) ...[
              Text(
                '${issue.localizedName(widget.zh)} (${issue.isArchived ? tr(context, 'Archived', '已封存') : tr(context, 'Missing', '未收錄')})',
                style: Theme.of(context).textTheme.labelLarge,
              ),
              const SizedBox(height: 6),
              DropdownButtonFormField<String>(
                initialValue: selected[issue.exerciseId],
                isExpanded: true,
                decoration: InputDecoration(labelText: s.chooseExercise),
                items: [
                  for (final ex in widget.choices)
                    DropdownMenuItem(
                      value: ex.id,
                      child: Text(ex.name, overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: (v) {
                  if (v != null) {
                    setState(() => selected[issue.exerciseId] = v);
                  }
                },
              ),
              const SizedBox(height: 12),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(s.cancel),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, selected),
          child: Text(tr(context, 'Continue', '繼續')),
        ),
      ],
    );
  }
}

class _ConfirmUseProgramDialog extends StatefulWidget {
  const _ConfirmUseProgramDialog({
    required this.catalog,
    required this.program,
    required this.selectedVariants,
    required this.startWeekday,
    required this.zh,
  });

  final PresetCatalog catalog;
  final PresetProgram program;
  final Map<int, String> selectedVariants;
  final int startWeekday;
  final bool zh;

  @override
  State<_ConfirmUseProgramDialog> createState() =>
      _ConfirmUseProgramDialogState();
}

class _ConfirmUseProgramDialogState extends State<_ConfirmUseProgramDialog> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _name;

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(
      text: widget.program.localizedName(widget.zh),
    );
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = ForgeStrings.of(context);
    return AlertDialog(
      title: Text(tr(context, 'Create local program?', '建立本機課表？')),
      content: Form(
        key: _form,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextFormField(
                controller: _name,
                decoration: InputDecoration(labelText: s.programName),
                maxLength: 100,
                validator: (value) => value == null || value.trim().isEmpty
                    ? s.requiredField
                    : null,
              ),
              const SizedBox(height: 8),
              Text(
                tr(
                  context,
                  'Starts on ${s.weekdayName(widget.startWeekday)}. Creates an independent editable weekly copy without altering existing programs, history, or your active program.',
                  '每週從${s.weekdayName(widget.startWeekday)}開始。將建立獨立可編輯的每週課表，不會更動既有課表、訓練紀錄或目前課表。',
                ),
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 10),
              for (final day in widget.program.days)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Text(
                    '${s.weekdayName(PresetCatalog.remapWeekday(day.day, widget.startWeekday))}: ${day.isRest ? s.restDay : '${widget.catalog.dayGroups[day.groupId]!.localizedName(widget.zh)} ${widget.selectedVariants[day.day] ?? day.defaultVariant}'}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(s.cancel),
        ),
        FilledButton(
          onPressed: () {
            if (_form.currentState!.validate()) {
              Navigator.pop(context, _name.text.trim());
            }
          },
          child: Text(tr(context, 'Create program', '建立課表')),
        ),
      ],
    );
  }
}
