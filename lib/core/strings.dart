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
  String get saveError => _zh ? '無法儲存設定。' : 'Could not save settings.';
  String get startupError => _zh
      ? '無法開啟本機資料。請重新啟動應用程式。'
      : 'Unable to open local data. Please restart the app.';
  String get newerDatabase => _zh
      ? '資料由較新版本的 FORGE 建立。請更新應用程式後再開啟。'
      : 'This data was created by a newer version of FORGE. Update the app to open it.';
}
