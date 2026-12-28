import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../../../infrastructure/forge_database.dart';

/// Coordinates the active workout; every accepted change is persisted first.
class WorkoutController extends ChangeNotifier {
  WorkoutController(this.database)
    : workouts = WorkoutRepository(database),
      library = ExerciseRepository(database);

  final ForgeDatabase database;
  final WorkoutRepository workouts;
  final ExerciseRepository library;
  final Uuid _uuid = const Uuid();

  WorkoutSession? get active => workouts.active();
  List<Exercise> get availableExercises => library.list();
  List<WorkoutExercise> exercises(String sessionId) =>
      workouts.exercises(sessionId);
  List<WorkoutSet> sets(String exerciseId) => workouts.sets(exerciseId);

  int defaultRestSeconds(String exerciseId) {
    final raw = database.preference('rest_default:$exerciseId') ?? '';
    final value = raw.length <= 5 ? int.tryParse(raw) : null;
    return value != null && value >= 1 && value <= 86400 ? value : 90;
  }

  DateTime? restDeadline(String sessionId) {
    final raw = database.preference('rest_timer');
    if (raw == null || raw.isEmpty || raw.length > 1024) return null;
    try {
      final value = jsonDecode(raw);
      if (value is! Map ||
          value['session_id'] != sessionId ||
          value['deadline'] is! String) {
        return null;
      }
      final parsed = DateTime.tryParse(value['deadline'] as String);
      return parsed != null && parsed.isUtc ? parsed : null;
    } on FormatException {
      return null;
    }
  }

  Duration? restRemaining(String sessionId, {DateTime? now}) {
    final raw = database.preference('rest_timer');
    if (raw == null || raw.isEmpty || raw.length > 1024) return null;
    try {
      final value = jsonDecode(raw);
      if (value is! Map || value['session_id'] != sessionId) return null;
      final paused = value['paused_ms'];
      if (paused is int) {
        return Duration(milliseconds: paused);
      }
      final deadline = restDeadline(sessionId);
      return deadline?.difference((now ?? DateTime.now()).toUtc());
    } on FormatException {
      return null;
    }
  }

  bool restPaused(String sessionId) =>
      restRemaining(sessionId) != null && restDeadline(sessionId) == null;

  int? restTarget(String sessionId) {
    final raw = database.preference('rest_timer');
    if (raw == null || raw.isEmpty || raw.length > 1024) return null;
    try {
      final value = jsonDecode(raw);
      if (value is! Map || value['session_id'] != sessionId) return null;
      final target = value['target_seconds'];
      return target is int && target >= 1 && target <= 86400 ? target : null;
    } on FormatException {
      return null;
    }
  }

  void resetRest(String sessionId, {DateTime? now}) {
    final target = restTarget(sessionId);
    if (target == null || active?.id != sessionId) return;
    database.setPreference(
      'rest_timer',
      jsonEncode({
        'session_id': sessionId,
        'target_seconds': target,
        'deadline': (now ?? DateTime.now())
            .toUtc()
            .add(Duration(seconds: target))
            .toIso8601String(),
      }),
    );
    notifyListeners();
  }

  void pauseRest(String sessionId, {DateTime? now}) {
    final deadline = restDeadline(sessionId);
    if (deadline == null || active?.id != sessionId) return;
    final remaining = deadline.difference((now ?? DateTime.now()).toUtc());
    database.setPreference(
      'rest_timer',
      jsonEncode({
        'session_id': sessionId,
        if (restTarget(sessionId) case final int target)
          'target_seconds': target,
        'paused_ms': remaining.inMilliseconds,
      }),
    );
    notifyListeners();
  }

  void resumeRest(String sessionId, {DateTime? now}) {
    if (!restPaused(sessionId) || active?.id != sessionId) return;
    final remaining = restRemaining(sessionId, now: now)!;
    final deadline = (now ?? DateTime.now()).toUtc().add(remaining);
    database.setPreference(
      'rest_timer',
      jsonEncode({
        'session_id': sessionId,
        if (restTarget(sessionId) case final int target)
          'target_seconds': target,
        'deadline': deadline.toIso8601String(),
      }),
    );
    notifyListeners();
  }

  void adjustRest(String sessionId, int seconds, {DateTime? now}) {
    if (active?.id != sessionId) return;
    final remaining = restRemaining(sessionId, now: now);
    if (remaining == null) return;
    final adjusted = (remaining + Duration(seconds: seconds)).inMilliseconds;
    final paused = restPaused(sessionId);
    final value = <String, Object>{'session_id': sessionId};
    if (restTarget(sessionId) case final int target) {
      value['target_seconds'] = target;
    }
    if (paused) {
      value['paused_ms'] = adjusted;
    } else {
      value['deadline'] = (now ?? DateTime.now())
          .toUtc()
          .add(Duration(milliseconds: adjusted))
          .toIso8601String();
    }
    database.setPreference('rest_timer', jsonEncode(value));
    notifyListeners();
  }

  void startRest(
    String sessionId,
    String exerciseId,
    int seconds, {
    DateTime? now,
  }) {
    if (seconds < 1 ||
        seconds > 86400 ||
        active?.id != sessionId ||
        !exercises(sessionId).any((item) => item.exerciseId == exerciseId)) {
      throw ArgumentError('Invalid rest timer');
    }
    final deadline = (now ?? DateTime.now()).toUtc().add(
      Duration(seconds: seconds),
    );
    database.setPreferences({
      'rest_default:$exerciseId': seconds.toString(),
      'rest_timer': jsonEncode({
        'session_id': sessionId,
        'target_seconds': seconds,
        'deadline': deadline.toIso8601String(),
      }),
    });
    notifyListeners();
  }

  void dismissRest() {
    database.setPreference('rest_timer', '');
    notifyListeners();
  }

  void start() {
    workouts.start(_uuid.v4(), DateTime.now());
    notifyListeners();
  }

  /// Start a new workout copied from a finished one: same exercises and
  /// sets (load/reps/time/distance and set type), all unchecked, so an
  /// ad-hoc workout does not have to be rebuilt exercise by exercise.
  /// Effort from last time (RIR/RPE/failure/notes) is not carried over —
  /// that belongs to today. Archived exercises are skipped and counted.
  /// Returns null when a workout is already running or nothing in the
  /// old workout can be repeated.
  ({int exercises, int skipped})? repeatFinished(String sessionId) {
    if (active != null) return null;
    if (!workouts.history().any((s) => s.id == sessionId)) return null;
    final available = {for (final e in library.list()) e.id};
    final source = workouts.exercises(sessionId);
    final repeatable = [
      for (final e in source)
        if (available.contains(e.exerciseId)) e,
    ];
    if (repeatable.isEmpty) return null;
    final newSessionId = _uuid.v4();
    workouts.start(newSessionId, DateTime.now());
    for (final exercise in repeatable) {
      final newExerciseId = _uuid.v4();
      workouts.addExercise(newSessionId, newExerciseId, exercise.exerciseId);
      for (final set in workouts.sets(exercise.id)) {
        workouts.addSet(
          newExerciseId,
          WorkoutSet(
            id: _uuid.v4(),
            loadKg: set.loadKg,
            repetitions: set.repetitions,
            durationSeconds: set.durationSeconds,
            distanceMeters: set.distanceMeters,
            type: set.type,
          ),
        );
      }
    }
    notifyListeners();
    return (
      exercises: repeatable.length,
      skipped: source.length - repeatable.length,
    );
  }

  void addExercise(String sessionId, String exerciseId) {
    workouts.addExercise(sessionId, _uuid.v4(), exerciseId);
    notifyListeners();
  }

  void addSet(String exerciseId, WorkoutSet values) {
    workouts.addSet(exerciseId, values);
    notifyListeners();
  }

  void insertWarmups(String exerciseId, List<WorkoutSet> sets) {
    workouts.insertWarmups(exerciseId, sets);
    notifyListeners();
  }

  void updateSet(WorkoutSet values) {
    workouts.updateSet(values);
    notifyListeners();
  }

  void removeExercise(String sessionId, String exerciseId) {
    workouts.removeExercise(sessionId, exerciseId);
    notifyListeners();
  }

  void moveExercise(String sessionId, String exerciseId, int destination) {
    workouts.moveExercise(sessionId, exerciseId, destination);
    notifyListeners();
  }

  void removeSet(String sessionExerciseId, String setId) {
    workouts.removeSet(sessionExerciseId, setId);
    notifyListeners();
  }

  void moveSet(String sessionExerciseId, String setId, int destination) {
    workouts.moveSet(sessionExerciseId, setId, destination);
    notifyListeners();
  }

  void saveNote(String sessionId, String note) {
    workouts.saveDraftNote(sessionId, note);
    notifyListeners();
  }

  void finish(String sessionId) {
    workouts.finish(sessionId, DateTime.now());
    if (restRemaining(sessionId) != null) {
      database.setPreference('rest_timer', '');
    }
    notifyListeners();
  }

  void discard(String sessionId) {
    workouts.discardActive(sessionId);
    if (restRemaining(sessionId) != null) {
      database.setPreference('rest_timer', '');
    }
    notifyListeners();
  }

  String newId() => _uuid.v4();
}
