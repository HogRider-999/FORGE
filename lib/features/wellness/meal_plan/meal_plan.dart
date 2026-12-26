import 'dart:convert';

import 'package:uuid/uuid.dart';

import '../../../infrastructure/forge_database.dart';
import '../data/weekly_plan.dart';
import '../foods/food_search.dart';
import '../foods/library.dart';

/// Minimal local meal-plan frame: one week built from the user's frequent
/// foods, their saved food library (Taiwan FDA imports included) and a small
/// set of Taiwan staple foods. Every generated number is an estimate and is
/// labelled as such in the UI; nothing here talks to a network or an AI.
class MealPlanItem {
  const MealPlanItem({
    required this.meal,
    required this.name,
    required this.kcal,
    required this.protein,
    required this.carbs,
    required this.fat,
    this.grams,
    this.estimated = true,
  });

  /// Canonical meal key from [WellnessRepository.meals].
  final String meal;
  final String name;
  final double kcal, protein, carbs, fat;

  /// Portion size when the item came from a per-100g food; null for a whole
  /// logged portion reused as-is.
  final double? grams;

  /// True for staple/library estimates. A reused logged portion keeps the
  /// user's own numbers, so it is not flagged.
  final bool estimated;

  MealPlanItem scaled(double factor) => MealPlanItem(
    meal: meal,
    name: name,
    kcal: kcal * factor,
    protein: protein * factor,
    carbs: carbs * factor,
    fat: fat * factor,
    grams: grams == null ? null : grams! * factor,
    estimated: estimated,
  );

  Map<String, Object?> toJson() => {
    'meal': meal,
    'name': name,
    'kcal': kcal,
    'protein': protein,
    'carbs': carbs,
    'fat': fat,
    if (grams != null) 'grams': grams,
    'estimated': estimated,
  };

  factory MealPlanItem.fromJson(Map<String, dynamic> json) {
    final meal = json['meal'] as String;
    if (!WellnessRepository.meals.contains(meal)) {
      throw const FormatException('Unknown meal');
    }
    double value(String key) {
      final v = (json[key] as num).toDouble();
      if (!v.isFinite || v < 0) throw const FormatException('Bad value');
      return v;
    }

    final name = (json['name'] as String).trim();
    if (name.isEmpty) throw const FormatException('Empty name');
    return MealPlanItem(
      meal: meal,
      name: name,
      kcal: value('kcal'),
      protein: value('protein'),
      carbs: value('carbs'),
      fat: value('fat'),
      grams: json['grams'] == null ? null : value('grams'),
      estimated: json['estimated'] as bool? ?? true,
    );
  }
}

class MealPlanDay {
  const MealPlanDay({required this.weekday, required this.items});

  /// 1 = Monday … 7 = Sunday.
  final int weekday;
  final List<MealPlanItem> items;

  NutritionTargets get totals => NutritionTargets(
    items.fold(0, (s, i) => s + i.kcal),
    items.fold(0, (s, i) => s + i.protein),
    items.fold(0, (s, i) => s + i.carbs),
    items.fold(0, (s, i) => s + i.fat),
  );
}

class MealPlanWeek {
  const MealPlanWeek({
    required this.days,
    required this.targets,
    this.weekStart,
  });

  /// Monday of this plan week (yyyy-mm-dd). Null only for frames built
  /// in-memory before weekly storage existed.
  final String? weekStart;

  final List<MealPlanDay> days;

  /// Daily targets the frame was built against (phase-aware at generation).
  final NutritionTargets targets;

  MealPlanDay dayFor(int weekday) =>
      days.firstWhere((d) => d.weekday == weekday);

  MealPlanWeek replaceDay(MealPlanDay day) => MealPlanWeek(
    weekStart: weekStart,
    targets: targets,
    days: [for (final d in days) d.weekday == day.weekday ? day : d],
  );
}

/// A per-100g food the generator can portion.
class _Staple {
  const _Staple(
    this.zh,
    this.en,
    this.kcal,
    this.protein,
    this.carbs,
    this.fat,
  );
  final String zh, en;
  final double kcal, protein, carbs, fat;

  MealPlanItem portion(String meal, double grams, {required bool zhName}) {
    final f = grams / 100;
    return MealPlanItem(
      meal: meal,
      name: zhName ? zh : en,
      kcal: kcal * f,
      protein: protein * f,
      carbs: carbs * f,
      fat: fat * f,
      grams: grams,
    );
  }
}

// Rough per-100g values for common Taiwan foods. Estimates only; the UI
// says so and the user can adjust portions before applying.
const _proteins = [
  _Staple('雞胸肉', 'Chicken breast', 165, 31, 0, 3.6),
  _Staple('鮭魚', 'Salmon', 208, 20, 0, 13),
  _Staple('豬里肌', 'Pork loin', 143, 26, 0, 3.5),
  _Staple('水煮鮪魚', 'Tuna (in water)', 116, 26, 0, 1),
  _Staple('板豆腐', 'Firm tofu', 76, 8, 1.9, 4.8),
  _Staple('牛腱', 'Beef shank', 201, 28, 0, 9),
  _Staple('毛豆', 'Edamame', 121, 12, 9, 5),
];
const _carbs = [
  _Staple('白飯', 'Cooked rice', 130, 2.7, 28, 0.3),
  _Staple('地瓜', 'Sweet potato', 86, 1.6, 20, 0.1),
  _Staple('糙米飯', 'Brown rice', 112, 2.6, 23, 0.9),
  _Staple('燕麥', 'Oats', 389, 16.9, 66, 6.9),
  _Staple('全麥吐司', 'Whole-wheat toast', 247, 13, 41, 3.4),
];
const _veg = _Staple('燙青菜', 'Blanched greens', 25, 2, 4, 0.3);
const _egg = _Staple('雞蛋', 'Egg', 143, 13, 1.1, 9.5);
const _snacks = [
  _Staple('無糖豆漿', 'Unsweetened soy milk', 33, 3.3, 1.8, 1.6),
  _Staple('希臘優格', 'Greek yogurt', 97, 9, 3.6, 5),
  _Staple('香蕉', 'Banana', 89, 1.1, 23, 0.3),
  _Staple('牛奶', 'Milk', 42, 3.4, 5, 1),
];

double _clamp(double v, double lo, double hi) => v.clamp(lo, hi).toDouble();
double _round5(double v) => (v / 5).round() * 5.0;

class MealPlanGenerator {
  const MealPlanGenerator();

  /// Builds Mon–Sun against [targets]. [frequent] logged portions and
  /// [library] foods (ranked, core nutrients only) are rotated into the
  /// snack slot when available; main meals come from the staple rotation.
  MealPlanWeek generate({
    required NutritionTargets targets,
    List<FoodEntry> frequent = const [],
    List<ForgeFood> library = const [],
    bool zh = true,
    int weekSeed = 0,
  }) {
    if (targets.kcal < 800 || targets.kcal > 8000) {
      throw ArgumentError('Targets out of range for a meal frame');
    }
    final usableFrequent = [
      for (final f in frequent)
        if (f.kcal >= 40 && f.kcal <= targets.kcal * 0.45) f,
    ];
    final usableLibrary = [
      for (final f in library)
        if (f.hasCore && f.kcal100g! >= 20 && f.kcal100g! <= 600) f,
    ];
    return MealPlanWeek(
      targets: targets,
      days: [
        for (var weekday = 1; weekday <= 7; weekday++)
          _day(
            weekday + weekSeed,
            targets,
            usableFrequent,
            usableLibrary,
            zh: zh,
            weekday: weekday,
          ),
      ],
    );
  }

  MealPlanDay _day(
    int seedDay,
    NutritionTargets t,
    List<FoodEntry> frequent,
    List<ForgeFood> library, {
    required bool zh,
    required int weekday,
  }) {
    final i = seedDay - 1;
    // Kcal split: breakfast 25%, lunch 35%, dinner 30%, snack 10%.
    final items = <MealPlanItem>[
      ..._mainMeal(
        'Breakfast',
        t.kcal * 0.25,
        t.protein * 0.22,
        _proteins[(i + 3) % _proteins.length],
        _carbs[(i + 2) % _carbs.length],
        zh: zh,
        egg: true,
      ),
      ..._mainMeal(
        'Lunch',
        t.kcal * 0.35,
        t.protein * 0.36,
        _proteins[i % _proteins.length],
        _carbs[i % _carbs.length],
        zh: zh,
        veg: true,
      ),
      ..._mainMeal(
        'Dinner',
        t.kcal * 0.30,
        t.protein * 0.34,
        _proteins[(i + 2) % _proteins.length],
        _carbs[(i + 1) % _carbs.length],
        zh: zh,
        veg: true,
      ),
      _snack(i, t.kcal * 0.10, frequent, library, zh: zh),
    ];
    // Trim or top up the lunch carb portion so the day lands near target.
    final total = items.fold(0.0, (s, e) => s + e.kcal);
    final diff = t.kcal - total;
    if (diff.abs() > t.kcal * 0.04) {
      final idx = items.indexWhere(
        (e) => e.meal == 'Lunch' && e.grams != null && e.carbs > e.protein,
      );
      if (idx >= 0 && items[idx].kcal > 0) {
        final factor = _clamp(
          (items[idx].kcal + diff) / items[idx].kcal,
          0.4,
          2.2,
        );
        items[idx] = items[idx].scaled(factor);
      }
    }
    return MealPlanDay(weekday: weekday, items: items);
  }

  List<MealPlanItem> _mainMeal(
    String meal,
    double kcalBudget,
    double proteinBudget,
    _Staple protein,
    _Staple carb, {
    required bool zh,
    bool veg = false,
    bool egg = false,
  }) {
    final proteinGrams = _round5(
      _clamp(proteinBudget * 0.85 / protein.protein * 100, 60, 320),
    );
    final proteinItem = protein.portion(meal, proteinGrams, zhName: zh);
    final extras = <MealPlanItem>[
      if (egg) _egg.portion(meal, 100, zhName: zh),
      if (veg) _veg.portion(meal, 150, zhName: zh),
    ];
    final used = proteinItem.kcal + extras.fold(0.0, (s, e) => s + e.kcal);
    final carbGrams = _round5(
      _clamp((kcalBudget - used) / carb.kcal * 100, 40, 500),
    );
    return [proteinItem, carb.portion(meal, carbGrams, zhName: zh), ...extras];
  }

  MealPlanItem _snack(
    int i,
    double kcalBudget,
    List<FoodEntry> frequent,
    List<ForgeFood> library, {
    required bool zh,
  }) {
    // Prefer the user's own foods: frequent portions first, then library
    // (incl. Taiwan FDA) foods, then staples. Rotate by weekday.
    final sources = frequent.length + library.length;
    if (sources > 0) {
      final pick = i % sources;
      if (pick < frequent.length) {
        final f = frequent[pick];
        final factor = _clamp(kcalBudget / f.kcal, 0.5, 1.5);
        return MealPlanItem(
          meal: 'Snack',
          name: f.name,
          kcal: f.kcal * factor,
          protein: f.protein * factor,
          carbs: f.carbs * factor,
          fat: f.fat * factor,
          estimated: factor != 1,
        );
      }
      final f = library[pick - frequent.length];
      final grams = _round5(_clamp(kcalBudget / f.kcal100g! * 100, 30, 500));
      final factor = grams / 100;
      return MealPlanItem(
        meal: 'Snack',
        name: f.name,
        kcal: f.kcal100g! * factor,
        protein: f.protein100g! * factor,
        carbs: f.carbs100g! * factor,
        fat: f.fat100g! * factor,
        grams: grams,
      );
    }
    final staple = _snacks[i % _snacks.length];
    final grams = _round5(_clamp(kcalBudget / staple.kcal * 100, 50, 600));
    return staple.portion('Snack', grams, zhName: zh);
  }
}

/// Same-meal alternatives for swapping one item, portioned to roughly
/// the same kcal. Staples only — honest estimates, labelled in the UI.
List<MealPlanItem> mealSwapOptions(MealPlanItem item, {bool zh = true}) {
  final pool = [..._proteins, ..._carbs, ..._snacks, _egg, _veg];
  return [
    for (final staple in pool)
      if ((zh ? staple.zh : staple.en) != item.name)
        staple.portion(
          item.meal,
          _round5(_clamp(item.kcal / staple.kcal * 100, 20, 800)),
          zhName: zh,
        ),
  ]..sort(
    (a, b) => (a.kcal - item.kcal).abs().compareTo((b.kcal - item.kcal).abs()),
  );
}

/// Monday (local) of the week containing [day].
DateTime mealPlanMonday(DateTime day) {
  final d = DateTime(day.year, day.month, day.day);
  return d.subtract(Duration(days: d.weekday - 1));
}

/// Persistence + applying a frame day to the food log. Applying only ever
/// adds entries; existing log rows are never deleted or overwritten.
class MealPlanStore {
  const MealPlanStore(this.database);
  final ForgeDatabase database;

  /// v2: {weekStart(yyyy-mm-dd Monday): weekJson} — every week is saved
  /// independently, so this week, next week and any phase week can each
  /// have their own adjusted plan.
  static const _key = 'meal_plan_v2';
  static const _legacyKey = 'meal_plan_v1';

  Map<String, dynamic> _all() {
    try {
      final raw = database.preference(_key);
      if (raw != null) {
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic>) return decoded;
      }
    } catch (_) {}
    return {};
  }

  MealPlanWeek? _decode(String weekStart, Object? raw) {
    try {
      final json = raw as Map<String, dynamic>;
      final t = (json['targets'] as List).cast<num>();
      final days = [
        for (final d in json['days'] as List)
          MealPlanDay(
            weekday: (d as Map<String, dynamic>)['weekday'] as int,
            items: [
              for (final item in d['items'] as List)
                MealPlanItem.fromJson(item as Map<String, dynamic>),
            ],
          ),
      ];
      if (days.length != 7 || days.map((d) => d.weekday).toSet().length != 7) {
        return null;
      }
      days.sort((a, b) => a.weekday.compareTo(b.weekday));
      return MealPlanWeek(
        weekStart: weekStart,
        days: days,
        targets: NutritionTargets(
          t[0].toDouble(),
          t[1].toDouble(),
          t[2].toDouble(),
          t[3].toDouble(),
        ),
      );
    } catch (_) {
      return null;
    }
  }

  Map<String, Object?> _encode(MealPlanWeek week) => {
    'targets': [
      week.targets.kcal,
      week.targets.protein,
      week.targets.carbs,
      week.targets.fat,
    ],
    'days': [
      for (final d in week.days)
        {
          'weekday': d.weekday,
          'items': [for (final i in d.items) i.toJson()],
        },
    ],
  };

  /// Plan saved for the week starting [monday], if any. A legacy
  /// single-week plan (v1) counts as the current week's plan.
  MealPlanWeek? loadWeek(DateTime monday, {DateTime? now}) {
    final key = WellnessRepository.dateKey(mealPlanMonday(monday));
    final saved = _decode(key, _all()[key]);
    if (saved != null) return saved;
    final thisMonday = WellnessRepository.dateKey(
      mealPlanMonday(now ?? DateTime.now()),
    );
    if (key == thisMonday) {
      try {
        final raw = database.preference(_legacyKey);
        if (raw != null) return _decode(key, jsonDecode(raw));
      } catch (_) {}
    }
    return null;
  }

  /// Back-compat: the current week's plan.
  MealPlanWeek? load({DateTime? now}) =>
      loadWeek(now ?? DateTime.now(), now: now);

  void saveWeek(MealPlanWeek week) {
    final start = week.weekStart;
    if (start == null) return;
    final all = _all()..[start] = _encode(week);
    database.setPreference(_key, jsonEncode(all));
  }

  /// Back-compat save; frames without a week land on the current week.
  void save(MealPlanWeek week, {DateTime? now}) {
    saveWeek(
      week.weekStart != null
          ? week
          : MealPlanWeek(
              weekStart: WellnessRepository.dateKey(
                mealPlanMonday(now ?? DateTime.now()),
              ),
              days: week.days,
              targets: week.targets,
            ),
    );
  }

  bool hasWeek(DateTime monday) => loadWeek(monday) != null;

  /// Copies [fromMonday]'s plan onto [toMonday] (targets included),
  /// replacing whatever was there. Null when the source week is empty.
  MealPlanWeek? copyWeek(DateTime fromMonday, DateTime toMonday) {
    final source = loadWeek(fromMonday);
    if (source == null) return null;
    final copy = MealPlanWeek(
      weekStart: WellnessRepository.dateKey(mealPlanMonday(toMonday)),
      days: source.days,
      targets: source.targets,
    );
    saveWeek(copy);
    return copy;
  }

  /// Copies [items] into the log for [day] (yyyy-mm-dd). Returns the count.
  int applyItems(List<MealPlanItem> items, String day) {
    if (!WellnessRepository.validDay(day)) {
      throw ArgumentError('Invalid day');
    }
    final repo = WellnessRepository(database);
    for (final item in items) {
      repo.saveFood(
        FoodEntry(
          id: const Uuid().v4(),
          day: day,
          meal: item.meal,
          name: item.name,
          kcal: item.kcal,
          protein: item.protein,
          carbs: item.carbs,
          fat: item.fat,
        ),
      );
    }
    return items.length;
  }

  /// Generates a frame for the week starting [monday] from that week's
  /// phase-aware targets (targetsForDay of the Monday, falling back to
  /// any day that week) and the user's frequent/library foods. The
  /// staple rotation shifts by week so consecutive weeks differ.
  /// Null when no targets are set — the UI says so, no invented numbers.
  MealPlanWeek? generateForWeek(
    DateTime monday, {
    bool zh = true,
    bool save = true,
  }) {
    final start = mealPlanMonday(monday);
    final wellness = WellnessRepository(database);
    NutritionTargets? targets;
    for (var i = 0; i < 7 && targets == null; i++) {
      targets = wellness.targetsForDay(start.add(Duration(days: i)));
    }
    if (targets == null) return null;
    List<ForgeFood> library = const [];
    try {
      library = FoodLibrary.decode(database.preference(FoodLibrary.key))
          .ranked(start);
    } catch (_) {
      library = const [];
    }
    final generated = const MealPlanGenerator().generate(
      targets: targets,
      frequent: wellness.frequentFoods(),
      library: library,
      zh: zh,
      weekSeed: start.difference(DateTime(2024)).inDays ~/ 7,
    );
    final week = MealPlanWeek(
      weekStart: WellnessRepository.dateKey(start),
      days: generated.days,
      targets: generated.targets,
    );
    if (save) saveWeek(week);
    return week;
  }

  MealPlanWeek? generateForToday({DateTime? now, bool zh = true}) =>
      generateForWeek(now ?? DateTime.now(), zh: zh);
}
