part of 'nutrition_page.dart';

String goalTitle(BuildContext c, PhaseGoal g) => switch (g) {
  PhaseGoal.bulk => tr(c, 'Bulk', '增肌'),
  PhaseGoal.cut => tr(c, 'Cut', '減脂'),
  PhaseGoal.maintain => tr(c, 'Maintain', '維持'),
};
String macroText(BuildContext c, NutritionTargets v) =>
    '${_n(v.kcal)} kcal · ${tr(c, "P", "蛋白")} ${_n(v.protein)} g · ${tr(c, "C", "碳水")} ${_n(v.carbs)} g · ${tr(c, "F", "脂肪")} ${_n(v.fat)} g';

class PlanSummary extends StatelessWidget {
  const PlanSummary({
    super.key,
    required this.repo,
    required this.date,
    required this.open,
    this.compact = false,
  });
  final WellnessRepository repo;
  final DateTime date;
  final VoidCallback open;
  final bool compact;
  @override
  Widget build(BuildContext context) {
    final p = repo.planForDay(date);
    if (p == null) {
      return compact
          ? const SizedBox.shrink()
          : OutlinedButton.icon(
              onPressed: open,
              icon: const Icon(Icons.calendar_month),
              label: Text(tr(context, 'Create or review plan', '建立或查看營養計畫')),
            );
    }
    final i = p.index(date), week = '${i + 1} / ${p.phase.weeks}';
    final title = Text(
      '${goalTitle(context, p.phase.goal)} · ${tr(context, "Week $week", "第 $week 週")} · ${_n(p.phase.targetAt(i + 1))} kg',
      style: const TextStyle(fontFeatures: [FontFeature.tabularFigures()]),
    );
    if (compact) {
      return TextButton(
        style: TextButton.styleFrom(minimumSize: const Size(0, 44)),
        onPressed: open,
        child: title,
      );
    }
    return Material(
      color: Colors.transparent,
      child: ExpansionTile(
        key: PageStorageKey('plan-${dayKey(p.phase.start)}-$i'),
        title: title,
        children: [
          Text(
            macroText(context, p.targets[i]),
            style: const TextStyle(
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
          TextButton(
            style: TextButton.styleFrom(minimumSize: const Size(0, 44)),
            onPressed: open,
            child: Text(tr(context, 'Review weeks', '查看每週計畫')),
          ),
        ],
      ),
    );
  }
}

class PlanEditor extends StatefulWidget {
  const PlanEditor({
    super.key,
    required this.repo,
    required this.day,
    this.estimate = false,
  });
  final WellnessRepository repo;
  final DateTime day;
  final bool estimate;
  @override
  State<PlanEditor> createState() => _PlanState();
}

class _PlanState extends State<PlanEditor> {
  WellnessRepository get repo => widget.repo;
  final today = calendarDay(DateTime.now());
  late final logs = repo.weights(today);
  late final saved = repo.plans;
  final fields = <String, String>{};
  WeeklyPlan? original, preview;
  NutritionTargets? manual;
  int step = 0;
  String? error;
  bool saving = false;
  bool dirty = false;
  bool questionnaireUpdated = false;
  late final Map<String, String> questionnaire;
  String t(String a, String b) => tr(context, a, b);
  PhaseGoal get goal => PhaseGoal.values.byName(fields['goal']!);
  double numOf(String k) => double.parse(fields[k] ?? '');

  /// Fingerprint of the questionnaire answers a draft was saved under.
  /// If the questionnaire is redone afterwards, its goal/start/weeks
  /// re-prefill the draft instead of the stale draft silently winning.
  String get _qKey =>
      '${questionnaire['goal'] ?? ''}|${questionnaire['start'] ?? ''}|${questionnaire['weeks'] ?? ''}';
  String get _qGoal =>
      PhaseGoal.values.any((g) => g.name == questionnaire['goal'])
      ? questionnaire['goal']!
      : 'maintain';
  String get _qWeeks {
    final n = int.tryParse(questionnaire['weeks'] ?? '') ?? 0;
    return n >= 1 && n <= 104 ? '$n' : '12';
  }

  String get _qDate => WellnessRepository.validDay(questionnaire['start'] ?? '')
      ? questionnaire['start']!
      : dayKey(today);

  /// Merge the saved draft over [fields]. When the questionnaire changed
  /// since the draft was saved, goal/date/weeks come from [prefill]
  /// (the latest answers) and the rest of the draft is kept.
  void mergeDraft(Map<String, String> prefill) {
    final draft = repo.database.preference('nutrition_draft_v1') ?? '';
    if (draft.isNotEmpty) {
      try {
        final data = Map<String, String>.from(jsonDecode(draft) as Map);
        fields.addAll(data);
        if (data['_q'] != null && data['_q'] != _qKey) {
          questionnaireUpdated = true;
          fields.addAll(prefill);
        }
      } catch (_) {
        // A corrupt draft must not block opening the editor.
      }
    }
    fields['_q'] = _qKey;
    if (!PhaseGoal.values.any((g) => g.name == fields['goal'])) {
      fields['goal'] = _qGoal;
    }
    if (!WellnessRepository.validDay(fields['date'] ?? '')) {
      fields['date'] = prefill['date'] ?? _qDate;
    }
  }

  void saveDraft() {
    final data = Map<String, String>.of(fields);
    if (!PhaseGoal.values.any((g) => g.name == data['goal'])) {
      data['goal'] = _qGoal;
    }
    if (!WellnessRepository.validDay(data['date'] ?? '')) {
      data['date'] = _qDate;
    }
    repo.database.setPreference('nutrition_draft_v1', jsonEncode(data));
  }

  @override
  void initState() {
    super.initState();
    questionnaire = LocalAccount(repo.database).read();
    final prefill = {'goal': _qGoal, 'weeks': _qWeeks, 'date': _qDate};
    fields.addAll({
      ...prefill,
      'mode': widget.estimate
          ? 'estimate'
          : repo.targets == null
          ? 'manual'
          : 'keep',
      if (logs.isNotEmpty) 'kg': logs.values.first.toString(),
    });
    mergeDraft(prefill);
    syncWeightFromPhysique();
    fillManualFields();
    if ((fields['activity'] ?? '').isEmpty) fields['activity'] = '1.55';
    if (goal == PhaseGoal.maintain) {
      fields['delta'] = '0';
    }
    if (saved.isNotEmpty) {
      review(repo.planForDay(widget.day) ?? saved.last);
    }
  }

  /// Physique（daily_metrics）是體重的來源：今天有記錄就以它為準，
  /// 草稿裡的舊體重不能蓋掉；沒填時用最近一次記錄預填。
  void syncWeightFromPhysique() {
    if (logs.isEmpty) return;
    if (dayKey(logs.keys.first) == dayKey(today) ||
        (fields['kg'] ?? '').isEmpty) {
      fields['kg'] = logs.values.first.toString();
    }
  }

  void fillManualFields() {
    final source = manual ?? repo.targets;
    if (source == null) return;
    if ((fields['mkcal'] ?? '').isEmpty) fields['mkcal'] = _n(source.kcal);
    if ((fields['mprotein'] ?? '').isEmpty) {
      fields['mprotein'] = _n(source.protein);
    }
    if ((fields['mcarbs'] ?? '').isEmpty) fields['mcarbs'] = _n(source.carbs);
    if ((fields['mfat'] ?? '').isEmpty) fields['mfat'] = _n(source.fat);
  }

  void review(WeeklyPlan p) {
    original = preview = p;
    step = 3;
    fields.addAll(p.inputs);
    error = null;
  }

  void fresh() {
    // A new phase prefills from the latest questionnaire answers, not
    // from the phase being reviewed. Overlap is allowed (the new plan
    // replaces the overlapped part), so the start prefills to the
    // questionnaire date, or today when that is already past.
    final qStart = DateTime.tryParse(_qDate);
    final prefill = {
      'goal': _qGoal,
      'weeks': _qWeeks,
      'date': qStart != null && !calendarDay(qStart).isBefore(today)
          ? _qDate
          : dayKey(today),
    };
    setState(() {
      original = preview = null;
      step = 0;
      error = null;
      dirty = false;
      fields.addAll({
        ...prefill,
        'kg': logs.isEmpty ? '' : logs.values.first.toString(),
        'to': '',
        'rate': '',
        'mode': repo.targets == null ? 'manual' : 'keep',
      });
      mergeDraft(prefill);
      syncWeightFromPhysique();
      fillManualFields();
      if (goal == PhaseGoal.maintain) {
        fields['delta'] = '0';
      }
    });
  }

  PhasePlan phase() {
    final from = numOf('kg'),
        to = goal == PhaseGoal.maintain
            ? from
            : (fields['to'] ?? '').isEmpty
            ? from + numOf('rate') * int.parse(fields['weeks']!)
            : numOf('to');
    final rate = fields['rate'] ?? '';
    final date = fields['date']!;
    if (!WellnessRepository.validDay(date)) {
      throw const FormatException();
    }
    return PhasePlan(
      goal: goal,
      start: DateTime.parse(date),
      weeks:
          rate.isEmpty ||
              goal == PhaseGoal.maintain ||
              (fields['to'] ?? '').isEmpty
          ? int.parse(fields['weeks']!)
          : weeksAtRate(from, to, double.parse(rate)),
      rate: rate.isEmpty || goal == PhaseGoal.maintain
          ? null
          : double.parse(rate),
      initialKg: from,
      finalKg: to,
    );
  }

  Future<NutritionTargets?> choose(NutritionTargets? n) =>
      showDialog<NutritionTargets>(
        context: context,
        builder: (_) => _TargetsDialog(initial: n),
      );
  Future<void> next() async {
    if (saving) {
      return;
    }
    try {
      error = null;
      if (step == 0) {
        if (!numOf('kg').isFinite || numOf('kg') <= 0) {
          throw const FormatException();
        }
      } else if (step == 1) {
        final p = phase();
        // Overlapping an existing phase is fine: applying the new
        // plan replaces the overlapped part. Only a plan that already
        // ended is rejected.
        if (p.end.isBefore(today)) {
          setState(
            () => error = t('The plan must end today or later.', '結束日須為今天或之後。'),
          );
          return;
        }
      } else if (step == 2) {
        final p = phase(), mode = fields['mode'];
        final maintenance = <double>[];
        if (mode == 'manual') {
          // Manual 欄位直接顯示在這一步，讀欄位值即可，不再跳 dialog。
          final values = [
            numOf('mkcal'),
            numOf('mprotein'),
            numOf('mcarbs'),
            numOf('mfat'),
          ];
          if (values.any((v) => !v.isFinite || v < 0) ||
              values.first <= 0 ||
              values.first > 20000 ||
              values.skip(1).any((v) => v > 2000)) {
            throw const FormatException();
          }
          manual = NutritionTargets(values[0], values[1], values[2], values[3]);
        }
        final rows = List.generate(p.weeks, (i) {
          if (mode == 'keep') {
            return repo.targets!;
          }
          if (mode == 'manual') {
            return manual!;
          }
          final adjustment =
              goal == PhaseGoal.maintain && (fields['delta'] ?? '').isEmpty
              ? 0.0
              : numOf('delta');
          if (p.finalKg < 25 ||
              p.finalKg > 350 ||
              !['m', 'f'].contains(fields['sex']) ||
              goal == PhaseGoal.bulk && adjustment < 0 ||
              goal == PhaseGoal.cut && adjustment > 0 ||
              goal == PhaseGoal.maintain && adjustment != 0) {
            throw const FormatException();
          }
          NutritionTargets estimate(double a) => NutritionTargets.estimate(
            kg: p.targetAt(i),
            cm: numOf('cm'),
            age: int.parse(fields['age']!),
            male: fields['sex'] == 'm',
            activity: numOf('activity'),
            adjustment: a,
          );
          maintenance.add(estimate(0).kcal);
          return estimate(adjustment);
        });
        preview = WeeklyPlan(
          p,
          rows,
          inputs: Map.of(fields),
          maintenance: maintenance,
        );
      } else {
        saving = true;
        repo.applyPlan(preview!, replacing: original);
        if (original == null) {
          // 新計畫確認的起始體重同步回 Physique（今天的體重記錄）。
          // 修訂既有計畫不寫，避免舊起始體重蓋掉今天的記錄。
          repo.saveMetrics(dayKey(today), {'weight': preview!.phase.initialKg});
        }
        Navigator.pop(context);
        return;
      }
      // Moving on also checkpoints the draft, so leaving mid-flow
      // (or the app being killed) never loses typed answers.
      if (original == null) saveDraft();
      setState(() => step++);
    } catch (_) {
      saving = false;
      if (mounted) {
        setState(
          () => error = step == 2
              ? t(
                  'Check manual targets, adult inputs and adjustment.',
                  '請檢查手動目標、成人估算欄位和調整量。',
                )
              : t(
                  'Check dates, positive weights, direction and duration (1–104 weeks).',
                  '請檢查日期、體重、增減方向與週數（1–104 週）。',
                ),
        );
      }
    }
  }

  Future<void> change(int i) async {
    final p = preview!;
    final n = await choose(p.targets[i]);
    if (!mounted || n == null) {
      return;
    }
    final all = await showDialog<bool>(
      context: context,
      builder: (c) => SimpleDialog(
        title: Text(t('Apply changes', '套用範圍')),
        children: [
          for (final a in [false, true])
            SimpleDialogOption(
              onPressed: () => Navigator.pop(c, a),
              child: Text(
                a ? t('From this week', '本週起所有週') : t('Only this week', '僅本週'),
              ),
            ),
        ],
      ),
    );
    if (!mounted || all == null) {
      return;
    }
    final rows = [...p.targets];
    rows.fillRange(i, all ? rows.length : i + 1, n);
    setState(() => preview = p.revise(rows));
  }

  Widget field(String key, String label) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 7),
    child: TextFormField(
      key: ValueKey(key),
      initialValue: fields[key],
      textInputAction: TextInputAction.next,
      style: const TextStyle(fontFeatures: [FontFeature.tabularFigures()]),
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 16,
        ),
      ),
      keyboardType: const TextInputType.numberWithOptions(
        decimal: true,
        signed: true,
      ),
      onChanged: (v) => setState(() {
        dirty = true;
        fields[key] = v.trim();
      }),
    ),
  );
  Widget choices(String key, Map<String, String> values) => Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      for (final e in values.entries)
        ChoiceChip(
          materialTapTargetSize: MaterialTapTargetSize.padded,
          labelPadding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          label: Text(e.value),
          selected: fields[key] == e.key,
          onSelected: (_) => setState(() {
            dirty = true;
            fields[key] = e.key;
            if (key == 'mode' && e.key == 'manual') fillManualFields();
            // Maintain 的每日調整量固定 0，切過去就預設好。
            if ((key == 'goal' && e.key == 'maintain') ||
                (key == 'mode' &&
                    e.key == 'estimate' &&
                    goal == PhaseGoal.maintain &&
                    (fields['delta'] ?? '').isEmpty)) {
              fields['delta'] = '0';
            }
          }),
        ),
    ],
  );

  /// Back never changes the confirmed plan. While drafting a new phase
  /// it steps back, and leaving keeps the draft resumable.
  void back() {
    if (original != null) {
      Navigator.pop(context);
    } else if (step > 0) {
      saveDraft();
      setState(() {
        error = null;
        step--;
      });
    } else {
      if (dirty) saveDraft();
      Navigator.pop(context);
    }
  }

  bool get _answersDiffer {
    final p = preview;
    if (p == null) return false;
    final q = questionnaire;
    return (q['goal'] ?? '').isNotEmpty && q['goal'] != p.phase.goal.name ||
        (q['start'] ?? '').isNotEmpty && q['start'] != dayKey(p.phase.start) ||
        (int.tryParse(q['weeks'] ?? '') ?? 0) != 0 &&
            int.parse(q['weeks']!) != p.phase.weeks;
  }

  @override
  Widget build(BuildContext context) {
    final p = preview;
    PhasePlan? summary;
    if (step == 1) {
      try {
        summary = phase();
      } catch (_) {
        summary = null;
      }
    }
    return PopScope(
      // System back follows the same path as the AppBar back button;
      // imperative pops (apply / skip) are unaffected.
      canPop: original != null,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) back();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(t('Nutrition plan', '營養計畫')),
          leading: BackButton(onPressed: back),
        ),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 10, 18, 0),
                    child: LinearProgressIndicator(
                      value: (step + 1) / 4,
                      minHeight: 6,
                      borderRadius: BorderRadius.circular(999),
                      backgroundColor: Theme.of(context)
                          .colorScheme
                          .surfaceContainerHigh,
                    ),
                  ),
                  Expanded(
                    child: ListView(
                      key: ValueKey(step),
                      keyboardDismissBehavior:
                          ScrollViewKeyboardDismissBehavior.onDrag,
                      padding: const EdgeInsets.fromLTRB(18, 14, 18, 24),
                      children: [
                        Text(
                          '${step + 1} / 4',
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSurfaceVariant,
                                fontWeight: FontWeight.w600,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          [
                            t('Goal', '目標'),
                            t('Timeline', '期間'),
                            t('Daily targets', '每日目標'),
                            t('Weekly review', '每週回顧'),
                          ][step],
                          style: Theme.of(context).textTheme.headlineSmall
                              ?.copyWith(
                                fontWeight: FontWeight.w700,
                                letterSpacing: -.4,
                              ),
                        ),
                        const SizedBox(height: 6),
                        // One calm sentence per step: what this decides
                        // and that nothing is locked in yet.
                        Text(
                          [
                            t(
                              'Pick a direction and confirm where you start. You can change this later.',
                              '選擇方向並確認起始體重，之後隨時可以調整。',
                            ),
                            t(
                              'How long this phase runs. A slower pace is easier to keep.',
                              '這個階段持續多久。速度慢一點，通常更容易堅持。',
                            ),
                            t(
                              'Your daily calories and macros. Estimate is a starting point, not a rule.',
                              '每日熱量與三大營養素。估算只是起點，不是硬性規定。',
                            ),
                            t(
                              'Check each week, tap edit to adjust, then apply when it looks right.',
                              '逐週檢查，可點編輯調整，確認無誤後再套用。',
                            ),
                          ][step],
                          style: Theme.of(context).textTheme.bodyMedium
                              ?.copyWith(
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSurfaceVariant,
                                height: 1.45,
                              ),
                        ),
                        const SizedBox(height: 18),
                        if (step == 0 && questionnaireUpdated) ...[
                          Text(
                            t(
                              'Prefilled from your latest answers; the rest of your draft is kept.',
                              '已依最新問卷答案預填，草稿其餘內容保留。',
                            ),
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                          const SizedBox(height: 12),
                        ],
                        if (step == 3 &&
                            original != null &&
                            (_answersDiffer ||
                                (repo.database.preference(
                                          'nutrition_draft_v1',
                                        ) ??
                                        '')
                                    .isNotEmpty)) ...[
                          Text(
                            t(
                              'Your current phase stays as-is. Edit it here, or start a new phase — nothing changes until you apply.',
                              '目前階段不會被更動。可在此編輯，或另建新階段；按下套用前都不會變更。',
                            ),
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                          const SizedBox(height: 12),
                        ],
                        if (step == 0) ...[
                          choices('goal', {
                            for (final g in PhaseGoal.values)
                              g.name: goalTitle(context, g),
                          }),
                          if (logs.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 10),
                              child: Text(
                                '${t("Last weight", "上次體重")} · ${dayKey(logs.keys.first)} · ${logs.values.first} kg',
                                style: Theme.of(context).textTheme.bodySmall
                                    ?.copyWith(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onSurfaceVariant,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                              ),
                            ),
                          field('kg', t('Confirm starting kg', '確認起始體重 kg')),
                          if (goal != PhaseGoal.maintain)
                            field(
                              'to',
                              t(
                                'Target kg or enter rate next',
                                '目標 kg 或下一步輸入週速度',
                              ),
                            ),
                          TextButton(
                            onPressed: () async {
                              final n = await choose(repo.targets);
                              if (context.mounted && n != null) {
                                repo.saveTargets(n);
                                Navigator.pop(context);
                              }
                            },
                            child: Text(
                              t('Set baseline outside phases', '設定計畫以外的日常目標'),
                            ),
                          ),
                        ],
                        if (step == 1) ...[
                          OutlinedButton(
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size.fromHeight(52),
                            ),
                            onPressed: () async {
                              final d = await showDatePicker(
                                context: context,
                                initialDate:
                                    DateTime.tryParse(fields['date']!) ?? today,
                                firstDate: DateTime(1900),
                                lastDate: DateTime(2200),
                              );
                              if (mounted && d != null) {
                                setState(() {
                                  dirty = true;
                                  fields['date'] = dayKey(d);
                                });
                              }
                            },
                            child: Text(
                              '${t("Start", "開始")} · ${fields["date"]}',
                              style: const TextStyle(
                                fontFeatures: [FontFeature.tabularFigures()],
                              ),
                            ),
                          ),
                          field('weeks', t('Weeks', '週數')),
                          if (goal != PhaseGoal.maintain)
                            field(
                              'rate',
                              t(
                                'Optional signed kg/week overrides weeks',
                                '選填每週增減 kg（含正負號，取代週數）',
                              ),
                            ),
                          if (summary != null) ...[
                            const SizedBox(height: 8),
                            Text(
                              '${summary.weeks} ${t(summary.weeks == 1 ? "week through" : "weeks through", "週，至")} ${dayKey(summary.end)} · ${((summary.finalKg - summary.initialKg) / summary.weeks).toStringAsFixed(2)} kg / ${t("week", "週")}',
                              style: Theme.of(context).textTheme.bodyMedium
                                  ?.copyWith(
                                    fontWeight: FontWeight.w600,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                            ),
                            if ((summary.finalKg - summary.initialKg).abs() /
                                    summary.weeks >
                                summary.initialKg * .01)
                              Text(
                                t(
                                  'Large change. Review the timeline before applying.',
                                  '每週變化較大，請重新確認時程。',
                                ),
                              ),
                            PhaseGraph(
                              plan: summary,
                              logs: const {},
                              today: today,
                            ),
                            if (original == null &&
                                saved.any(
                                  (s) =>
                                      !summary!.start.isAfter(s.end) &&
                                      !summary.end.isBefore(s.phase.start),
                                ))
                              Padding(
                                padding: const EdgeInsets.only(top: 8),
                                child: Text(
                                  t(
                                    'This will replace your current plan.',
                                    '這會取代你目前的計畫。',
                                  ),
                                  style: Theme.of(context).textTheme.bodySmall
                                      ?.copyWith(
                                        color: Theme.of(context)
                                            .colorScheme
                                            .onSurfaceVariant,
                                      ),
                                ),
                              ),
                          ],
                        ],
                        if (step == 2) ...[
                          choices('mode', {
                            if (repo.targets != null)
                              'keep': t('Keep current', '保留目前數值'),
                            'manual': t('Manual', '手動設定'),
                            'estimate': t('Estimate', '使用估算'),
                          }),
                          if (fields['mode'] == 'manual') ...[
                            field('mkcal', t('Energy (kcal)', '熱量 (kcal)')),
                            field('mprotein', t('Protein (g)', '蛋白質 (g)')),
                            field('mcarbs', t('Carbs (g)', '碳水 (g)')),
                            field('mfat', t('Fat (g)', '脂肪 (g)')),
                          ],
                          if (fields['mode'] == 'estimate') ...[
                            field('cm', t('Height (cm)', '身高 (cm)')),
                            field('age', t('Age (18–100)', '年齡 (18–100)')),
                            const SizedBox(height: 10),
                            Text(
                              t('Formula parameter', '公式性別參數'),
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(fontWeight: FontWeight.w600),
                            ),
                            const SizedBox(height: 8),
                            choices('sex', {
                              'm': t('Male', '男性'),
                              'f': t('Female', '女性'),
                            }),
                            const SizedBox(height: 14),
                            Text(
                              t('Activity level', '活動量'),
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(fontWeight: FontWeight.w600),
                            ),
                            const SizedBox(height: 8),
                            choices('activity', {
                              '1.2': t('Sedentary', '久坐'),
                              '1.375': t('Light', '輕度'),
                              '1.55': t('Moderate', '中度'),
                              '1.725': t('Active', '高度'),
                              '1.9': t('Athlete', '運動員'),
                              // 舊計畫存的自訂係數保留可選，不被迫改值。
                              if (fields['activity'] != null &&
                                  fields['activity']!.isNotEmpty &&
                                  ![
                                    '1.2',
                                    '1.375',
                                    '1.55',
                                    '1.725',
                                    '1.9',
                                  ].contains(fields['activity']))
                                fields['activity']!: fields['activity']!,
                            }),
                            field(
                              'delta',
                              t(
                                'Daily change (−500 to +500 kcal)',
                                '每日調整量 (−500 到 +500 kcal)',
                              ),
                            ),
                          ],
                        ],
                        if (step == 3 && p != null) ...[
                          if (original != null) ...[
                            Wrap(
                              spacing: 8,
                              children: [
                                for (final s in saved)
                                  ChoiceChip(
                                    materialTapTargetSize:
                                        MaterialTapTargetSize.padded,
                                    labelPadding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 4,
                                    ),
                                    label: Text(dayKey(s.phase.start)),
                                    selected: s.phase.start == p.phase.start,
                                    onSelected: (_) =>
                                        setState(() => review(s)),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            OutlinedButton(
                              style: OutlinedButton.styleFrom(
                                minimumSize: const Size.fromHeight(48),
                              ),
                              onPressed: fresh,
                              child: Text(
                                t('New phase / resume draft', '新增階段／繼續草稿'),
                              ),
                            ),
                          ],
                          const SizedBox(height: 14),
                          Text(
                            '${goalTitle(context, p.phase.goal)} · ${dayKey(p.phase.start)} – ${dayKey(p.end)}',
                            style: Theme.of(context).textTheme.titleMedium
                                ?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                          ),
                          if (p.contains(today))
                            Padding(
                              padding: const EdgeInsets.only(top: 4, bottom: 8),
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.today_outlined,
                                    size: 16,
                                    color: Theme.of(context)
                                        .colorScheme
                                        .primary,
                                  ),
                                  const SizedBox(width: 6),
                                  Flexible(
                                    child: Text(
                                      t(
                                        'The highlighted week is this week.',
                                        '標示的週次就是本週。',
                                      ),
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          for (final (i, row) in p.targets.indexed)
                            if (!p.phase.start
                                .add(Duration(days: i * 7))
                                .isAfter(p.end))
                              Padding(
                                padding: const EdgeInsets.only(bottom: 2),
                                child: ListTile(
                                  contentPadding: EdgeInsets.zero,
                                  minTileHeight: 60,
                                  title: Text(
                                    '${i + 1} · ${dayKey(p.phase.start.add(Duration(days: 7 * i)))} – ${dayKey(p.phase.start.add(Duration(days: 7 * i + 6)).isAfter(p.end) ? p.end : p.phase.start.add(Duration(days: 7 * i + 6)))}',
                                    style:
                                        !today.isBefore(
                                              p.phase.start.add(
                                                Duration(days: i * 7),
                                              ),
                                            ) &&
                                            today.isBefore(
                                              p.phase.start.add(
                                                Duration(days: i * 7 + 7),
                                              ),
                                            )
                                        ? TextStyle(
                                            fontWeight: FontWeight.w700,
                                            color: Theme.of(context)
                                                .colorScheme
                                                .primary,
                                          )
                                        : null,
                                  ),
                                  subtitle: Text(
                                    '${_n(p.phase.targetAt(i + 1))} kg · ${t("Maintenance", "維持熱量")} ${p.maintenance.length > i ? _n(p.maintenance[i]) : "—"} kcal\n${macroText(context, row)}',
                                    style: const TextStyle(
                                      fontFeatures: [
                                        FontFeature.tabularFigures(),
                                      ],
                                      height: 1.45,
                                    ),
                                  ),
                                  trailing:
                                      original != null &&
                                          p.phase.start
                                              .add(Duration(days: i * 7))
                                              .isBefore(today)
                                      ? null
                                      : IconButton(
                                          tooltip: t('Edit week', '編輯本週'),
                                          icon: const Icon(Icons.edit_outlined),
                                          onPressed: () => change(i),
                                        ),
                                ),
                              ),
                          if (original != null &&
                              p.contains(today) &&
                              p.end.isAfter(today))
                            TextButton(
                              onPressed: () => setState(
                                () =>
                                    preview = p.revise(p.targets, until: today),
                              ),
                              child: Text(
                                t('Preview ending today', '預覽今天結束計畫'),
                              ),
                            ),
                        ],
                      ],
                    ),
                  ),
                  if (error != null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(18, 8, 18, 0),
                      child: Semantics(
                        liveRegion: true,
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              Icons.error_outline,
                              size: 18,
                              color: Theme.of(context).colorScheme.error,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                error!,
                                style: TextStyle(
                                  color: Theme.of(context).colorScheme.error,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  Padding(
                    // Scaffold already shrinks the body above the keyboard
                    // (resizeToAvoidBottomInset), so no viewInsets here or
                    // the CTA floats a keyboard-height over the form.
                    padding: const EdgeInsets.fromLTRB(18, 12, 18, 16),
                    child: LayoutBuilder(
                      builder: (context, b) {
                        final skip = TextButton(
                          style: TextButton.styleFrom(
                            minimumSize: const Size(0, 52),
                          ),
                          onPressed: () {
                            if (original == null) saveDraft();
                            Navigator.pop(context);
                          },
                          child: Text(
                            original == null
                                ? t('Skip & save draft', '略過並存草稿')
                                : t('Continue unchanged', '維持原計畫'),
                          ),
                        );
                        final primary = FilledButton(
                          style: FilledButton.styleFrom(
                            minimumSize: const Size(0, 52),
                          ),
                          onPressed: next,
                          child: Text(
                            step == 3
                                ? t('Apply plan', '套用計畫')
                                : t('Next', '下一步'),
                          ),
                        );
                        // Side by side normally; stack at 320px / large
                        // text so neither label is squeezed.
                        return b.maxWidth < 340 ||
                                MediaQuery.textScalerOf(context).scale(14) > 20
                            ? Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  primary,
                                  const SizedBox(height: 6),
                                  skip,
                                ],
                              )
                            : Row(
                                children: [
                                  Expanded(child: skip),
                                  const SizedBox(width: 12),
                                  Expanded(child: primary),
                                ],
                              );
                      },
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
