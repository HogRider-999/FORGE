part of '../../../infrastructure/forge_database.dart';

class FoodEntry {
  const FoodEntry({
    required this.id,
    required this.day,
    required this.meal,
    required this.name,
    required this.kcal,
    required this.protein,
    required this.carbs,
    required this.fat,
  });
  final String id, day, meal, name;
  final double kcal, protein, carbs, fat;
}

class MealTemplate {
  const MealTemplate({
    required this.id,
    required this.name,
    required this.foods,
  });
  final String id;
  final String name;
  final List<FoodEntry> foods;
}

class NutritionTargets {
  const NutritionTargets(this.kcal, this.protein, this.carbs, this.fat);
  final double kcal, protein, carbs, fat;

  static NutritionTargets estimate({
    required double kg,
    required double cm,
    required int age,
    required bool male,
    required double activity,
    required double adjustment,
  }) {
    if (!kg.isFinite ||
        !cm.isFinite ||
        !activity.isFinite ||
        !adjustment.isFinite ||
        kg < 25 ||
        kg > 350 ||
        cm < 100 ||
        cm > 250 ||
        age < 18 ||
        age > 100 ||
        activity < 1.2 ||
        activity > 1.9 ||
        adjustment.abs() > 500) {
      throw ArgumentError('Invalid adult TDEE inputs');
    }
    final bmr = 10 * kg + 6.25 * cm - 5 * age + (male ? 5 : -161);
    final kcal = (bmr * activity + adjustment).roundToDouble();
    final protein = (kg * 1.6).roundToDouble();
    final fat = (kcal * 0.25 / 9).roundToDouble();
    final carbs = ((kcal - protein * 4 - fat * 9) / 4).roundToDouble();
    if (kcal < 1200 || carbs < 0) {
      throw ArgumentError('Estimate is unsuitable; set a manual target');
    }
    return NutritionTargets(kcal, protein, carbs, fat);
  }
}

class WellnessRepository {
  const WellnessRepository(this.database);
  final ForgeDatabase database;
  static const meals = [
    'Breakfast',
    'Lunch',
    'Dinner',
    'Snack',
    'Pre-workout',
    'Post-workout',
  ];
  static String dateKey(DateTime day) =>
      '${day.year.toString().padLeft(4, '0')}-${day.month.toString().padLeft(2, '0')}-${day.day.toString().padLeft(2, '0')}';
  static bool validDay(String day) {
    final value = DateTime.tryParse(day);
    return value != null && dateKey(value) == day;
  }

  static const _mealTemplatesKey = 'meal_templates_v1';

  List<MealTemplate> get mealTemplates {
    final raw = database.preference(_mealTemplatesKey);
    if (raw == null) return [];
    final decoded = jsonDecode(raw);
    if (decoded is! List) throw const FormatException('Invalid meal templates');
    return decoded
        .map((item) {
          final map = item as Map<String, dynamic>;
          final foods = (map['foods'] as List)
              .map((value) {
                final f = value as Map<String, dynamic>;
                return FoodEntry(
                  id: f['id'] as String,
                  day: f['day'] as String,
                  meal: f['meal'] as String,
                  name: f['name'] as String,
                  kcal: (f['kcal'] as num).toDouble(),
                  protein: (f['protein'] as num).toDouble(),
                  carbs: (f['carbs'] as num).toDouble(),
                  fat: (f['fat'] as num).toDouble(),
                );
              })
              .toList(growable: false);
          return MealTemplate(
            id: map['id'] as String,
            name: map['name'] as String,
            foods: foods,
          );
        })
        .toList(growable: false);
  }

  void validateTemplate(MealTemplate template) {
    if (template.id.trim().isEmpty ||
        template.name.trim().isEmpty ||
        template.foods.isEmpty) {
      throw ArgumentError('Template requires an id, name and foods');
    }
    for (final f in template.foods) {
      if (!validDay(f.day) ||
          !meals.contains(f.meal) ||
          f.name.trim().isEmpty ||
          [
            f.kcal,
            f.protein,
            f.carbs,
            f.fat,
          ].any((v) => !v.isFinite || v < 0) ||
          f.kcal > 100000 ||
          [f.protein, f.carbs, f.fat].any((v) => v > 10000)) {
        throw ArgumentError('Invalid template food');
      }
    }
  }

  void saveMealTemplate(MealTemplate template) {
    validateTemplate(template);
    final next = [...mealTemplates.where((t) => t.id != template.id), template];
    database.setPreference(
      _mealTemplatesKey,
      jsonEncode([
        for (final t in next)
          {
            'id': t.id,
            'name': t.name.trim(),
            'foods': [
              for (final f in t.foods)
                {
                  'id': f.id,
                  'day': f.day,
                  'meal': f.meal,
                  'name': f.name,
                  'kcal': f.kcal,
                  'protein': f.protein,
                  'carbs': f.carbs,
                  'fat': f.fat,
                },
            ],
          },
      ]),
    );
  }

  void deleteMealTemplate(String id) {
    final next = mealTemplates.where((t) => t.id != id).toList();
    database.setPreference(
      _mealTemplatesKey,
      jsonEncode([
        for (final t in next)
          {
            'id': t.id,
            'name': t.name,
            'foods': [
              for (final f in t.foods)
                {
                  'id': f.id,
                  'day': f.day,
                  'meal': f.meal,
                  'name': f.name,
                  'kcal': f.kcal,
                  'protein': f.protein,
                  'carbs': f.carbs,
                  'fat': f.fat,
                },
            ],
          },
      ]),
    );
  }

  void applyMealTemplate(MealTemplate template, String day, String meal) {
    if (!validDay(day) || !meals.contains(meal)) {
      throw ArgumentError('Invalid destination');
    }
    database._db.execute('BEGIN IMMEDIATE');
    try {
      for (final f in template.foods) {
        saveFood(
          FoodEntry(
            id: const Uuid().v4(),
            day: day,
            meal: meal,
            name: f.name,
            kcal: f.kcal,
            protein: f.protein,
            carbs: f.carbs,
            fat: f.fat,
          ),
        );
      }
      database._db.execute('COMMIT');
    } catch (_) {
      database._db.execute('ROLLBACK');
      rethrow;
    }
  }

  List<FoodEntry> foods(String day) => database._db
      .select('SELECT * FROM food_entries WHERE day=? ORDER BY rowid', [day])
      .map(
        (r) => FoodEntry(
          id: r['id'] as String,
          day: r['day'] as String,
          meal: r['meal'] as String,
          name: r['name'] as String,
          kcal: (r['kcal'] as num).toDouble(),
          protein: (r['protein'] as num).toDouble(),
          carbs: (r['carbs'] as num).toDouble(),
          fat: (r['fat'] as num).toDouble(),
        ),
      )
      .toList();
  List<FoodEntry> recentFoods({int limit = 150}) {
    if (limit < 1 || limit > 500) throw ArgumentError('Invalid limit');
    final rows = database._db.select(
      '''SELECT f.* FROM food_entries f
      JOIN (SELECT MAX(rowid) AS newest FROM food_entries GROUP BY lower(trim(name)),kcal,protein,carbs,fat) distinct_food
      ON f.rowid=distinct_food.newest ORDER BY f.day DESC,f.rowid DESC LIMIT ?''',
      [limit],
    );
    return rows
        .map(
          (r) => FoodEntry(
            id: r['id'] as String,
            day: r['day'] as String,
            meal: r['meal'] as String,
            name: r['name'] as String,
            kcal: (r['kcal'] as num).toDouble(),
            protein: (r['protein'] as num).toDouble(),
            carbs: (r['carbs'] as num).toDouble(),
            fat: (r['fat'] as num).toDouble(),
          ),
        )
        .toList();
  }

  List<FoodEntry> frequentFoods() => database._db
      .select(
        """WITH counts AS (SELECT lower(trim(name)) AS label, MAX(rowid) AS latest, COUNT(*) AS uses,MAX(day) AS last_day FROM food_entries GROUP BY lower(trim(name)))
 SELECT f.* FROM counts c JOIN food_entries f ON f.rowid=c.latest
 ORDER BY c.uses/(1.0+abs(julianday('now')-julianday(c.last_day))/7.0) DESC,c.latest DESC LIMIT 8""",
      )
      .map(
        (r) => FoodEntry(
          id: r['id'] as String,
          day: r['day'] as String,
          meal: r['meal'] as String,
          name: r['name'] as String,
          kcal: (r['kcal'] as num).toDouble(),
          protein: (r['protein'] as num).toDouble(),
          carbs: (r['carbs'] as num).toDouble(),
          fat: (r['fat'] as num).toDouble(),
        ),
      )
      .toList();
  int copyDay(String from, String to, {String? meal}) {
    if (!validDay(from) ||
        !validDay(to) ||
        from == to ||
        (meal != null && !meals.contains(meal))) {
      throw ArgumentError('Invalid meal copy');
    }
    final entries = foods(from)
        .where((f) => meal == null || f.meal == meal)
        .toList();
    final db = database._db;
    db.execute('BEGIN IMMEDIATE');
    try {
      for (final f in entries) {
        saveFood(
          FoodEntry(
            id: const Uuid().v4(),
            day: to,
            meal: f.meal,
            name: f.name,
            kcal: f.kcal,
            protein: f.protein,
            carbs: f.carbs,
            fat: f.fat,
          ),
        );
      }
      db.execute('COMMIT');
      return entries.length;
    } catch (_) {
      db.execute('ROLLBACK');
      rethrow;
    }
  }

  List<(DateTime, double)> calorieHistory(String through, {int days = 30}) {
    if (!validDay(through) || days < 1 || days > 366) {
      throw ArgumentError('Invalid date range');
    }
    final end = DateTime.parse(through);
    final start = dateKey(DateTime(end.year, end.month, end.day - days + 1));
    return database._db
        .select(
          'SELECT day,SUM(kcal) AS total FROM food_entries WHERE day BETWEEN ? AND ? GROUP BY day ORDER BY day',
          [start, through],
        )
        .map(
          (r) => (
            DateTime.parse(r['day'] as String),
            (r['total'] as num).toDouble(),
          ),
        )
        .toList();
  }

  NutritionTargets totals(String day) {
    final r = database._db.select(
      'SELECT COALESCE(SUM(kcal),0) AS kcal, COALESCE(SUM(protein),0) AS protein, COALESCE(SUM(carbs),0) AS carbs, COALESCE(SUM(fat),0) AS fat FROM food_entries WHERE day=?',
      [day],
    ).single;
    return NutritionTargets(
      (r['kcal'] as num).toDouble(),
      (r['protein'] as num).toDouble(),
      (r['carbs'] as num).toDouble(),
      (r['fat'] as num).toDouble(),
    );
  }

  NutritionTargets? get targets {
    try {
      final value = jsonDecode(
        database.preference('nutrition_targets_v1') ?? 'null',
      );
      if (value is! List ||
          value.length != 4 ||
          value.any((v) => v is! num || !v.isFinite || v < 0)) {
        return null;
      }
      final t = NutritionTargets(
        (value[0] as num).toDouble(),
        (value[1] as num).toDouble(),
        (value[2] as num).toDouble(),
        (value[3] as num).toDouble(),
      );
      if (t.kcal <= 0 ||
          t.kcal > 20000 ||
          [t.protein, t.carbs, t.fat].any((v) => v > 2000)) {
        return null;
      }
      return t;
    } catch (_) {
      return null;
    }
  }

  void saveTargets(NutritionTargets t) {
    if ([t.kcal, t.protein, t.carbs, t.fat].any((v) => !v.isFinite || v < 0) ||
        t.kcal <= 0 ||
        t.kcal > 20000 ||
        [t.protein, t.carbs, t.fat].any((v) => v > 2000)) {
      throw ArgumentError('Invalid targets');
    }
    database.setPreference(
      'nutrition_targets_v1',
      jsonEncode([t.kcal, t.protein, t.carbs, t.fat]),
    );
  }

  void saveFood(FoodEntry food) {
    if (!validDay(food.day) ||
        !meals.contains(food.meal) ||
        food.name.trim().isEmpty ||
        food.id.trim().isEmpty ||
        [
          food.kcal,
          food.protein,
          food.carbs,
          food.fat,
        ].any((v) => !v.isFinite || v < 0) ||
        food.kcal > 100000 ||
        [food.protein, food.carbs, food.fat].any((v) => v > 10000)) {
      throw ArgumentError('Invalid food entry');
    }
    database._db.execute(
      '''INSERT INTO food_entries(id,day,meal,name,kcal,protein,carbs,fat) VALUES(?,?,?,?,?,?,?,?)
      ON CONFLICT(id) DO UPDATE SET day=excluded.day,meal=excluded.meal,name=excluded.name,kcal=excluded.kcal,
      protein=excluded.protein,carbs=excluded.carbs,fat=excluded.fat''',
      [
        food.id,
        food.day,
        food.meal,
        food.name.trim(),
        food.kcal,
        food.protein,
        food.carbs,
        food.fat,
      ],
    );
  }

  void deleteFood(String id) =>
      database._db.execute('DELETE FROM food_entries WHERE id=?', [id]);
  static const metricKeys = [
    'weight',
    'body_fat',
    'waist',
    'sleep',
    'sleep_quality',
    'energy',
    'fatigue',
    'stress',
    'soreness',
    'heart_rate',
    'hrv',
    'steps',
    'water',
    'note',
  ];
  Map<String, Object?> metrics(String day) {
    final rows = database._db.select(
      'SELECT * FROM daily_metrics WHERE day=?',
      [day],
    );
    return rows.isEmpty
        ? <String, Object?>{}
        : Map<String, Object?>.from(rows.single);
  }

  List<Map<String, Object?>> history({int limit = 90}) => database._db
      .select('SELECT * FROM daily_metrics ORDER BY day DESC LIMIT ?', [limit])
      .map((r) => Map<String, Object?>.from(r))
      .toList();
  void saveMetrics(String day, Map<String, Object?> updates) {
    if (!validDay(day) || updates.keys.any((k) => !metricKeys.contains(k))) {
      throw ArgumentError('Invalid metric');
    }
    if (updates.isEmpty) return;
    for (final e in updates.entries) {
      final v = e.value;
      if (e.key == 'note'
          ? v is! String
          : v != null && (v is! num || !v.isFinite)) {
        throw ArgumentError('Invalid metric value');
      }
    }
    final keys = updates.keys.toList();
    database._db.execute(
      'INSERT INTO daily_metrics(day,${keys.join(',')}) VALUES(${List.filled(keys.length + 1, '?').join(',')}) ON CONFLICT(day) DO UPDATE SET ${keys.map((k) => '$k=excluded.$k').join(',')}',
      [day, ...keys.map((k) => updates[k])],
    );
  }
}

/// User-triggered sleep interval, assigned to the local wake-up date.
class SleepSession {
  const SleepSession(this.startedAt, this.endedAt, this.day);
  final DateTime startedAt, endedAt;
  final String day;
  Duration get duration => endedAt.difference(startedAt);
  double get hours => duration.inMilliseconds / Duration.millisecondsPerHour;
  Map<String, Object> toJson() => {
    'start': startedAt.toUtc().toIso8601String(),
    'end': endedAt.toUtc().toIso8601String(),
    'day': day,
  };
  factory SleepSession.fromJson(Map<String, dynamic> row) {
    final start = DateTime.parse(row['start'] as String).toUtc();
    final end = DateTime.parse(row['end'] as String).toUtc();
    final day = row['day'] as String;
    if (!end.isAfter(start) || !WellnessRepository.validDay(day)) {
      throw const FormatException('Invalid sleep interval');
    }
    return SleepSession(start, end, day);
  }
}

class SleepLogState {
  const SleepLogState(this.startedAt, this.sessions, {this.activeDay});
  final DateTime? startedAt;
  final String? activeDay;
  final List<SleepSession> sessions;
}

/// UTC timestamps preserve duration. Completed intervals use the local wake date.
class SleepLogRepository {
  const SleepLogRepository(this.database);
  final ForgeDatabase database;
  static const _key = 'sleep_log_v1';

  SleepLogState read() {
    final raw = database.preference(_key);
    if (raw == null) return const SleepLogState(null, []);
    final data = jsonDecode(raw) as Map<String, dynamic>;
    final start = data['active'] as String?;
    final active = start == null ? null : DateTime.parse(start).toUtc();
    final activeDay =
        data['active_day'] as String? ??
        (active == null ? null : WellnessRepository.dateKey(active.toLocal()));
    if (activeDay != null && !WellnessRepository.validDay(activeDay)) {
      throw const FormatException('Invalid active sleep date');
    }
    final sessions = (data['sessions'] as List)
        .map((r) => SleepSession.fromJson(r as Map<String, dynamic>))
        .toList();
    final policy = data['date_policy'];
    if (policy != null && policy != 'bedtime_v2' && policy != 'wake_v3') {
      throw const FormatException('Unknown sleep date policy');
    }
    if (policy != 'wake_v3') {
      return _migrateWakeDates(active, activeDay, sessions);
    }
    return SleepLogState(
      active,
      List<SleepSession>.unmodifiable(sessions),
      activeDay: activeDay,
    );
  }

  void _save(DateTime? start, String? activeDay, List<SleepSession> sessions) {
    database.setPreference(
      _key,
      jsonEncode({
        'date_policy': 'wake_v3',
        'active': start?.toUtc().toIso8601String(),
        'active_day': activeDay,
        'sessions': sessions.map((s) => s.toJson()).toList(),
      }),
    );
  }

  /// Migrate only dates that match the local start date. Keep previously
  /// captured dates if their timezone cannot be reconstructed.
  /// Preserve conflicting manual daily values.
  SleepLogState _migrateWakeDates(
    DateTime? active,
    String? activeDay,
    List<SleepSession> old,
  ) {
    final migrated = <SleepSession>[
      for (final s in old)
        SleepSession(
          s.startedAt,
          s.endedAt,
          s.day == WellnessRepository.dateKey(s.startedAt.toLocal())
              ? WellnessRepository.dateKey(s.endedAt.toLocal())
              : s.day,
        ),
    ];
    final affected = <String>{};
    for (var i = 0; i < old.length; i++) {
      if (old[i].day != migrated[i].day) {
        affected.addAll([old[i].day, migrated[i].day]);
      }
    }
    double total(List<SleepSession> sessions, String day) => sessions
        .where((s) => s.day == day)
        .fold<double>(0, (sum, s) => sum + s.hours);
    final wellness = WellnessRepository(database);
    final db = database._db;
    db.execute('BEGIN IMMEDIATE');
    try {
      const backupKey = 'sleep_log_migration_backup_v3';
      if (database.preference(backupKey) == null) {
        final backup = jsonEncode({
          'previous_log': jsonDecode(database.preference(_key)!),
          'previous_daily_sleep': {
            for (final day in affected) day: wellness.metrics(day)['sleep'],
          },
        });
        database.setPreference(backupKey, backup);
        if (database.preference(backupKey) != backup) {
          throw StateError('Could not verify sleep migration backup');
        }
      }
      for (final day in affected) {
        final previous = total(old, day), next = total(migrated, day);
        final current = wellness.metrics(day)['sleep'];
        final auto =
            previous > 0 &&
            current is num &&
            (current - previous).abs() < 0.000001;
        if (next <= 24 && (current == null || auto)) {
          if (next > 0 || auto) {
            wellness.saveMetrics(day, {'sleep': next > 0 ? next : null});
          }
        }
      }
      _save(active, activeDay, migrated);
      db.execute('COMMIT');
    } catch (_) {
      db.execute('ROLLBACK');
      rethrow;
    }
    return SleepLogState(
      active,
      List<SleepSession>.unmodifiable(migrated),
      activeDay: activeDay,
    );
  }

  // Edit completed intervals without changing the active timer or unrelated metrics.
  SleepSession saveSession({
    SleepSession? original,
    required DateTime start,
    required DateTime end,
  }) {
    final state = read();
    final a = start.toUtc(), b = end.toUtc();
    if (!b.isAfter(a) ||
        b.difference(a) > const Duration(hours: 24) ||
        b.isAfter(DateTime.now().toUtc())) {
      throw ArgumentError('Invalid sleep interval');
    }
    final next = [...state.sessions];
    if (original != null) {
      final index = _sessionIndex(next, original);
      if (index < 0) throw StateError('Sleep session changed');
      next.removeAt(index);
    }
    if (next.any((s) => a.isBefore(s.endedAt) && b.isAfter(s.startedAt)) ||
        (state.startedAt != null && b.isAfter(state.startedAt!))) {
      throw StateError('Overlapping sleep intervals');
    }
    final day = original != null && original.endedAt == b
        ? original.day
        : WellnessRepository.dateKey(end.toLocal());
    final replacement = SleepSession(a, b, day);
    next.add(replacement);
    _replaceCompleted(state, next, {day, if (original != null) original.day});
    return replacement;
  }

  void deleteSession(SleepSession original) {
    final state = read();
    final next = [...state.sessions];
    final index = _sessionIndex(next, original);
    if (index < 0) throw StateError('Sleep session changed');
    next.removeAt(index);
    _replaceCompleted(state, next, {original.day});
  }

  int _sessionIndex(List<SleepSession> sessions, SleepSession original) =>
      sessions.indexWhere(
        (s) =>
            s.startedAt == original.startedAt &&
            s.endedAt == original.endedAt &&
            s.day == original.day,
      );

  void _replaceCompleted(
    SleepLogState state,
    List<SleepSession> next,
    Set<String> affected,
  ) {
    next.sort((a, b) => b.startedAt.compareTo(a.startedAt));
    double total(List<SleepSession> rows, String day) => rows
        .where((s) => s.day == day)
        .fold<double>(0, (sum, s) => sum + s.hours);
    final wellness = WellnessRepository(database), db = database._db;
    db.execute('BEGIN IMMEDIATE');
    try {
      for (final day in affected) {
        final before = total(state.sessions, day), after = total(next, day);
        if (after > 24) throw StateError('Daily total exceeds 24 hours');
        final existing = wellness.metrics(day)['sleep'];
        // Legacy daily values lack provenance; preserve any conflicting manual value.
        final auto =
            before > 0 &&
            existing is num &&
            (existing - before).abs() < 0.000001;
        if ((existing == null || auto) && (after > 0 || auto)) {
          wellness.saveMetrics(day, {'sleep': after > 0 ? after : null});
        }
      }
      _save(state.startedAt, state.activeDay, next);
      db.execute('COMMIT');
    } catch (_) {
      db.execute('ROLLBACK');
      rethrow;
    }
  }

  void start(DateTime now) {
    final state = read();
    if (state.startedAt != null) throw StateError('Sleep already active');
    if (state.sessions.isNotEmpty &&
        now.toUtc().isBefore(state.sessions.first.endedAt)) {
      throw StateError('System clock precedes previous sleep');
    }
    _save(
      now.toUtc(),
      WellnessRepository.dateKey(now.toLocal()),
      state.sessions,
    );
  }

  /// Returns whether the daily metric was updated. Manual values are preserved.
  bool stop(DateTime now) {
    final state = read();
    final start = state.startedAt;
    final end = now.toUtc();
    if (start == null || !end.isAfter(start)) {
      throw StateError('No positive sleep interval');
    }
    final day = WellnessRepository.dateKey(now.toLocal());
    final entry = SleepSession(start, end, day);
    final db = database._db;
    db.execute('BEGIN IMMEDIATE');
    try {
      final previousHours = state.sessions
          .where((s) => s.day == day)
          .fold<double>(0, (total, s) => total + s.hours);
      final hours = previousHours + entry.hours;
      final wellness = WellnessRepository(database);
      final existing = wellness.metrics(day)['sleep'];
      final sync =
          hours <= 24 &&
          (existing == null ||
              (existing is num && (existing - previousHours).abs() < 0.000001));
      if (sync) wellness.saveMetrics(day, {'sleep': hours});
      _save(null, null, [entry, ...state.sessions]);
      db.execute('COMMIT');
      return sync;
    } catch (_) {
      db.execute('ROLLBACK');
      rethrow;
    }
  }
}
