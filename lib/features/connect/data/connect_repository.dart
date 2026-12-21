part of '../../../infrastructure/forge_database.dart';

/// Portable, opt-in exchange. No network or direct AI access to the database.
class ForgeConnectRepository {
  const ForgeConnectRepository(this.database);
  final ForgeDatabase database;
  static const snapshotSchema = 'forge.snapshot.v1';
  static const planSchema = 'forge.plan.v1';
  static const maxPlanBytes = 256 * 1024;

  Map<String, Object?> snapshot({
    required DateTime now,
    int days = 28,
    bool training = true,
    bool nutrition = false,
    bool recovery = false,
  }) {
    if (days < 1 || days > 90) throw ArgumentError('Range must be 1–90 days');
    final local = now.toLocal();
    final first = DateTime(local.year, local.month, local.day - days + 1);
    final after = DateTime(local.year, local.month, local.day + 1);
    final fromDay = WellnessRepository.dateKey(first);
    final toDay = WellnessRepository.dateKey(local);
    final db = database._db;
    final wellness = WellnessRepository(database);
    // Migrate legacy dates before selecting daily recovery metrics.
    final sleep = recovery
        ? SleepLogRepository(database).read().sessions
        : <SleepSession>[];
    final result = <String, Object?>{
      'schema': snapshotSchema,
      'exported_at_utc': now.toUtc().toIso8601String(),
      'from_day': fromDay,
      'through_day': toDay,
      'sleep_date_policy': 'bedtime',
      'exercise_catalog': [
        for (final e in ExerciseRepository(database).list())
          {
            'id': e.id,
            'name': e.name,
            'measurement': e.measurement.name,
            'equipment': e.equipment,
            'muscle': e.muscle,
            'aliases': [
              if (ExerciseRepository.namesFor(e.id) != null) ...[
                ExerciseRepository.namesFor(e.id)!.$1,
                ExerciseRepository.namesFor(e.id)!.$2,
              ],
            ],
          },
      ],
    };
    if (training) {
      // Select dates using local-day UTC boundaries; avoid lexical ISO format ambiguity.
      final sessions = db.select(
        "SELECT id,started_at_utc,finished_at_utc,template_name_snapshot,program_name_snapshot FROM workout_sessions WHERE status='finished' AND julianday(started_at_utc)>=julianday(?) AND julianday(started_at_utc)<julianday(?) ORDER BY julianday(started_at_utc) DESC LIMIT 501",
        [first.toUtc().toIso8601String(), after.toUtc().toIso8601String()],
      );
      result['workouts_truncated'] = sessions.length > 500;
      result['workouts'] = [
        for (final r in sessions.take(500))
          {
            'started_at_utc': r['started_at_utc'],
            'finished_at_utc': r['finished_at_utc'],
            'template': r['template_name_snapshot'],
            'program': r['program_name_snapshot'],
            'exercises': [
              for (final e in db.select(
                'SELECT id,exercise_id,name_snapshot,measurement_snapshot FROM session_exercises WHERE session_id=? ORDER BY position',
                [r['id']],
              ))
                {
                  'exercise_id': e['exercise_id'],
                  'name': e['name_snapshot'],
                  'measurement': e['measurement_snapshot'],
                  'sets': [
                    for (final s in db.select(
                      'SELECT load_kg,repetitions,duration_seconds,distance_meters,set_type,rir,rpe,failure FROM training_sets WHERE session_exercise_id=? AND completed=1 ORDER BY position',
                      [e['id']],
                    ))
                      Map<String, Object?>.from(s),
                  ],
                },
            ],
          },
      ];
      final programs = ProgramRepository(database);
      result['programs'] = [
        for (final p in programs.programs())
          {
            'name': p.name,
            'schedule': p.schedule.name,
            'cycle_position': p.cyclePosition,
            'days': [
              for (final t in programs.templates(p.id))
                {
                  'id': t.id,
                  'name': t.name,
                  'exercises': [
                    for (final e in programs.templateExercises(t.id))
                      {
                        'exercise_id': e.exerciseId,
                        'name': e.name,
                        'sets': e.targetSets,
                        'reps_min': e.targetRepsMin,
                        'reps_max': e.targetRepsMax,
                      },
                  ],
                },
            ],
            'slots': [
              for (final s in programs.slots(p.id))
                {
                  'position': s.position,
                  'weekday': s.weekday,
                  'template_id': s.templateId,
                },
            ],
          },
      ];
    }
    if (nutrition) {
      final targets = wellness.targets;
      result['nutrition_targets'] = targets == null
          ? null
          : {
              'kcal': targets.kcal,
              'protein': targets.protein,
              'carbs': targets.carbs,
              'fat': targets.fat,
            };
      result['nutrition_days'] = [
        for (final r in db.select(
          'SELECT day,SUM(kcal) AS kcal,SUM(protein) AS protein,SUM(carbs) AS carbs,SUM(fat) AS fat FROM food_entries WHERE day BETWEEN ? AND ? GROUP BY day ORDER BY day',
          [fromDay, toDay],
        ))
          Map<String, Object?>.from(r),
      ];
    }
    if (recovery) {
      result['recovery_days'] = [
        for (final r in db.select(
          'SELECT day,weight,body_fat,waist,sleep,sleep_quality,energy,fatigue,stress,soreness,heart_rate,hrv,steps,water FROM daily_metrics WHERE day BETWEEN ? AND ? ORDER BY day',
          [fromDay, toDay],
        ))
          Map<String, Object?>.from(r),
      ];
      result['sleep_sessions'] = [
        for (final s in sleep)
          if (s.day.compareTo(fromDay) >= 0 && s.day.compareTo(toDay) <= 0)
            {'day': s.day, 'duration_hours': s.hours},
      ];
    }
    return result;
  }

  ForgePlan validatePlan(String source) {
    if (utf8.encode(source).length > maxPlanBytes) {
      throw const FormatException('Plan is too large');
    }
    final raw = jsonDecode(source);
    if (raw is! Map<String, dynamic> || raw['schema'] != planSchema) {
      throw const FormatException('Expected forge.plan.v1');
    }
    if (raw.keys.any(
      (k) => !['schema', 'program', 'nutrition_targets'].contains(k),
    )) {
      throw const FormatException('Unknown plan field');
    }
    final catalog = {
      for (final e in ExerciseRepository(database).list()) e.id: e,
    };
    String text(Object? v, int max) {
      if (v is! String || v.trim().isEmpty || v.length > max) {
        throw const FormatException('Invalid name');
      }
      return v.trim();
    }

    Map<String, dynamic> object(Object? v, Set<String> allowed) {
      if (v is! Map<String, dynamic> ||
          v.keys.any((k) => !allowed.contains(k))) {
        throw const FormatException('Invalid object or unknown field');
      }
      return v;
    }

    int integer(Object? v, int lo, int hi) {
      if (v is! int || v < lo || v > hi) {
        throw const FormatException('Invalid integer');
      }
      return v;
    }

    double number(Object? v, double lo, double hi) {
      if (v is! num || !v.isFinite || v < lo || v > hi) {
        throw const FormatException('Invalid number');
      }
      return v.toDouble();
    }

    String? name;
    final days = <ForgePlanDay>[];
    if (raw['program'] != null) {
      final program = object(raw['program'], {'name', 'days'});
      name = text(program['name'], 100);
      final rawDays = program['days'];
      if (rawDays is! List || rawDays.isEmpty || rawDays.length > 7) {
        throw const FormatException('Program must contain 1–7 training days');
      }
      final seen = <int>{};
      for (final value in rawDays) {
        final d = object(value, {'weekday', 'name', 'exercises'});
        final weekday = integer(d['weekday'], 1, 7);
        if (!seen.add(weekday)) {
          throw const FormatException('Duplicate weekday');
        }
        final rawExercises = d['exercises'];
        if (rawExercises is! List ||
            rawExercises.isEmpty ||
            rawExercises.length > 30) {
          throw const FormatException('Day requires 1–30 exercises');
        }
        final exercises = <ForgePlanExercise>[];
        for (final value in rawExercises) {
          final e = object(value, {
            'exercise_id',
            'sets',
            'reps_min',
            'reps_max',
          });
          final id = text(e['exercise_id'], 128);
          final existing = catalog[id];
          if (existing == null) {
            throw FormatException('Unknown or archived exercise: $id');
          }
          final sets = integer(e['sets'], 1, 20);
          final min = e['reps_min'] == null
              ? null
              : integer(e['reps_min'], 1, 999);
          final max = e['reps_max'] == null
              ? null
              : integer(e['reps_max'], 1, 999);
          if ((min == null) != (max == null) ||
              (min != null && max != null && max < min)) {
            throw const FormatException('Invalid repetition range');
          }
          if ((existing.measurement == ExerciseMeasurement.time ||
                  existing.measurement == ExerciseMeasurement.distance) &&
              min != null) {
            throw const FormatException(
              'Time/distance exercise cannot have rep targets',
            );
          }
          exercises.add(ForgePlanExercise(id, existing.name, sets, min, max));
        }
        days.add(
          ForgePlanDay(
            weekday,
            text(d['name'], 100),
            List.unmodifiable(exercises),
          ),
        );
      }
    }
    NutritionTargets? targets;
    if (raw['nutrition_targets'] != null) {
      final n = object(raw['nutrition_targets'], {
        'kcal',
        'protein',
        'carbs',
        'fat',
      });
      targets = NutritionTargets(
        number(n['kcal'], 1200, 10000),
        number(n['protein'], 0, 1000),
        number(n['carbs'], 0, 1500),
        number(n['fat'], 0, 1000),
      );
      final calculated =
          targets.protein * 4 + targets.carbs * 4 + targets.fat * 9;
      if ((calculated - targets.kcal).abs() > targets.kcal * 0.10) {
        throw const FormatException(
          'Macro calories differ from target by over 10%',
        );
      }
    }
    if (name == null && targets == null) {
      throw const FormatException('Plan contains no changes');
    }
    days.sort((a, b) => a.weekday.compareTo(b.weekday));
    return ForgePlan(
      name,
      List.unmodifiable(days),
      targets,
      sha256.convert(utf8.encode(jsonEncode(raw))).toString(),
    );
  }

  /// Called only after the user has reviewed a draft. A new weekly program is
  /// inserted atomically; it is never activated or used to overwrite history.
  void applyPlan(String source) {
    final plan = validatePlan(source);
    final db = database._db;
    final receipt = 'connect_import_${plan.digest}';
    const uuid = Uuid();
    db.execute('BEGIN IMMEDIATE');
    try {
      if (database.preference(receipt) != null) {
        throw StateError('This plan has already been applied');
      }
      if (plan.name != null) {
        final pid = uuid.v4();
        db.execute(
          "INSERT INTO programs(id,name,schedule_kind) VALUES(?,?,'weekly')",
          [pid, plan.name],
        );
        for (var i = 0; i < plan.days.length; i++) {
          final day = plan.days[i], tid = uuid.v4();
          db.execute(
            'INSERT INTO workout_templates(id,program_id,name,position) VALUES(?,?,?,?)',
            [tid, pid, day.name, i],
          );
          db.execute(
            'INSERT INTO schedule_slots(id,program_id,position,weekday,template_id) VALUES(?,?,?,?,?)',
            [uuid.v4(), pid, day.weekday - 1, day.weekday, tid],
          );
          for (var j = 0; j < day.exercises.length; j++) {
            final e = day.exercises[j];
            db.execute(
              'INSERT INTO template_exercises(id,template_id,exercise_id,position,target_sets,target_reps_min,target_reps_max) VALUES(?,?,?,?,?,?,?)',
              [uuid.v4(), tid, e.id, j, e.sets, e.min, e.max],
            );
          }
        }
      }
      if (plan.targets != null) {
        WellnessRepository(database).saveTargets(plan.targets!);
      }
      database.setPreference(receipt, DateTime.now().toUtc().toIso8601String());
      db.execute('COMMIT');
    } catch (_) {
      db.execute('ROLLBACK');
      rethrow;
    }
  }
}

class ForgePlan {
  const ForgePlan(this.name, this.days, this.targets, this.digest);
  final String? name;
  final List<ForgePlanDay> days;
  final NutritionTargets? targets;
  final String digest;
}

class ForgePlanDay {
  const ForgePlanDay(this.weekday, this.name, this.exercises);
  final int weekday;
  final String name;
  final List<ForgePlanExercise> exercises;
}

class ForgePlanExercise {
  const ForgePlanExercise(this.id, this.name, this.sets, this.min, this.max);
  final String id, name;
  final int sets;
  final int? min, max;
}
