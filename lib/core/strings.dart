import 'package:flutter/widgets.dart';

import 'measure_format.dart';

export 'measure_format.dart'
    show
        clockDuration,
        kmInputText,
        pacePerKm,
        parseClockDuration,
        smartDistance;

// Re-exported so part files that already import strings (the workout
// history page is part of workout_page.dart) can use the day-state
// chart helpers without a new import in their host library.
export 'skip_log.dart'
    show
        DayLogState,
        DayStateLegend,
        DayStateMarker,
        SkipKind,
        SkipLog,
        dayLogState,
        dayStateColor,
        dayStateLabel,
        showSkipDaySheet;

/// Text used by the features currently shipped in the app.
class ForgeStrings {
  const ForgeStrings(this.locale);

  final Locale locale;

  static ForgeStrings of(BuildContext context) =>
      ForgeStrings(Localizations.localeOf(context));

  bool get _zh => locale.languageCode == 'zh';
  String get historyChange => _zh ? '變更訓練紀錄' : 'Change workout record';
  String get historyBackupNotice => _zh
      ? '儲存前會在本機建立可還原的安全備份。'
      : 'A recoverable safety backup will be saved on this device first.';
  String get deleteWorkout => _zh ? '刪除這次訓練' : 'Delete workout';
  String get historyFailure => _zh
      ? '無法更新訓練紀錄。請檢查儲存空間後再試一次。'
      : 'Could not update the workout. Check storage and try again.';
  String get calendar => _zh ? '訓練日曆' : 'Training calendar';
  String get allDates => _zh ? '所有日期' : 'All dates';
  String weeklySummary(int sessions, int minutes) => _zh
      ? '本週完成 $sessions 次訓練，共 $minutes 分鐘'
      : 'Workouts this week: $sessions · $minutes min';
  String previousResult(String result) =>
      _zh ? '上次：$result' : 'Previous: $result';
  String get activeTraining => _zh ? '進行中的訓練' : 'Workout in progress';
  String get lastWorkout => _zh ? '最近一次訓練' : 'Last workout';
  String get thisWeek => _zh ? '本週訓練' : 'This week';
  String get finishedSessions => _zh ? '完成訓練' : 'Workouts';
  String get finishedSets => _zh ? '完成組數' : 'Completed sets';
  String get minutes => _zh ? '分鐘' : 'Minutes';
  String get todayTraining => _zh ? '今日訓練' : 'Today’s training';
  String get workoutStartError => _zh
      ? '無法開始訓練。請檢查課表中的動作是否已封存。'
      : 'Could not start the workout. Check the program for archived exercises.';
  String get home => _zh ? '首頁' : 'Home';
  String get overview => _zh ? '總覽' : 'Overview';
  String get recentWorkouts => _zh ? '近期訓練' : 'Recent workouts';
  String get recentWorkoutsEmpty =>
      _zh ? '已完成的訓練會顯示在這裡。' : 'Your completed sessions will appear here.';
  String get activeProgram => _zh ? '目前課表' : 'Active program';
  String get trainingWorkspace => _zh ? '你的訓練工作區' : 'Your training workspace';
  String get firstProgram => _zh ? '建立第一份課表' : 'Build your first program';
  String get firstProgramDescription => _zh
      ? '將訓練日、動作和休息日安排成課表。'
      : 'Organize training days, exercises and rest days into a plan.';
  String get workoutLibrary => _zh ? '訓練庫' : 'Workout library';
  String get managePrograms =>
      _zh ? '建立與管理訓練課表' : 'Create and manage training plans';
  String exerciseCount(int count) => _zh
      ? '$count 個動作'
      : count == 1
      ? '1 exercise'
      : '$count exercises';
  String setCount(int count) => _zh
      ? '$count 組'
      : count == 1
      ? '1 set'
      : '$count sets';
  String workingSetCount(int count) => _zh
      ? '$count 組正式組'
      : count == 1
      ? '1 working set'
      : '$count working sets';
  String nonWarmupSetCount(int count) => _zh
      ? '$count 組非暖身組'
      : count == 1
      ? '1 non-warm-up set'
      : '$count non-warm-up sets';
  String dayCount(int count) => _zh
      ? '$count 個訓練日'
      : count == 1
      ? '1 day'
      : '$count days';
  String daysPerWeek(int count) => _zh
      ? '每週 $count 天'
      : count == 1
      ? '1 day / week'
      : '$count days / week';
  String get progressEmptyCta =>
      _zh ? '完成一堂訓練後即可查看進度' : 'Finish a workout to see your progress';
  String get e1rmHint => _zh
      ? 'e1RM：依目前重量與次數估算的一次最大重量。'
      : 'e1RM: estimated one-rep max from your weight and reps.';
  String get rpeHint => _zh
      ? 'RPE：自覺用力程度，10 代表力竭、8 代表還能多做約 2 次。'
      : 'RPE: how hard a set felt — 10 is failure, 8 leaves about 2 reps.';
  String get rirHint => _zh
      ? 'RIR：力竭前還能再做的次數，RIR 2 代表還能多做約 2 次。'
      : 'RIR: reps left before failure — RIR 2 means about 2 more reps.';
  String get quickStart => _zh ? '快速開始' : 'Quick start';
  String get startEmptyWorkout => _zh ? '開始空白訓練' : 'Start empty workout';
  String get more => _zh ? '更多' : 'More';
  String get progress => _zh ? '進度' : 'Progress';
  String get resumeWorkout => _zh ? '繼續訓練' : 'Resume workout';
  String get appearance => _zh ? '外觀' : 'Appearance';
  String get theme => _zh ? '主題' : 'Theme';
  String get system => _zh ? '跟隨系統' : 'System';
  String get light => _zh ? '淺色' : 'Light';
  String get dark => _zh ? '深色' : 'Dark';
  String get exercises => _zh ? '動作庫' : 'Exercises';
  String get searchExercises =>
      _zh ? '搜尋動作或器材' : 'Search exercises or equipment';
  String get noMatchingExercises =>
      _zh ? '找不到符合的動作。' : 'No matching exercises.';
  String get training => _zh ? '訓練' : 'Training';
  String get programs => _zh ? '課表' : 'Programs';
  String get noPrograms => _zh ? '尚未建立課表。' : 'No programs yet.';
  String get addProgram => _zh ? '新增課表' : 'Add program';
  String get programName => _zh ? '課表名稱' : 'Program name';
  String get scheduleType => _zh ? '排程方式' : 'Schedule type';
  String get weekly => _zh ? '每週' : 'Weekly';
  String get rotating => _zh ? '循環' : 'Rotating';
  String get flexible => _zh ? '彈性' : 'Flexible';
  String get rename => _zh ? '重新命名' : 'Rename';
  String get duplicate => _zh ? '複製' : 'Duplicate';
  String copyName(String name) => _zh ? '$name（副本）' : '$name (copy)';
  String get archiveProgramPrompt => _zh
      ? '封存這份課表？既有訓練紀錄會保留。'
      : 'Archive this program? Existing workouts will be retained.';
  String get templates => _zh ? '訓練模板' : 'Workout templates';
  String get noTemplates => _zh ? '尚無訓練模板。' : 'No workout templates yet.';
  String get addTemplate => _zh ? '新增模板' : 'Add template';
  String get editTemplate => _zh ? '編輯模板' : 'Edit template';
  String get templateName => _zh ? '模板名稱' : 'Template name';
  String get templateNote => _zh ? '模板備註（選填）' : 'Template note (optional)';
  String get targetSets => _zh ? '目標組數' : 'Target sets';
  String get invalidTargetSets =>
      _zh ? '請輸入 1 至 20 組。' : 'Enter a number from 1 to 20.';
  String targetSetsValue(int count) => _zh
      ? '目標 $count 組'
      : count == 1
      ? '1 target set'
      : '$count target sets';
  String get schedule => _zh ? '排程' : 'Schedule';
  String get today => _zh ? '今日' : 'Today';
  String get startScheduled => _zh ? '開始排定的訓練' : 'Start scheduled workout';
  String get notScheduled => _zh ? '未排定' : 'Not scheduled';
  String get restDay => _zh ? '休息日' : 'Rest day';
  String get addRotationDay => _zh ? '新增循環日' : 'Add rotation day';
  String get advanceRotation => _zh ? '前進至下一個循環日' : 'Advance rotation';
  String get currentRotationDay => _zh ? '目前循環日' : 'Current rotation day';
  String get removeRotationPrompt =>
      _zh ? '移除這個循環日？' : 'Remove this rotation day?';
  String get startTemplate => _zh ? '依模板開始訓練' : 'Start workout from template';
  String get activeWorkoutExists => _zh
      ? '已有進行中的訓練，請先完成或放棄。'
      : 'A workout is already in progress. Finish or discard it first.';
  String get archivedExerciseInTemplate => _zh
      ? '模板包含已封存的動作，請先移除或更換。'
      : 'This template contains an archived exercise. Remove or replace it first.';
  String get removeTemplateExercisePrompt => _zh
      ? '從模板移除此動作？既有訓練紀錄會保留。'
      : 'Remove this exercise from the template? Existing workouts will be retained.';
  String get chooseExercise => _zh ? '選擇動作' : 'Choose exercise';
  String get archivedExercise => _zh ? '動作已封存' : 'Exercise archived';
  String get templateUnavailable => _zh ? '模板無法使用' : 'Template unavailable';
  String get editTargets => _zh ? '編輯目標組數' : 'Edit target sets';
  String get flexibleHelp =>
      _zh ? '從下方選擇模板以開始訓練。' : 'Select a template below to start a workout.';
  String weekdayName(int weekday) {
    const en = [
      'Monday',
      'Tuesday',
      'Wednesday',
      'Thursday',
      'Friday',
      'Saturday',
      'Sunday',
    ];
    const zh = ['星期一', '星期二', '星期三', '星期四', '星期五', '星期六', '星期日'];
    return (_zh ? zh : en)[weekday - 1];
  }

  String get viewMode => _zh ? '訓練畫面' : 'Workout view';
  String get tableView => _zh ? '表格' : 'Table';
  String get focusView => _zh ? '專注' : 'Focus';
  String get mixedView => _zh ? '混合' : 'Mixed';
  String get previousExercise => _zh ? '上一個動作' : 'Previous exercise';
  String get nextExercise => _zh ? '下一個動作' : 'Next exercise';
  String get previousSet => _zh ? '上一組' : 'Previous set';
  String get nextSet => _zh ? '下一組' : 'Next set';
  String get loggedDay => _zh ? '已記錄' : 'Logged';
  String get skippedDay => _zh ? '已跳過' : 'Skipped';
  String get noRecordDay => _zh ? '未記錄' : 'No record';
  String get skipDay => _zh ? '跳過這天' : 'Skip this day';
  String get undoSkip => _zh ? '復原跳過' : 'Undo skip';
  String get openDay => _zh ? '開啟這天' : 'Open this day';
  String get history => _zh ? '訓練紀錄' : 'Workout history';
  String get noHistory => _zh ? '尚無已完成的訓練。' : 'No completed workouts yet.';
  String get started => _zh ? '開始時間' : 'Started';
  String get noWorkout => _zh ? '目前沒有進行中的訓練。' : 'No workout in progress.';
  String get startWorkout => _zh ? '開始訓練' : 'Start workout';
  String get addToWorkout => _zh ? '加入動作' : 'Add exercise';
  String get noAvailableExercises =>
      _zh ? '請先在動作庫新增動作。' : 'Add an exercise in the library first.';
  String get addSet => _zh ? '新增組數' : 'Add set';
  String get itemActions => _zh ? '更多操作' : 'More actions';
  String get moveUp => _zh ? '向上移動' : 'Move up';
  String get moveDown => _zh ? '向下移動' : 'Move down';
  String get remove => _zh ? '移除' : 'Remove';
  String get removeExercisePrompt =>
      _zh ? '移除這個動作及其所有組數？' : 'Remove this exercise and all of its sets?';
  String get removeSetPrompt => _zh ? '移除這一組？' : 'Remove this set?';
  String get editSet => _zh ? '編輯組數' : 'Edit set';
  String get loadKg => _zh ? '重量（公斤）' : 'Load (kg)';
  String decreaseValue(String label) => _zh ? '減少$label' : 'Decrease $label';
  String increaseValue(String label) => _zh ? '增加$label' : 'Increase $label';
  String get reps => _zh ? '次數' : 'Repetitions';
  String get seconds => _zh ? '時間（秒）' : 'Time (seconds)';
  String get meters => _zh ? '距離（公尺）' : 'Distance (meters)';
  String get timeMinSec => _zh ? '時間（分:秒）' : 'Time (min:sec)';
  String get distanceKm => _zh ? '距離（公里）' : 'Distance (km)';
  String get completed => _zh ? '已完成' : 'Completed';
  String get invalidNumber =>
      _zh ? '請輸入有效的非負數值。' : 'Enter a valid nonnegative number.';
  String get missingMeasurement =>
      _zh ? '完成的組數需要填寫紀錄。' : 'Completed sets need a measurement.';
  String get finishWorkout => _zh ? '結束訓練' : 'Finish workout';
  String get finishPrompt =>
      _zh ? '結束並儲存這次訓練？' : 'Finish and save this workout?';
  String get discardWorkout => _zh ? '放棄訓練' : 'Discard workout';
  String get discardPrompt => _zh
      ? '放棄這次訓練及其所有組數？此操作無法復原。'
      : 'Discard this workout and all its sets? This cannot be undone.';
  String elapsed(String time) => _zh ? '已訓練 $time' : 'Elapsed $time';
  String get noSets => _zh ? '尚無組數。' : 'No sets yet.';
  String get notes => _zh ? '訓練備註' : 'Workout notes';
  String get saveNotes => _zh ? '儲存備註' : 'Save notes';
  String get notesSaved => _zh ? '備註已儲存。' : 'Notes saved.';
  String get startRest => _zh ? '開始休息計時' : 'Start rest timer';
  String get restSeconds => _zh ? '休息時間（秒）' : 'Rest duration (seconds)';
  String get invalidRest =>
      _zh ? '請輸入 1 至 86400 秒。' : 'Enter a value from 1 to 86400 seconds.';
  String get cancelRest => _zh ? '結束休息計時' : 'Dismiss rest timer';
  String get restComplete => _zh ? '休息時間結束' : 'Rest complete';
  String get pauseTimer => _zh ? '暫停' : 'Pause';
  String get resetTimer => _zh ? '重新計時' : 'Reset';
  String get resumeTimer => _zh ? '繼續' : 'Resume';
  String restOvertime(String clock) => _zh ? '超時 $clock' : 'Overtime $clock';
  String restRemaining(String time) =>
      _zh ? '休息剩餘 $time' : 'Rest remaining $time';
  String setLabel(int index) => _zh ? '第 $index 組' : 'Set $index';
  String get noRecordedValues => _zh ? '尚未輸入數值' : 'No values recorded';
  String get previousColumn => _zh ? '上次' : 'Previous';
  String get repsColumn => _zh ? '次數' : 'Reps';
  String get kgUnit => _zh ? '公斤' : 'kg';
  String get metersUnit => _zh ? '公尺' : 'm';
  String get secondsUnit => _zh ? '秒' : 's';
  String get timeUnit => _zh ? '時間' : 'Time';
  String get kmUnit => _zh ? '公里' : 'km';
  String get minutesUnit => _zh ? '分鐘' : 'min';
  String get previousPerformance => _zh ? '上次紀錄' : 'Previous performance';
  String get noPrevious => _zh ? '沒有可比較的紀錄' : 'No comparable previous record';
  String get done => _zh ? '已完成' : 'Completed';
  String get pending => _zh ? '未完成' : 'Not completed';
  String loadValue(String value) => _zh ? '$value 公斤' : '$value kg';
  String repValue(String value) => _zh
      ? '$value 次'
      : value == '1'
      ? '1 rep'
      : '$value reps';
  String timeValue(String value) => _zh ? '$value 秒' : '$value sec';
  String distanceValue(String value) => _zh ? '$value 公尺' : '$value m';

  /// Cardio duration as a clock: 1530 -> "25:30".
  String durationValue(int seconds) => clockDuration(seconds);

  /// Distance in km from 1 km up, meters below.
  String smartDistanceValue(double meters) => smartDistance(meters, zh: _zh);

  /// "配速 5:30 /km" / "Pace 5:30 /km", null when not computable.
  String? paceValue(int? durationSeconds, double? distanceMeters) {
    final pace = pacePerKm(durationSeconds, distanceMeters);
    return pace == null ? null : '$paceLabel $pace';
  }

  String get paceLabel => _zh ? '配速' : 'Pace';
  String get noExercises => _zh ? '尚未建立動作。' : 'No exercises yet.';
  String get addExercise => _zh ? '新增動作' : 'Add exercise';
  String get addCommonExercises => _zh ? '加入常用動作' : 'Add common exercises';
  String get commonExercisesAdded => _zh
      ? '常用動作已加入；既有及封存的動作保持不變。'
      : 'Common exercises added; existing and archived entries were kept.';
  String get editExercise => _zh ? '編輯動作' : 'Edit exercise';
  String get exerciseName => _zh ? '動作名稱' : 'Exercise name';
  String get equipment => _zh ? '器材（選填）' : 'Equipment (optional)';
  String get measurement => _zh ? '紀錄方式' : 'Measurement';
  String get requiredField => _zh ? '請輸入名稱。' : 'Enter a name.';
  String get cancel => _zh ? '取消' : 'Cancel';
  String get save => _zh ? '儲存' : 'Save';
  String get archive => _zh ? '封存' : 'Archive';
  String get archivePrompt => _zh
      ? '封存此動作？既有紀錄會保留。'
      : 'Archive this exercise? Existing records will be retained.';
  String get loadReps => _zh ? '負重與次數' : 'Load and reps';
  String get bodyweight => _zh ? '自體重量' : 'Bodyweight';
  String get assisted => _zh ? '輔助重量' : 'Assisted';
  String get time => _zh ? '時間' : 'Time';
  String get distance => _zh ? '距離' : 'Distance';
  String get dataPrivacy => _zh ? '資料與隱私' : 'Data and privacy';
  String get exportData => _zh ? '匯出資料' : 'Export data';
  String get importData => _zh ? '匯入資料' : 'Import data';
  String get exportSafety =>
      _zh ? '匯出最近的還原前安全備份' : 'Export latest safety backup';
  String get backupNotice => _zh
      ? '備份包含目前的本機資料，且未加密。請妥善保管檔案。'
      : 'Backups contain your local data and are not encrypted. Keep them private.';
  String get exportSuccess => _zh ? '備份已匯出。' : 'Backup exported.';
  String get backupError => _zh
      ? '無法完成備份操作，請確認檔案並重試。'
      : 'Backup operation failed. Check the file and try again.';
  String get importConfirm => _zh
      ? '還原會取代目前所有資料。應用程式會先建立本機安全備份。確定繼續？'
      : 'Restore replaces all current data. A local safety backup will be created first. Continue?';
  String get restore => _zh ? '確認還原' : 'Restore';
  String get restoreSuccess => _zh ? '資料已還原。' : 'Data restored.';
  String get working => _zh ? '處理中…' : 'Working…';
  String backupCounts(int exercises, int sessions, int sets) => _zh
      ? '動作：$exercises、訓練：$sessions、組數：$sets'
      : 'Exercises: $exercises, workouts: $sessions, sets: $sets';
  String get saveError => _zh ? '無法儲存設定。' : 'Could not save settings.';
  String get startupError => _zh
      ? '無法開啟本機資料。請重新啟動應用程式。'
      : 'Unable to open local data. Please restart the app.';
  String get newerDatabase => _zh
      ? '資料由較新版本的 FORGE 建立。請更新應用程式後再開啟。'
      : 'This data was created by a newer version of FORGE. Update the app to open it.';
  String get setTargetsPrompt => _zh ? '目標未設定，點此設定' : 'No target set — set one';
  String get createNutritionPlan => _zh ? '建立營養計畫' : 'Create nutrition plan';
  String get noPhaseYet => _zh ? '尚未建立營養階段' : 'No nutrition phase yet';
  String get manualTargetsNoPhase =>
      _zh ? '已設定手動目標 · 尚未建立階段' : 'Manual targets set · no phase yet';
}
