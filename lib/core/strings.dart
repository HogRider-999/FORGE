import 'package:flutter/widgets.dart';

/// Text used by the features currently shipped in the app.
class ForgeStrings {
  const ForgeStrings(this.locale);

  final Locale locale;

  static ForgeStrings of(BuildContext context) =>
      ForgeStrings(Localizations.localeOf(context));

  bool get _zh => locale.languageCode == 'zh';
  String get appearance => _zh ? '外觀' : 'Appearance';
  String get theme => _zh ? '主題' : 'Theme';
  String get system => _zh ? '跟隨系統' : 'System';
  String get light => _zh ? '淺色' : 'Light';
  String get dark => _zh ? '深色' : 'Dark';
  String get exercises => _zh ? '動作庫' : 'Exercises';
  String get noExercises => _zh ? '尚未建立動作。' : 'No exercises yet.';
  String get addExercise => _zh ? '新增動作' : 'Add exercise';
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
}
