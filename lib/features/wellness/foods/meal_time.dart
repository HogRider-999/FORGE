/// Which meal a log entry most likely belongs to at [time], so every
/// add flow can preselect it instead of always defaulting to breakfast.
/// The user can still change it in the portion sheet / dialog.
///
/// Slots: breakfast 04:00–10:29, lunch 10:30–14:29, snack 14:30–16:59,
/// dinner 17:00–20:59, snack again late night / before 04:00.
/// Pre-/post-workout are never guessed.
String mealForTime(DateTime time) {
  final minutes = time.hour * 60 + time.minute;
  return switch (minutes) {
    >= 240 && < 630 => 'Breakfast',
    >= 630 && < 870 => 'Lunch',
    >= 1020 && < 1260 => 'Dinner',
    _ => 'Snack',
  };
}
