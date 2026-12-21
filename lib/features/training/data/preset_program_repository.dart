part of '../../../infrastructure/forge_database.dart';

class PresetExerciseIssue {
  const PresetExerciseIssue({
    required this.exerciseId,
    required this.nameEn,
    required this.nameZhTw,
    required this.isArchived,
    required this.days,
  });

  final String exerciseId;
  final String nameEn;
  final String nameZhTw;
  final bool isArchived;
  final List<int> days;

  String localizedName(bool zh) => zh ? nameZhTw : nameEn;
}

class PresetExerciseUnavailableException implements Exception {
  const PresetExerciseUnavailableException(this.issues);
  final List<PresetExerciseIssue> issues;

  @override
  String toString() =>
      'PresetExerciseUnavailableException(${issues.map((i) => i.exerciseId).join(', ')})';
}

class PresetMaterializeResult {
  const PresetMaterializeResult({
    required this.programId,
    required this.programName,
    required this.templateCount,
    required this.exerciseCount,
    required this.restSlotCount,
  });

  final String programId;
  final String programName;
  final int templateCount;
  final int exerciseCount;
  final int restSlotCount;
}

class PresetTechnique {
  const PresetTechnique({
    required this.id,
    required this.label,
    required this.guidance,
    this.extraRestSeconds,
    this.loadReductionPct,
    this.additionalReps,
  });

  final String id;
  final String label;
  final String guidance;
  final List<int>? extraRestSeconds;
  final List<int>? loadReductionPct;
  final List<int>? additionalReps;

  String localizedLabel(bool zh) => switch (id) {
    'cluster' => zh ? '簇組訓練 (Cluster set)' : label,
    'drop_set' => zh ? '遞減組 (Drop set)' : label,
    'rest_pause' => zh ? '休息暫停組 (Rest-pause)' : label,
    _ => label,
  };
}

class PresetExercise {
  const PresetExercise({
    required this.exerciseId,
    required this.nameEn,
    required this.nameZhTw,
    required this.primaryMuscle,
    required this.equipment,
    required this.measurement,
    required this.sets,
    required this.repsMin,
    required this.repsMax,
    required this.rir,
    required this.restSeconds,
    this.optionalFinalSetTechnique,
    this.cue,
  });

  final String exerciseId;
  final String nameEn;
  final String nameZhTw;
  final String primaryMuscle;
  final String equipment;
  final String measurement;
  final int sets;
  final int repsMin;
  final int repsMax;
  final int rir;
  final int restSeconds;
  final String? optionalFinalSetTechnique;
  final String? cue;

  String get repsLabel => repsMin == repsMax ? '$repsMin' : '$repsMin–$repsMax';
  String localizedName(bool zh) => zh ? nameZhTw : nameEn;
}

class PresetVariant {
  const PresetVariant({
    required this.id,
    required this.label,
    required this.focusEn,
    required this.focusZhTw,
    required this.displayNameEn,
    required this.displayNameZhTw,
    required this.workingSets,
    required this.exercises,
  });

  final String id;
  final String label;
  final String focusEn;
  final String focusZhTw;
  final String displayNameEn;
  final String displayNameZhTw;
  final int workingSets;
  final List<PresetExercise> exercises;

  String localizedFocus(bool zh) => zh ? focusZhTw : focusEn;
  String localizedDisplayName(bool zh) => zh ? displayNameZhTw : displayNameEn;
}

class PresetDayGroup {
  const PresetDayGroup({
    required this.id,
    required this.nameEn,
    required this.nameZhTw,
    required this.variants,
  });

  final String id;
  final String nameEn;
  final String nameZhTw;
  final List<PresetVariant> variants;

  String localizedName(bool zh) => zh ? nameZhTw : nameEn;

  PresetVariant variantByLabel(String label) =>
      variants.firstWhere((v) => v.label == label);
}

class PresetProgramDay {
  const PresetProgramDay({
    required this.day,
    required this.kind,
    this.groupId,
    this.defaultVariant,
  });

  final int day;
  final String kind;
  final String? groupId;
  final String? defaultVariant;

  bool get isTraining => kind == 'training';
  bool get isRest => kind == 'rest';
}

class PresetProgram {
  const PresetProgram({
    required this.id,
    required this.nameEn,
    required this.nameZhTw,
    required this.level,
    required this.focusEn,
    required this.focusZhTw,
    required this.scheduleKind,
    required this.cycleDays,
    required this.days,
  });

  final String id;
  final String nameEn;
  final String nameZhTw;
  final String level;
  final String focusEn;
  final String focusZhTw;
  final String scheduleKind;
  final int cycleDays;
  final List<PresetProgramDay> days;

  String localizedName(bool zh) => zh ? nameZhTw : nameEn;
  String localizedFocus(bool zh) => zh ? focusZhTw : focusEn;
  int get trainingDaysCount => days.where((d) => d.isTraining).length;
}

class PresetCatalog {
  const PresetCatalog({
    required this.schema,
    required this.catalogVersion,
    required this.exerciseCatalogVersion,
    required this.networkRequired,
    required this.locales,
    required this.sourceNote,
    required this.counting,
    required this.rules,
    required this.techniques,
    required this.programs,
    required this.dayGroups,
  });

  static const expectedSchema = 'forge.preset_catalog.v1';
  static const assetPath = 'assets/presets/forge_preset_catalog.json';
  static const variantLabels = ['A', 'B', 'C'];

  final String schema;
  final int catalogVersion;
  final String exerciseCatalogVersion;
  final bool networkRequired;
  final List<String> locales;
  final String sourceNote;
  final String counting;
  final Map<String, String> rules;
  final Map<String, PresetTechnique> techniques;
  final List<PresetProgram> programs;
  final Map<String, PresetDayGroup> dayGroups;

  static int remapWeekday(int day, int startWeekday) {
    if (day < 1 || day > 7 || startWeekday < 1 || startWeekday > 7) {
      throw ArgumentError('Day and starting weekday must be 1..7');
    }
    return ((day - 1) + (startWeekday - 1)) % 7 + 1;
  }

  static String shiftedVariant(String defaultVariant, String targetLabel) {
    final baseIndex = variantLabels.indexOf(defaultVariant);
    final shift = variantLabels.indexOf(targetLabel);
    if (baseIndex < 0 || shift < 0) {
      throw ArgumentError('Invalid variant label');
    }
    return variantLabels[(baseIndex + shift) % 3];
  }

  static Map<int, String> defaultVariantsFor(PresetProgram program) => {
    for (final day in program.days)
      if (day.isTraining) day.day: day.defaultVariant!,
  };

  static Map<int, String> applyVariantAcrossPlan(
    PresetProgram program,
    String targetLabel,
  ) {
    if (!variantLabels.contains(targetLabel)) {
      throw ArgumentError('Invalid variant label: $targetLabel');
    }
    return {
      for (final day in program.days)
        if (day.isTraining)
          day.day: shiftedVariant(day.defaultVariant!, targetLabel),
    };
  }

  static PresetCatalog parse(String source) {
    final decoded = jsonDecode(source);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Preset catalog must be a JSON object');
    }
    String reqString(Map<String, dynamic> map, String key) {
      final value = map[key];
      if (value is! String || value.trim().isEmpty) {
        throw FormatException('Missing or invalid string: $key');
      }
      return value;
    }

    int reqInt(Map<String, dynamic> map, String key, {int? min, int? max}) {
      final value = map[key];
      if (value is! int ||
          (min != null && value < min) ||
          (max != null && value > max)) {
        throw FormatException('Invalid integer: $key');
      }
      return value;
    }

    List<int>? optIntList(Object? value) {
      if (value == null) return null;
      if (value is! List || value.any((e) => e is! int)) {
        throw const FormatException('Invalid integer list');
      }
      return List<int>.unmodifiable(value.cast<int>());
    }

    final schema = reqString(decoded, 'schema');
    if (schema != expectedSchema) {
      throw FormatException('Unsupported preset catalog schema: $schema');
    }
    final catalogVersion = reqInt(decoded, 'catalog_version', min: 1);
    final exerciseCatalogVersion = reqString(
      decoded,
      'exercise_catalog_version',
    );
    final networkRequired = decoded['network_required'];
    if (networkRequired != false) {
      throw const FormatException('Preset catalog must be offline');
    }
    final rawLocales = decoded['locale'];
    if (rawLocales is! List ||
        rawLocales.isEmpty ||
        rawLocales.any((e) => e is! String || e.trim().isEmpty)) {
      throw const FormatException('Invalid locale list');
    }
    final locales = List<String>.unmodifiable(rawLocales.cast<String>());
    final sourceNote = reqString(decoded, 'source_note');
    final counting = reqString(decoded, 'counting');

    final rawRules = decoded['rules'];
    if (rawRules is! Map<String, dynamic>) {
      throw const FormatException('Missing rules map');
    }
    final rules = <String, String>{};
    for (final entry in rawRules.entries) {
      if (entry.value is! String || (entry.value as String).trim().isEmpty) {
        throw FormatException('Invalid rule entry: ${entry.key}');
      }
      rules[entry.key] = entry.value as String;
    }

    final rawTechniques = decoded['techniques'];
    if (rawTechniques is! Map<String, dynamic> || rawTechniques.isEmpty) {
      throw const FormatException('Missing techniques map');
    }
    final techniques = <String, PresetTechnique>{};
    for (final entry in rawTechniques.entries) {
      final val = entry.value;
      if (val is! Map<String, dynamic>) {
        throw FormatException('Invalid technique: ${entry.key}');
      }
      techniques[entry.key] = PresetTechnique(
        id: entry.key,
        label: reqString(val, 'label'),
        guidance: reqString(val, 'guidance'),
        extraRestSeconds: optIntList(val['extra_rest_seconds']),
        loadReductionPct: optIntList(val['load_reduction_pct']),
        additionalReps: optIntList(val['additional_reps']),
      );
    }

    final rawGroups = decoded['day_groups'];
    if (rawGroups is! List || rawGroups.isEmpty) {
      throw const FormatException('Missing day_groups');
    }
    final dayGroups = <String, PresetDayGroup>{};
    for (final rawGroup in rawGroups) {
      if (rawGroup is! Map<String, dynamic>) {
        throw const FormatException('Invalid day_group entry');
      }
      final id = reqString(rawGroup, 'id');
      if (dayGroups.containsKey(id)) {
        throw FormatException('Duplicate day_group id: $id');
      }
      final rawVariants = rawGroup['variants'];
      if (rawVariants is! List || rawVariants.length != 3) {
        throw FormatException('Day group $id must have 3 variants');
      }
      final variants = <PresetVariant>[];
      for (var i = 0; i < rawVariants.length; i++) {
        final rawVariant = rawVariants[i];
        if (rawVariant is! Map<String, dynamic>) {
          throw FormatException('Invalid variant in $id');
        }
        final label = reqString(rawVariant, 'label');
        if (label != variantLabels[i]) {
          throw FormatException(
            'Variant label mismatch in $id: expected ${variantLabels[i]}, got $label',
          );
        }
        final displayNameEn = reqString(rawVariant, 'display_name_en');
        final displayNameZhTw = reqString(rawVariant, 'display_name_zh_tw');
        final focusEn = reqString(rawVariant, 'focus_en');
        final focusZhTw = reqString(rawVariant, 'focus_zh_tw');
        if (!displayNameEn.contains('Focus on')) {
          throw FormatException('Missing Focus on in $id.$label');
        }
        final workingSets = reqInt(rawVariant, 'working_sets', min: 1);
        final rawExercises = rawVariant['exercises'];
        if (rawExercises is! List || rawExercises.isEmpty) {
          throw FormatException('Variant $id.$label has no exercises');
        }
        final exercises = <PresetExercise>[];
        final seenIds = <String>{};
        var computedWorkingSets = 0;
        for (final rawEx in rawExercises) {
          if (rawEx is! Map<String, dynamic>) {
            throw FormatException('Invalid exercise in $id.$label');
          }
          final exerciseId = reqString(rawEx, 'exercise_id');
          if (!seenIds.add(exerciseId)) {
            throw FormatException(
              'Duplicate exercise $exerciseId in $id.$label',
            );
          }
          final measurement = reqString(rawEx, 'measurement');
          if (measurement == 'time' || measurement == 'distance') {
            throw FormatException(
              'Preset rep exercise cannot have measurement $measurement',
            );
          }
          final sets = reqInt(rawEx, 'sets', min: 1, max: 20);
          final repsMin = reqInt(rawEx, 'reps_min', min: 1, max: 999);
          final repsMax = reqInt(rawEx, 'reps_max', min: repsMin, max: 999);
          final rir = reqInt(rawEx, 'rir', min: 0, max: 4);
          final restSeconds = reqInt(rawEx, 'rest_seconds', min: 1);
          final technique = rawEx['optional_final_set_technique'];
          if (technique != null &&
              (technique is! String || !techniques.containsKey(technique))) {
            throw FormatException('Unknown technique $technique in $id.$label');
          }
          final cue = rawEx['cue'];
          if (cue != null && (cue is! String || cue.trim().isEmpty)) {
            throw FormatException('Invalid cue in $id.$label');
          }
          computedWorkingSets += sets;
          exercises.add(
            PresetExercise(
              exerciseId: exerciseId,
              nameEn: reqString(rawEx, 'name_en'),
              nameZhTw: reqString(rawEx, 'name_zh_tw'),
              primaryMuscle: reqString(rawEx, 'primary_muscle'),
              equipment: reqString(rawEx, 'equipment'),
              measurement: measurement,
              sets: sets,
              repsMin: repsMin,
              repsMax: repsMax,
              rir: rir,
              restSeconds: restSeconds,
              optionalFinalSetTechnique: technique as String?,
              cue: cue as String?,
            ),
          );
        }
        if (computedWorkingSets != workingSets) {
          throw FormatException(
            'Working sets mismatch in $id.$label: expected $workingSets, computed $computedWorkingSets',
          );
        }
        variants.add(
          PresetVariant(
            id: reqString(rawVariant, 'id'),
            label: label,
            focusEn: focusEn,
            focusZhTw: focusZhTw,
            displayNameEn: displayNameEn,
            displayNameZhTw: displayNameZhTw,
            workingSets: workingSets,
            exercises: List<PresetExercise>.unmodifiable(exercises),
          ),
        );
      }
      dayGroups[id] = PresetDayGroup(
        id: id,
        nameEn: reqString(rawGroup, 'name_en'),
        nameZhTw: reqString(rawGroup, 'name_zh_tw'),
        variants: List<PresetVariant>.unmodifiable(variants),
      );
    }

    final rawPrograms = decoded['programs'];
    if (rawPrograms is! List || rawPrograms.isEmpty) {
      throw const FormatException('Missing programs');
    }
    final programs = <PresetProgram>[];
    final seenProgramIds = <String>{};
    for (final rawProgram in rawPrograms) {
      if (rawProgram is! Map<String, dynamic>) {
        throw const FormatException('Invalid program entry');
      }
      final id = reqString(rawProgram, 'id');
      if (!seenProgramIds.add(id)) {
        throw FormatException('Duplicate program id: $id');
      }
      final scheduleKind = reqString(rawProgram, 'schedule_kind');
      if (scheduleKind != 'weekly') {
        throw FormatException('Unsupported schedule_kind: $scheduleKind');
      }
      final cycleDays = reqInt(rawProgram, 'cycle_days', min: 7, max: 7);
      final rawDays = rawProgram['days'];
      if (rawDays is! List || rawDays.length != 7) {
        throw FormatException('Program $id must have 7 days');
      }
      final days = <PresetProgramDay>[];
      var hasTraining = false;
      var hasRest = false;
      for (var i = 0; i < rawDays.length; i++) {
        final rawDay = rawDays[i];
        if (rawDay is! Map<String, dynamic>) {
          throw FormatException('Invalid day entry in $id');
        }
        final dayNumber = reqInt(rawDay, 'day', min: 1, max: 7);
        if (dayNumber != i + 1) {
          throw FormatException('Days in $id must be ordered 1..7');
        }
        final kind = reqString(rawDay, 'kind');
        if (kind == 'training') {
          hasTraining = true;
          final groupId = reqString(rawDay, 'group_id');
          if (!dayGroups.containsKey(groupId)) {
            throw FormatException('Unknown group_id $groupId in $id');
          }
          final defaultVariant = reqString(rawDay, 'default_variant');
          if (!variantLabels.contains(defaultVariant)) {
            throw FormatException(
              'Invalid default_variant $defaultVariant in $id',
            );
          }
          days.add(
            PresetProgramDay(
              day: dayNumber,
              kind: kind,
              groupId: groupId,
              defaultVariant: defaultVariant,
            ),
          );
        } else if (kind == 'rest') {
          hasRest = true;
          days.add(PresetProgramDay(day: dayNumber, kind: kind));
        } else {
          throw FormatException('Invalid day kind $kind in $id');
        }
      }
      if (!hasTraining || !hasRest) {
        throw FormatException(
          'Program $id must include both training and rest days',
        );
      }
      programs.add(
        PresetProgram(
          id: id,
          nameEn: reqString(rawProgram, 'name_en'),
          nameZhTw: reqString(rawProgram, 'name_zh_tw'),
          level: reqString(rawProgram, 'level'),
          focusEn: reqString(rawProgram, 'focus_en'),
          focusZhTw: reqString(rawProgram, 'focus_zh_tw'),
          scheduleKind: scheduleKind,
          cycleDays: cycleDays,
          days: List<PresetProgramDay>.unmodifiable(days),
        ),
      );
    }

    return PresetCatalog(
      schema: schema,
      catalogVersion: catalogVersion,
      exerciseCatalogVersion: exerciseCatalogVersion,
      networkRequired: false,
      locales: locales,
      sourceNote: sourceNote,
      counting: counting,
      rules: Map<String, String>.unmodifiable(rules),
      techniques: Map<String, PresetTechnique>.unmodifiable(techniques),
      programs: List<PresetProgram>.unmodifiable(programs),
      dayGroups: Map<String, PresetDayGroup>.unmodifiable(dayGroups),
    );
  }
}

class PresetProgramRepository {
  const PresetProgramRepository(this.database);
  final ForgeDatabase database;

  Map<String, Exercise> _loadExerciseMap() {
    final rows = ExerciseRepository(database).list(includeArchived: true);
    return {for (final e in rows) e.id: e};
  }

  String resolveExerciseName(
    PresetExercise exercise, {
    required bool traditionalChinese,
    Map<String, Exercise>? dbExercisesById,
    Map<String, String> substitutions = const {},
  }) {
    final targetId = substitutions[exercise.exerciseId] ?? exercise.exerciseId;
    final match = dbExercisesById?[targetId];
    if (match != null) return match.name;
    return exercise.localizedName(traditionalChinese);
  }

  List<PresetExerciseIssue> findUnavailableExercises(
    PresetCatalog catalog,
    PresetProgram program,
    Map<int, String> selectedVariants, {
    Map<String, String> substitutions = const {},
  }) {
    final dbMap = _loadExerciseMap();
    final issuesByOriginalId =
        <String, ({PresetExercise ex, bool archived, List<int> days})>{};
    for (final day in program.days) {
      if (!day.isTraining) continue;
      final group = catalog.dayGroups[day.groupId]!;
      final label = selectedVariants[day.day] ?? day.defaultVariant!;
      final variant = group.variantByLabel(label);
      for (final ex in variant.exercises) {
        final resolvedId = substitutions[ex.exerciseId] ?? ex.exerciseId;
        final existing = dbMap[resolvedId];
        final validMeasurement =
            existing != null &&
            existing.measurement != ExerciseMeasurement.time &&
            existing.measurement != ExerciseMeasurement.distance;
        if (existing == null || existing.archived || !validMeasurement) {
          final current = issuesByOriginalId[ex.exerciseId];
          if (current == null) {
            issuesByOriginalId[ex.exerciseId] = (
              ex: ex,
              archived: existing?.archived ?? false,
              days: [day.day],
            );
          } else if (!current.days.contains(day.day)) {
            current.days.add(day.day);
          }
        }
      }
    }
    return [
      for (final entry in issuesByOriginalId.entries)
        PresetExerciseIssue(
          exerciseId: entry.key,
          nameEn: entry.value.ex.nameEn,
          nameZhTw: entry.value.ex.nameZhTw,
          isArchived: entry.value.archived,
          days: List<int>.unmodifiable(entry.value.days),
        ),
    ];
  }

  String formatTemplateNote(
    PresetCatalog catalog,
    PresetDayGroup group,
    PresetVariant variant, {
    required bool traditionalChinese,
    Map<String, Exercise> dbExercisesById = const {},
    Map<String, String> substitutions = const {},
  }) {
    final lines = <String>[
      'Focus on ${variant.localizedFocus(traditionalChinese)}',
    ];
    for (final ex in variant.exercises) {
      final name = resolveExerciseName(
        ex,
        traditionalChinese: traditionalChinese,
        dbExercisesById: dbExercisesById,
        substitutions: substitutions,
      );
      final parts = <String>[
        '${ex.sets}×${ex.repsLabel}',
        'RIR ${ex.rir}',
        traditionalChinese
            ? '休息 ${ex.restSeconds}s'
            : 'Rest ${ex.restSeconds}s',
      ];
      if (ex.optionalFinalSetTechnique != null) {
        final tech = catalog.techniques[ex.optionalFinalSetTechnique]!;
        final techLabel = tech.localizedLabel(traditionalChinese);
        parts.add(
          traditionalChinese
              ? '選用末組技巧（預設關閉）：$techLabel'
              : 'Optional final set (off by default): $techLabel',
        );
      }
      if (ex.cue != null) {
        parts.add(ex.cue!);
      }
      lines.add('• $name: ${parts.join(' · ')}');
    }
    lines.add(
      traditionalChinese ? '以上組數皆為正式組（不含熱身組）；選用強度技巧預設關閉。' : 'All sets are working sets (warm-ups excluded); optional techniques off by default.',
    );
    return lines.join('\n');
  }

  /// Validates selections and inserts one new weekly program atomically.
  /// Never modifies existing programs, workouts, active sessions, or preferences.
  PresetMaterializeResult materializeProgram({
    required PresetCatalog catalog,
    required PresetProgram program,
    required Map<int, String> selectedVariants,
    int startWeekday = 1,
    String? customName,
    bool traditionalChinese = false,
    Map<String, String> substitutions = const {},
    String? programId,
  }) {
    if (startWeekday < 1 || startWeekday > 7) {
      throw ArgumentError('Starting weekday must be 1..7');
    }
    final resolvedName =
        (customName ?? program.localizedName(traditionalChinese)).trim();
    if (resolvedName.isEmpty) {
      throw ArgumentError('Program name required');
    }

    // Validate all training days and selected variants before reading DB or opening a transaction.
    final resolvedDays =
        <
          ({
            PresetProgramDay day,
            int weekday,
            PresetDayGroup? group,
            PresetVariant? variant,
          })
        >[];
    for (final day in program.days) {
      final weekday = PresetCatalog.remapWeekday(day.day, startWeekday);
      if (day.isRest) {
        resolvedDays.add((
          day: day,
          weekday: weekday,
          group: null,
          variant: null,
        ));
        continue;
      }
      final group = catalog.dayGroups[day.groupId];
      final label = selectedVariants[day.day] ?? day.defaultVariant;
      if (group == null ||
          label == null ||
          !PresetCatalog.variantLabels.contains(label)) {
        throw ArgumentError('Invalid variant selection for day ${day.day}');
      }
      final variant = group.variantByLabel(label);
      if (variant.exercises.isEmpty) {
        throw ArgumentError('Variant ${variant.id} has no exercises');
      }
      for (final ex in variant.exercises) {
        if (ex.sets < 1 ||
            ex.sets > 20 ||
            ex.repsMin < 1 ||
            ex.repsMax < ex.repsMin ||
            ex.repsMax > 999) {
          throw ArgumentError(
            'Invalid prescription range for ${ex.exerciseId}',
          );
        }
      }
      resolvedDays.add((
        day: day,
        weekday: weekday,
        group: group,
        variant: variant,
      ));
    }

    final dbMap = _loadExerciseMap();
    final issues = findUnavailableExercises(
      catalog,
      program,
      selectedVariants,
      substitutions: substitutions,
    );
    if (issues.isNotEmpty) {
      throw PresetExerciseUnavailableException(issues);
    }

    final db = database._db;
    const uuid = Uuid();
    final pid = (programId != null && programId.trim().isNotEmpty)
        ? programId.trim()
        : uuid.v4();
    var templateCount = 0;
    var exerciseCount = 0;
    var restSlotCount = 0;

    db.execute('BEGIN IMMEDIATE');
    try {
      db.execute(
        "INSERT INTO programs(id,name,schedule_kind) VALUES(?,?,'weekly')",
        [pid, resolvedName],
      );
      for (final entry in resolvedDays) {
        if (entry.day.isRest) {
          db.execute(
            'INSERT INTO schedule_slots(id,program_id,position,weekday,template_id) VALUES(?,?,?,?,NULL)',
            [uuid.v4(), pid, entry.weekday - 1, entry.weekday],
          );
          restSlotCount++;
        } else {
          final group = entry.group!;
          final variant = entry.variant!;
          final tid = uuid.v4();
          final templateName =
              '${group.localizedName(traditionalChinese)} ${variant.label}';
          final note = formatTemplateNote(
            catalog,
            group,
            variant,
            traditionalChinese: traditionalChinese,
            dbExercisesById: dbMap,
            substitutions: substitutions,
          );
          db.execute(
            'INSERT INTO workout_templates(id,program_id,name,position,note) VALUES(?,?,?,?,?)',
            [tid, pid, templateName, templateCount, note],
          );
          templateCount++;
          db.execute(
            'INSERT INTO schedule_slots(id,program_id,position,weekday,template_id) VALUES(?,?,?,?,?)',
            [uuid.v4(), pid, entry.weekday - 1, entry.weekday, tid],
          );
          for (var i = 0; i < variant.exercises.length; i++) {
            final ex = variant.exercises[i];
            final targetExerciseId =
                substitutions[ex.exerciseId] ?? ex.exerciseId;
            db.execute(
              'INSERT INTO template_exercises(id,template_id,exercise_id,position,target_sets,target_reps_min,target_reps_max) VALUES(?,?,?,?,?,?,?)',
              [
                uuid.v4(),
                tid,
                targetExerciseId,
                i,
                ex.sets,
                ex.repsMin,
                ex.repsMax,
              ],
            );
            exerciseCount++;
          }
        }
      }
      db.execute('COMMIT');
      return PresetMaterializeResult(
        programId: pid,
        programName: resolvedName,
        templateCount: templateCount,
        exerciseCount: exerciseCount,
        restSlotCount: restSlotCount,
      );
    } catch (_) {
      db.execute('ROLLBACK');
      rethrow;
    }
  }
}
