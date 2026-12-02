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

  void addExercise(String sessionId, String exerciseId) {
    workouts.addExercise(sessionId, _uuid.v4(), exerciseId);
    notifyListeners();
  }

  void addSet(String exerciseId, WorkoutSet values) {
    workouts.addSet(exerciseId, values);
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
    notifyListeners();
  }

  void discard(String sessionId) {
    workouts.discardActive(sessionId);
    notifyListeners();
  }

  String newId() => _uuid.v4();
}
