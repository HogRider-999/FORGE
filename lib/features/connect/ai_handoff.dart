import 'dart:convert';

import 'package:uuid/uuid.dart';

import '../../infrastructure/forge_database.dart';
import '../wellness/application/phase_plan.dart';
import '../wellness/data/weekly_plan.dart';

/// Clipboard handoff to an external AI (ChatGPT, Miku, …). FORGE stores no
/// API key and sends nothing itself: the user copies a prompt out, pastes
/// the reply back, reviews a preview, and only then confirms the write.
/// Applying never deletes existing data; a new program is added alongside
/// the old ones and nutrition targets change only when shown in preview.
enum AiTemplate { mealPlan, program, pr }

enum AiPreviewKind { mealPlan, program, prGoals }

class AiParseException implements Exception {
  const AiParseException(this.en, this.zh);
  final String en, zh;
  String message({required bool zh}) => zh ? this.zh : en;
  @override
  String toString() => en;
}

class PrRecord {
  const PrRecord({
    required this.exerciseId,
    required this.name,
    required this.loadKg,
    required this.reps,
    required this.e1rm,
    required this.day,
  });
  final String exerciseId, name, day;
  final double loadKg, e1rm;
  final int reps;
}

class AiMealFood {
  const AiMealFood(this.name, this.kcal, this.protein, this.carbs, this.fat);
  final String name;
  final double kcal, protein, carbs, fat;
}

class AiMealDay {
  const AiMealDay({
    required this.weekday,
    required this.date,
    required this.meals,
  });
  final int weekday;

  /// Next date (yyyy-mm-dd, today or later) with this weekday.
  final String date;

  /// Canonical meal key → foods.
  final Map<String, List<AiMealFood>> meals;

  int get foodCount => meals.values.fold(0, (s, f) => s + f.length);
  double get kcal =>
      meals.values.expand((f) => f).fold(0, (s, f) => s + f.kcal);
}

class AiProgramExercise {
  const AiProgramExercise({
    required this.label,
    required this.sets,
    this.exerciseId,
    this.resolvedName,
    this.repsMin,
    this.repsMax,
  });

  /// What the AI wrote (name or id).
  final String label;
  final String? exerciseId;
  final String? resolvedName;
  final int sets;
  final int? repsMin, repsMax;
  bool get resolved => exerciseId != null;
}

class AiProgramDay {
  const AiProgramDay({
    required this.weekday,
    required this.name,
    required this.exercises,
  });
  final int weekday;
  final String name;
  final List<AiProgramExercise> exercises;
}

class AiPrGoal {
  const AiPrGoal({
    required this.label,
    required this.targetKg,
    this.exerciseId,
    this.resolvedName,
    this.targetReps,
    this.note,
    this.current,
  });
  final String label;
  final String? exerciseId;
  final String? resolvedName;
  final double targetKg;
  final int? targetReps;
  final String? note;
  final PrRecord? current;
  bool get resolved => exerciseId != null;
}

class AiPreview {
  const AiPreview({
    required this.kind,
    this.name,
    this.summary,
    this.mealDays = const [],
    this.programDays = const [],
    this.prGoals = const [],
    this.targets,
    this.warningsEn = const [],
    this.warningsZh = const [],
  });
  final AiPreviewKind kind;
  final String? name;
  final String? summary;
  final List<AiMealDay> mealDays;
  final List<AiProgramDay> programDays;
  final List<AiPrGoal> prGoals;
  final NutritionTargets? targets;
  final List<String> warningsEn, warningsZh;

  int get mealFoodCount => mealDays.fold(0, (s, d) => s + d.foodCount);
  int get resolvedExercises =>
      programDays.expand((d) => d.exercises).where((e) => e.resolved).length;
  int get resolvedGoals => prGoals.where((g) => g.resolved).length;
  int get skippedExercises =>
      programDays.expand((d) => d.exercises).where((e) => !e.resolved).length;
  int get skippedGoals => prGoals.where((g) => !g.resolved).length;
}

/// A forge.ai.v1 reply spotted on the clipboard. [preview] is set when it
/// parses cleanly; otherwise [error] says what to fix. Detection alone
/// never writes anything — the user still taps through preview + confirm.
class AiClipboardHit {
  const AiClipboardHit(this.text, {this.preview, this.error});
  final String text;
  final AiPreview? preview;
  final AiParseException? error;
  AiPreviewKind? get kind => preview?.kind;
  bool get ready => preview != null;
}

class AiApplyResult {
  const AiApplyResult({
    this.foodsAdded = 0,
    this.programCreated = false,
    this.goalsSaved = 0,
    this.targetsUpdated = false,
  });
  final int foodsAdded;
  final bool programCreated;
  final int goalsSaved;
  final bool targetsUpdated;
}

class AiHandoff {
  const AiHandoff(this.database);
  final ForgeDatabase database;
  static const schema = 'forge.ai.v1';
  static const _prGoalsKey = 'pr_goals_v1';
  static const maxPasteBytes = 256 * 1024;

  /// One-line request the user can send back to the AI when a reply will
  /// not import. Copyable from the error box so fixing takes one paste.
  static String fixRequest({required bool zh}) => zh
      ? '請只回覆一個 forge.ai.v1 JSON，不要加任何說明文字，我要整段複製匯入。'
      : 'Please reply with only one forge.ai.v1 JSON object and no other '
            'text — I need to copy the whole reply to import it.';

  static final _schemaMark = RegExp(r'"schema"\s*:\s*"forge\.ai\.v1"');

  /// True for FORGE's own copied prompt. The prompt embeds a valid example
  /// reply, so without this the clipboard check would "find" the prompt
  /// the user just copied and offer to import the example.
  static bool isOwnPrompt(String text) =>
      (text.contains('你是我的健身教練') ||
          text.contains('You are my fitness coach')) &&
      (text.contains('只回覆一個 JSON') ||
          text.contains('Reply with ONLY one JSON'));

  /// Spots a forge.ai.v1 reply in clipboard [text]; null for anything else
  /// (plain text, the copied prompt, empty). A reply that carries the
  /// schema but does not parse still returns a hit carrying the error, so
  /// the UI can offer the fix instead of staying silent.
  AiClipboardHit? detectClipboard(String? text, {DateTime? now}) {
    if (text == null || text.trim().isEmpty) return null;
    if (!_schemaMark.hasMatch(text) || isOwnPrompt(text)) return null;
    try {
      return AiClipboardHit(text, preview: parse(text, now: now));
    } on AiParseException catch (e) {
      return AiClipboardHit(text, error: e);
    } catch (_) {
      return AiClipboardHit(
        text,
        error: const AiParseException(
          'That reply could not be read. Ask the AI to reply with JSON only, then copy the whole reply again.',
          '無法讀取這份回覆，請 AI 只回覆 JSON，再整段複製一次。',
        ),
      );
    }
  }

  // ---------------------------------------------------------------- summary

  /// Best completed non-warmup set per exercise (by estimated 1RM), newest
  /// sessions first, capped so a long history stays cheap.
  List<PrRecord> prs({int limit = 12}) {
    final workouts = WorkoutRepository(database);
    final best = <String, PrRecord>{};
    for (final session in workouts.history().take(300)) {
      for (final exercise in workouts.exercises(session.id)) {
        for (final set in workouts.sets(exercise.id)) {
          if (!set.completed ||
              set.type == TrainingSetType.warmup ||
              set.loadKg == null ||
              set.loadKg! <= 0 ||
              set.repetitions == null ||
              set.repetitions! <= 0) {
            continue;
          }
          final e1rm = set.loadKg! * (1 + set.repetitions! / 30);
          final prior = best[exercise.exerciseId];
          if (prior == null || e1rm > prior.e1rm) {
            best[exercise.exerciseId] = PrRecord(
              exerciseId: exercise.exerciseId,
              name: exercise.name,
              loadKg: set.loadKg!,
              reps: set.repetitions!,
              e1rm: e1rm,
              day: WellnessRepository.dateKey(session.startedAt.toLocal()),
            );
          }
        }
      }
    }
    final sorted = best.values.toList()
      ..sort((a, b) => b.e1rm.compareTo(a.e1rm));
    return sorted.take(limit).toList();
  }

  /// Plain-text data summary. Anything not recorded is omitted, never
  /// invented.
  String summary({DateTime? now, bool zh = true}) {
    final today = now ?? DateTime.now();
    final wellness = WellnessRepository(database);
    final lines = <String>[];
    String t(String en, String zhText) => zh ? zhText : en;

    final plan = wellness.planForDay(today);
    final targets = wellness.targetsForDay(today);
    if (plan != null) {
      final goal = switch (plan.phase.goal) {
        PhaseGoal.bulk => t('bulk', '增肌'),
        PhaseGoal.cut => t('cut', '減脂'),
        PhaseGoal.maintain => t('maintain', '維持'),
      };
      final week = plan.index(today) + 1;
      lines.add(
        t(
          'Phase: $goal, week $week/${plan.phase.weeks}, '
              '${plan.phase.initialKg}→${plan.phase.finalKg} kg',
          '階段：$goal，第 $week/${plan.phase.weeks} 週，'
              '${plan.phase.initialKg}→${plan.phase.finalKg} kg',
        ),
      );
    }
    if (targets != null) {
      lines.add(
        t(
          'Daily targets: ${targets.kcal.round()} kcal, '
              'protein ${targets.protein.round()} g, '
              'carbs ${targets.carbs.round()} g, fat ${targets.fat.round()} g',
          '每日目標：${targets.kcal.round()} kcal，'
              '蛋白質 ${targets.protein.round()} g，'
              '碳水 ${targets.carbs.round()} g，脂肪 ${targets.fat.round()} g',
        ),
      );
    }
    final weights = wellness.history(limit: 30);
    for (final row in weights) {
      final kg = row['weight'];
      if (kg is num && kg > 0) {
        lines.add(
          t(
            'Latest weight: $kg kg (${row['day']})',
            '最近體重：$kg kg（${row['day']}）',
          ),
        );
        break;
      }
    }

    // Nutrition: average of the logged days in the last 7 days.
    var loggedDays = 0;
    var kcal = 0.0, protein = 0.0;
    for (var i = 0; i < 7; i++) {
      final day = DateTime(today.year, today.month, today.day - i);
      final totals = wellness.totals(WellnessRepository.dateKey(day));
      if (totals.kcal > 0) {
        loggedDays++;
        kcal += totals.kcal;
        protein += totals.protein;
      }
    }
    if (loggedDays > 0) {
      lines.add(
        t(
          'Last 7 days: $loggedDays logged, avg ${(kcal / loggedDays).round()} kcal / '
              '${(protein / loggedDays).round()} g protein per logged day',
          '近 7 天：記錄 $loggedDays 天，平均 ${(kcal / loggedDays).round()} kcal / '
              '蛋白質 ${(protein / loggedDays).round()} g（以有記錄日計）',
        ),
      );
    }
    final frequent = wellness.frequentFoods();
    if (frequent.isNotEmpty) {
      lines.add(
        t(
          'Frequent foods: ${frequent.map((f) => f.name).join(', ')}',
          '常吃食物：${frequent.map((f) => f.name).join('、')}',
        ),
      );
    }

    final programs = ProgramRepository(database).programs();
    if (programs.isNotEmpty) {
      final selectedId = database.preference('selected_training_program');
      final current =
          programs.where((p) => p.id == selectedId).firstOrNull ??
          programs.first;
      final repo = ProgramRepository(database);
      final days = [
        for (final template in repo.templates(current.id))
          if (!template.archived) template.name,
      ];
      lines.add(
        t(
          'Current program: ${current.name}'
              '${days.isEmpty ? '' : ' (${days.join(' / ')})'}',
          '目前課表：${current.name}${days.isEmpty ? '' : '（${days.join(' / ')}）'}',
        ),
      );
    }

    final workouts = WorkoutRepository(database);
    final recent = workouts.history().take(5).toList();
    if (recent.isNotEmpty) {
      lines.add(t('Recent workouts:', '近期訓練：'));
      for (final session in recent) {
        final day = WellnessRepository.dateKey(session.startedAt.toLocal());
        final label = session.templateName ?? session.programName ?? '';
        final tops = <String>[];
        for (final exercise in workouts.exercises(session.id)) {
          WorkoutSet? top;
          for (final set in workouts.sets(exercise.id)) {
            if (set.completed &&
                set.type != TrainingSetType.warmup &&
                set.loadKg != null &&
                set.repetitions != null &&
                (top == null || set.loadKg! > top.loadKg!)) {
              top = set;
            }
          }
          if (top != null) {
            tops.add('${exercise.name} ${top.loadKg}kg×${top.repetitions}');
          }
        }
        lines.add(
          '- $day${label.isEmpty ? '' : ' $label'}'
          '${tops.isEmpty ? '' : ': ${tops.take(6).join(', ')}'}',
        );
      }
    }

    final records = prs();
    if (records.isNotEmpty) {
      lines.add(t('PRs (best set, est. 1RM):', 'PR（最佳組，估算 1RM）：'));
      for (final r in records) {
        lines.add(
          '- ${r.name}: ${r.loadKg} kg × ${r.reps} '
          '(≈${r.e1rm.toStringAsFixed(1)} kg, ${r.day})',
        );
      }
    }
    return lines.join('\n');
  }

  // ----------------------------------------------------------------- prompt

  String prompt(AiTemplate template, {DateTime? now, bool zh = true}) {
    final data = summary(now: now, zh: zh);
    final body = zh ? _promptZh(template) : _promptEn(template);
    final header = zh
        ? '你是我的健身教練。以下是我的 FORGE 資料摘要（沒有的項目代表我還沒記錄，不要自己編）：'
        : 'You are my fitness coach. Here is my FORGE data summary '
              '(anything missing means I have not logged it — do not invent it):';
    return [header, if (data.isNotEmpty) data, '', body].join('\n');
  }

  String _promptZh(AiTemplate template) => switch (template) {
    AiTemplate.mealPlan =>
      '''
請依每日目標幫我排一週 meal plan，優先用台灣常見食物與我常吃的食物，營養素為每份估算值。
只回覆一個 JSON，不要加任何說明文字，格式如下：
{"schema":"forge.ai.v1","type":"meal_plan","name":"一週菜單","days":[{"weekday":1,"meals":[{"meal":"Breakfast","foods":[{"name":"雞蛋 2 顆","kcal":143,"protein":13,"carbs":1,"fat":10}]}]}]}
weekday 1=週一…7=週日；meal 只能用 Breakfast/Lunch/Dinner/Snack/Pre-workout/Post-workout；每天總熱量盡量接近目標。''',
    AiTemplate.program =>
      '''
請依我的近期訓練與 PR 幫我排一週健身課表（新課表，不會取代舊的）。
只回覆一個 JSON，不要加任何說明文字，格式如下：
{"schema":"forge.ai.v1","type":"program","name":"Upper/Lower","days":[{"weekday":1,"name":"Upper A","exercises":[{"name":"Bench press","sets":4,"reps_min":6,"reps_max":10}]}]}
weekday 1=週一…7=週日；name 用常見動作英文或中文名；reps_min/reps_max 可省略。''',
    AiTemplate.pr =>
      '''
請分析我的 PR 與近期訓練，給每個主要動作一個下一個合理目標（不要太激進）。
只回覆一個 JSON，不要加任何說明文字，格式如下：
{"schema":"forge.ai.v1","type":"pr_goals","summary":"一句話分析","goals":[{"name":"Bench press","target_kg":100,"target_reps":5,"note":"理由"}]}
name 用常見動作英文或中文名；target_reps 與 note 可省略。''',
  };

  String _promptEn(AiTemplate template) => switch (template) {
    AiTemplate.mealPlan =>
      '''
Build me a one-week meal plan against my daily targets, preferring Taiwan foods and my frequent foods. Macros are per portion, estimates are fine.
Reply with ONLY one JSON object, no other text:
{"schema":"forge.ai.v1","type":"meal_plan","name":"Week menu","days":[{"weekday":1,"meals":[{"meal":"Breakfast","foods":[{"name":"2 eggs","kcal":143,"protein":13,"carbs":1,"fat":10}]}]}]}
weekday 1=Mon…7=Sun; meal must be Breakfast/Lunch/Dinner/Snack/Pre-workout/Post-workout; keep each day near the kcal target.''',
    AiTemplate.program =>
      '''
Build me a one-week training program from my recent workouts and PRs (it is added as a new program, nothing is replaced).
Reply with ONLY one JSON object, no other text:
{"schema":"forge.ai.v1","type":"program","name":"Upper/Lower","days":[{"weekday":1,"name":"Upper A","exercises":[{"name":"Bench press","sets":4,"reps_min":6,"reps_max":10}]}]}
weekday 1=Mon…7=Sun; use common exercise names (English or Chinese); reps_min/reps_max are optional.''',
    AiTemplate.pr =>
      '''
Analyze my PRs and recent training and set one sensible next target per main lift (not overly aggressive).
Reply with ONLY one JSON object, no other text:
{"schema":"forge.ai.v1","type":"pr_goals","summary":"one-line analysis","goals":[{"name":"Bench press","target_kg":100,"target_reps":5,"note":"why"}]}
Use common exercise names (English or Chinese); target_reps and note are optional.''',
  };

  // ------------------------------------------------------------------ parse

  /// Extracts the JSON object from a pasted reply, tolerating markdown code
  /// fences and surrounding prose.
  static String extractJson(String raw) {
    var text = raw.trim();
    final fence = RegExp(r'```(?:json)?\s*([\s\S]*?)```').firstMatch(text);
    if (fence != null) text = fence.group(1)!.trim();
    final start = text.indexOf('{');
    final end = text.lastIndexOf('}');
    if (start < 0 || end <= start) {
      throw const AiParseException(
        'No JSON found. Copy the AI\'s whole reply (the {...} block), or ask it: “Reply with JSON only.”',
        '找不到 JSON。請整段複製 AI 回覆（{...} 部分），或請 AI「只回覆 JSON」。',
      );
    }
    return text.substring(start, end + 1);
  }

  AiPreview parse(String raw, {DateTime? now}) {
    if (utf8.encode(raw).length > maxPasteBytes) {
      throw const AiParseException(
        'That reply is too long. Ask the AI for a shorter reply (one week max), JSON only.',
        '回覆太長，請 AI 給較短的回覆（最多一週）、只回覆 JSON。',
      );
    }
    final Object? decoded;
    try {
      decoded = jsonDecode(extractJson(raw));
    } on AiParseException {
      rethrow;
    } catch (_) {
      throw const AiParseException(
        'That JSON is broken (maybe cut off). Copy the whole reply again, or ask the AI: “Reply with JSON only.”',
        'JSON 格式有誤（可能被截斷）。請整段重新複製，或請 AI「只回覆 JSON」。',
      );
    }
    if (decoded is! Map<String, dynamic>) {
      throw const AiParseException(
        'Expected one JSON object {...}. Ask the AI to reply with JSON only.',
        '需要一個 JSON 物件 {...}，請 AI 只回覆 JSON。',
      );
    }
    final today = now ?? DateTime.now();
    // Legacy file format pasted as text.
    if (decoded['schema'] == ForgeConnectRepository.planSchema) {
      return _parseLegacyPlan(raw, decoded);
    }
    final type = decoded['type'] as String?;
    final kind = switch (type) {
      'meal_plan' => AiPreviewKind.mealPlan,
      'program' => AiPreviewKind.program,
      'pr_goals' => AiPreviewKind.prGoals,
      _ => null,
    };
    if (kind == null) {
      throw const AiParseException(
        'Unknown reply type. Re-copy the prompt from step 2 and send it again — the reply must be meal_plan, program or pr_goals.',
        '無法辨識回覆類型。請重新複製第 2 步的 prompt 再送一次，回覆需為 meal_plan、program 或 pr_goals。',
      );
    }
    final warningsEn = <String>[], warningsZh = <String>[];
    final targets = _targets(
      decoded['nutrition_targets'],
      warningsEn,
      warningsZh,
    );
    return switch (kind) {
      AiPreviewKind.mealPlan => AiPreview(
        kind: kind,
        name: _text(decoded['name'], 100),
        summary: _text(decoded['summary'], 500),
        mealDays: _mealDays(decoded['days'], today),
        targets: targets,
        warningsEn: warningsEn,
        warningsZh: warningsZh,
      ),
      AiPreviewKind.program => AiPreview(
        kind: kind,
        name:
            _text(decoded['name'], 100) ??
            _text((decoded['program'] as Map?)?['name'], 100),
        summary: _text(decoded['summary'], 500),
        programDays: _programDays(
          decoded['days'] ?? (decoded['program'] as Map?)?['days'],
          warningsEn,
          warningsZh,
        ),
        targets: targets,
        warningsEn: warningsEn,
        warningsZh: warningsZh,
      ),
      AiPreviewKind.prGoals => AiPreview(
        kind: kind,
        summary: _text(decoded['summary'], 500),
        prGoals: _prGoals(decoded['goals'], warningsEn, warningsZh),
        warningsEn: warningsEn,
        warningsZh: warningsZh,
      ),
    };
  }

  AiPreview _parseLegacyPlan(String raw, Map<String, dynamic> decoded) {
    final ForgePlan plan;
    try {
      plan = ForgeConnectRepository(database).validatePlan(extractJson(raw));
    } catch (_) {
      throw const AiParseException(
        'That forge.plan.v1 reply is invalid (unknown exercise or bad values).',
        '這份 forge.plan.v1 無效（動作不存在或數值有誤）。',
      );
    }
    final catalog = {
      for (final e in ExerciseRepository(database).list()) e.id: e.name,
    };
    return AiPreview(
      kind: AiPreviewKind.program,
      name: plan.name,
      programDays: [
        for (final day in plan.days)
          AiProgramDay(
            weekday: day.weekday,
            name: day.name,
            exercises: [
              for (final e in day.exercises)
                AiProgramExercise(
                  label: e.name,
                  exerciseId: e.id,
                  resolvedName: catalog[e.id] ?? e.name,
                  sets: e.sets,
                  repsMin: e.min,
                  repsMax: e.max,
                ),
            ],
          ),
      ],
      targets: plan.targets,
    );
  }

  String? _text(Object? value, int max) {
    if (value is! String) return null;
    final text = value.trim();
    if (text.isEmpty) return null;
    return text.length > max ? text.substring(0, max) : text;
  }

  double _number(Object? value, double lo, double hi, String field) {
    if (value is! num || !value.isFinite || value < lo || value > hi) {
      throw AiParseException(
        'Invalid "$field" value in the reply.',
        '回覆中的「$field」數值無效。',
      );
    }
    return value.toDouble();
  }

  NutritionTargets? _targets(
    Object? value,
    List<String> warningsEn,
    List<String> warningsZh,
  ) {
    if (value == null) return null;
    if (value is! Map<String, dynamic>) {
      throw const AiParseException(
        'Invalid nutrition_targets in the reply.',
        '回覆中的 nutrition_targets 無效。',
      );
    }
    final targets = NutritionTargets(
      _number(value['kcal'], 1200, 10000, 'kcal'),
      _number(value['protein'], 0, 1000, 'protein'),
      _number(value['carbs'], 0, 1500, 'carbs'),
      _number(value['fat'], 0, 1000, 'fat'),
    );
    final macroKcal = targets.protein * 4 + targets.carbs * 4 + targets.fat * 9;
    if ((macroKcal - targets.kcal).abs() > targets.kcal * 0.10) {
      warningsEn.add(
        'Macro calories differ from the kcal target by over 10% — check before applying.',
      );
      warningsZh.add('三大營養素換算熱量與目標差超過 10%，套用前請確認。');
    }
    return targets;
  }

  static const _mealAliases = {
    'breakfast': 'Breakfast',
    '早餐': 'Breakfast',
    'lunch': 'Lunch',
    '午餐': 'Lunch',
    'dinner': 'Dinner',
    '晚餐': 'Dinner',
    'snack': 'Snack',
    '點心': 'Snack',
    '下午茶': 'Snack',
    'pre-workout': 'Pre-workout',
    'preworkout': 'Pre-workout',
    '練前': 'Pre-workout',
    'post-workout': 'Post-workout',
    'postworkout': 'Post-workout',
    '練後': 'Post-workout',
  };

  int _weekday(Object? value, int fallback) {
    if (value == null) return fallback;
    if (value is int && value >= 1 && value <= 7) return value;
    if (value is num && value == value.round() && value >= 1 && value <= 7) {
      return value.toInt();
    }
    if (value is String) {
      final text = value.trim().toLowerCase();
      const names = {
        'mon': 1,
        'monday': 1,
        '週一': 1,
        '星期一': 1,
        'tue': 2,
        'tuesday': 2,
        '週二': 2,
        '星期二': 2,
        'wed': 3,
        'wednesday': 3,
        '週三': 3,
        '星期三': 3,
        'thu': 4,
        'thursday': 4,
        '週四': 4,
        '星期四': 4,
        'fri': 5,
        'friday': 5,
        '週五': 5,
        '星期五': 5,
        'sat': 6,
        'saturday': 6,
        '週六': 6,
        '星期六': 6,
        'sun': 7,
        'sunday': 7,
        '週日': 7,
        '星期日': 7,
        '週天': 7,
      };
      final found = names[text];
      if (found != null) return found;
    }
    throw const AiParseException(
      'Invalid weekday (use 1–7, Mon–Sun).',
      'weekday 無效（請用 1–7，週一至週日）。',
    );
  }

  List<AiMealDay> _mealDays(Object? value, DateTime today) {
    if (value is! List || value.isEmpty || value.length > 7) {
      throw const AiParseException(
        'Meal plan needs 1–7 days.',
        'Meal plan 需要 1–7 天。',
      );
    }
    final days = <AiMealDay>[];
    final seen = <int>{};
    for (var i = 0; i < value.length; i++) {
      final day = value[i];
      if (day is! Map<String, dynamic>) {
        throw const AiParseException(
          'Invalid day in meal plan.',
          'Meal plan 的天數格式無效。',
        );
      }
      final weekday = _weekday(
        day['weekday'],
        value.length == 1 ? today.weekday : i + 1,
      );
      if (!seen.add(weekday)) {
        throw const AiParseException(
          'Duplicate weekday in meal plan.',
          'Meal plan 有重複的 weekday。',
        );
      }
      final rawMeals = day['meals'];
      if (rawMeals is! List || rawMeals.isEmpty || rawMeals.length > 6) {
        throw const AiParseException(
          'Each day needs 1–6 meals.',
          '每天需要 1–6 餐。',
        );
      }
      final meals = <String, List<AiMealFood>>{};
      for (final rawMeal in rawMeals) {
        if (rawMeal is! Map<String, dynamic>) {
          throw const AiParseException('Invalid meal entry.', '餐點格式無效。');
        }
        final mealName = _text(rawMeal['meal'], 30);
        final meal = mealName == null
            ? null
            : _mealAliases[mealName.toLowerCase()] ??
                  (WellnessRepository.meals.contains(mealName)
                      ? mealName
                      : null);
        if (meal == null) {
          throw AiParseException(
            'Unknown meal "$mealName" (use Breakfast/Lunch/Dinner/Snack).',
            '無法辨識餐別「$mealName」（請用 Breakfast/Lunch/Dinner/Snack）。',
          );
        }
        final rawFoods = rawMeal['foods'];
        if (rawFoods is! List || rawFoods.isEmpty || rawFoods.length > 20) {
          throw const AiParseException(
            'Each meal needs 1–20 foods.',
            '每餐需要 1–20 項食物。',
          );
        }
        final foods = meals.putIfAbsent(meal, () => []);
        for (final rawFood in rawFoods) {
          if (rawFood is! Map<String, dynamic>) {
            throw const AiParseException('Invalid food entry.', '食物格式無效。');
          }
          final name = _text(rawFood['name'], 100);
          if (name == null) {
            throw const AiParseException(
              'A food is missing its name.',
              '有食物缺少名稱。',
            );
          }
          foods.add(
            AiMealFood(
              name,
              _number(rawFood['kcal'], 0, 10000, 'kcal'),
              _number(rawFood['protein'] ?? 0, 0, 1000, 'protein'),
              _number(rawFood['carbs'] ?? 0, 0, 1500, 'carbs'),
              _number(rawFood['fat'] ?? 0, 0, 1000, 'fat'),
            ),
          );
        }
      }
      final offset = (weekday - today.weekday + 7) % 7;
      final date = DateTime(today.year, today.month, today.day + offset);
      days.add(
        AiMealDay(
          weekday: weekday,
          date: WellnessRepository.dateKey(date),
          meals: meals,
        ),
      );
    }
    days.sort((a, b) => a.date.compareTo(b.date));
    return days;
  }

  /// Resolves an AI-written exercise reference by id, then by exact
  /// English/Chinese name. Returns null when nothing matches.
  Exercise? _resolveExercise(String label) {
    final catalog = ExerciseRepository(database).list();
    for (final e in catalog) {
      if (e.id == label) return e;
    }
    String norm(String s) =>
        s.toLowerCase().replaceAll(RegExp(r'[\s\-_()（）]'), '');
    final wanted = norm(label);
    for (final e in catalog) {
      final names = ExerciseRepository.namesFor(e.id);
      final candidates = [
        e.name,
        if (names != null) ...[names.$1, names.$2],
      ];
      if (candidates.any((n) => norm(n) == wanted)) return e;
    }
    return null;
  }

  List<AiProgramDay> _programDays(
    Object? value,
    List<String> warningsEn,
    List<String> warningsZh,
  ) {
    if (value is! List || value.isEmpty || value.length > 7) {
      throw const AiParseException(
        'Program needs 1–7 training days.',
        '課表需要 1–7 個訓練日。',
      );
    }
    final days = <AiProgramDay>[];
    final seen = <int>{};
    for (var i = 0; i < value.length; i++) {
      final day = value[i];
      if (day is! Map<String, dynamic>) {
        throw const AiParseException('Invalid day in program.', '課表的天數格式無效。');
      }
      final weekday = _weekday(day['weekday'], i + 1);
      if (!seen.add(weekday)) {
        throw const AiParseException(
          'Duplicate weekday in program.',
          '課表有重複的 weekday。',
        );
      }
      final rawExercises = day['exercises'];
      if (rawExercises is! List ||
          rawExercises.isEmpty ||
          rawExercises.length > 30) {
        throw const AiParseException(
          'Each day needs 1–30 exercises.',
          '每天需要 1–30 個動作。',
        );
      }
      final exercises = <AiProgramExercise>[];
      for (final raw in rawExercises) {
        if (raw is! Map<String, dynamic>) {
          throw const AiParseException('Invalid exercise entry.', '動作格式無效。');
        }
        final label = _text(raw['exercise_id'], 128) ?? _text(raw['name'], 100);
        if (label == null) {
          throw const AiParseException(
            'An exercise is missing its name.',
            '有動作缺少名稱。',
          );
        }
        final sets = _number(raw['sets'], 1, 20, 'sets').round();
        int? reps(String key) =>
            raw[key] == null ? null : _number(raw[key], 1, 999, key).round();
        var min = reps('reps_min'), max = reps('reps_max');
        if ((min == null) != (max == null)) {
          // One-sided range: mirror it instead of failing the whole reply.
          min ??= max;
          max ??= min;
        }
        if (min != null && max != null && max < min) {
          throw const AiParseException(
            'reps_max is smaller than reps_min.',
            'reps_max 小於 reps_min。',
          );
        }
        final resolved = _resolveExercise(label);
        if (resolved == null) {
          warningsEn.add('Unknown exercise "$label" will be skipped.');
          warningsZh.add('找不到動作「$label」，將略過。');
        } else if ((resolved.measurement == ExerciseMeasurement.time ||
                resolved.measurement == ExerciseMeasurement.distance) &&
            min != null) {
          min = null;
          max = null;
        }
        exercises.add(
          AiProgramExercise(
            label: label,
            exerciseId: resolved?.id,
            resolvedName: resolved?.name,
            sets: sets,
            repsMin: min,
            repsMax: max,
          ),
        );
      }
      days.add(
        AiProgramDay(
          weekday: weekday,
          name: _text(day['name'], 100) ?? 'Day ${i + 1}',
          exercises: exercises,
        ),
      );
    }
    days.sort((a, b) => a.weekday.compareTo(b.weekday));
    return days;
  }

  List<AiPrGoal> _prGoals(
    Object? value,
    List<String> warningsEn,
    List<String> warningsZh,
  ) {
    if (value is! List || value.isEmpty || value.length > 20) {
      throw const AiParseException(
        'PR reply needs 1–20 goals.',
        'PR 回覆需要 1–20 個目標。',
      );
    }
    final current = {for (final r in prs(limit: 100)) r.exerciseId: r};
    final goals = <AiPrGoal>[];
    for (final raw in value) {
      if (raw is! Map<String, dynamic>) {
        throw const AiParseException('Invalid goal entry.', '目標格式無效。');
      }
      final label = _text(raw['exercise_id'], 128) ?? _text(raw['name'], 100);
      if (label == null) {
        throw const AiParseException(
          'A goal is missing its exercise name.',
          '有目標缺少動作名稱。',
        );
      }
      final resolved = _resolveExercise(label);
      if (resolved == null) {
        warningsEn.add('Unknown exercise "$label" will be skipped.');
        warningsZh.add('找不到動作「$label」，將略過。');
      }
      goals.add(
        AiPrGoal(
          label: label,
          exerciseId: resolved?.id,
          resolvedName: resolved?.name,
          targetKg: _number(raw['target_kg'], 1, 1000, 'target_kg'),
          targetReps: raw['target_reps'] == null
              ? null
              : _number(raw['target_reps'], 1, 100, 'target_reps').round(),
          note: _text(raw['note'], 200),
          current: resolved == null ? null : current[resolved.id],
        ),
      );
    }
    return goals;
  }

  // ------------------------------------------------------------------ apply

  /// Writes a reviewed preview. Call only after the user confirms.
  AiApplyResult apply(AiPreview preview) {
    final wellness = WellnessRepository(database);
    switch (preview.kind) {
      case AiPreviewKind.mealPlan:
        var added = 0;
        for (final day in preview.mealDays) {
          for (final entry in day.meals.entries) {
            for (final food in entry.value) {
              wellness.saveFood(
                FoodEntry(
                  id: const Uuid().v4(),
                  day: day.date,
                  meal: entry.key,
                  name: food.name,
                  kcal: food.kcal,
                  protein: food.protein,
                  carbs: food.carbs,
                  fat: food.fat,
                ),
              );
              added++;
            }
          }
        }
        if (preview.targets != null) wellness.saveTargets(preview.targets!);
        return AiApplyResult(
          foodsAdded: added,
          targetsUpdated: preview.targets != null,
        );
      case AiPreviewKind.program:
        final days = [
          for (final day in preview.programDays)
            if (day.exercises.any((e) => e.resolved)) day,
        ];
        if (days.isEmpty) {
          throw const AiParseException(
            'No exercise in this reply matches your catalog, so nothing was applied.',
            '回覆中的動作都不在動作庫中，未套用任何變更。',
          );
        }
        // Reuse the file-import path: atomic, adds a new program, refuses
        // exact duplicates, never touches existing programs or history.
        // Targets only ride along when macro calories are consistent
        // (that path enforces it); otherwise they are dropped, not fudged.
        var targets = preview.targets;
        if (targets != null) {
          final macroKcal =
              targets.protein * 4 + targets.carbs * 4 + targets.fat * 9;
          if ((macroKcal - targets.kcal).abs() > targets.kcal * 0.10) {
            targets = null;
          }
        }
        final source = jsonEncode({
          'schema': ForgeConnectRepository.planSchema,
          'program': {
            'name': preview.name ?? 'AI program',
            'days': [
              for (final day in days)
                {
                  'weekday': day.weekday,
                  'name': day.name,
                  'exercises': [
                    for (final e in day.exercises.where((e) => e.resolved))
                      {
                        'exercise_id': e.exerciseId,
                        'sets': e.sets,
                        if (e.repsMin != null) 'reps_min': e.repsMin,
                        if (e.repsMax != null) 'reps_max': e.repsMax,
                      },
                  ],
                },
            ],
          },
          if (targets != null)
            'nutrition_targets': {
              'kcal': targets.kcal,
              'protein': targets.protein,
              'carbs': targets.carbs,
              'fat': targets.fat,
            },
        });
        ForgeConnectRepository(database).applyPlan(source);
        return AiApplyResult(
          programCreated: true,
          targetsUpdated: targets != null,
        );
      case AiPreviewKind.prGoals:
        final goals = preview.prGoals.where((g) => g.resolved).toList();
        if (goals.isEmpty) {
          throw const AiParseException(
            'No goal in this reply matches your catalog, so nothing was applied.',
            '回覆中的目標動作都不在動作庫中，未套用任何變更。',
          );
        }
        final stored = _storedPrGoals();
        for (final goal in goals) {
          stored[goal.exerciseId!] = {
            'name': goal.resolvedName,
            'target_kg': goal.targetKg,
            if (goal.targetReps != null) 'target_reps': goal.targetReps,
            if (goal.note != null) 'note': goal.note,
            'updated_at': DateTime.now().toUtc().toIso8601String(),
          };
        }
        database.setPreference(_prGoalsKey, jsonEncode(stored));
        return AiApplyResult(goalsSaved: goals.length);
    }
  }

  Map<String, Map<String, dynamic>> _storedPrGoals() {
    try {
      final raw = database.preference(_prGoalsKey);
      if (raw == null) return {};
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      return decoded.map(
        (k, v) => MapEntry(k, Map<String, dynamic>.from(v as Map)),
      );
    } catch (_) {
      return {};
    }
  }

  /// Saved PR goals for display: exercise name → target label data.
  List<({String name, double targetKg, int? targetReps})> savedPrGoals() {
    final goals = [
      for (final entry in _storedPrGoals().entries)
        (
          name: entry.value['name'] as String? ?? entry.key,
          targetKg: (entry.value['target_kg'] as num).toDouble(),
          targetReps: (entry.value['target_reps'] as num?)?.toInt(),
        ),
    ];
    goals.sort((a, b) => a.name.compareTo(b.name));
    return goals;
  }
}
