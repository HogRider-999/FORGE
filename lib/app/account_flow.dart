import 'package:material_ui/material_ui.dart';

import '../core/forge_components.dart';
import '../features/wellness/data/weekly_plan.dart';
import '../infrastructure/forge_database.dart';

/// Toggle between English and Traditional Chinese, reporting failures.
void toggleAccountLanguage(
  BuildContext context,
  ValueChanged<String> onLanguage,
) {
  final zh = Localizations.localeOf(context).languageCode == 'zh';
  try {
    onLanguage(zh ? 'en' : 'zh');
  } catch (_) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(tr(context, 'Could not switch languages.', '無法切換語言。')),
      ),
    );
  }
}

class AccountLanguage extends StatelessWidget {
  const AccountLanguage({super.key, required this.onLanguage});
  final ValueChanged<String> onLanguage;
  @override
  Widget build(BuildContext context) {
    final zh = Localizations.localeOf(context).languageCode == 'zh';
    // Shows the CURRENT language; tapping switches to the other one.
    return TextButton.icon(
      style: TextButton.styleFrom(minimumSize: const Size(0, 44)),
      onPressed: () => toggleAccountLanguage(context, onLanguage),
      icon: const Icon(Icons.translate, size: 18),
      label: Text(zh ? '繁體中文' : 'English'),
    );
  }
}

class AccountFlow extends StatefulWidget {
  const AccountFlow({
    super.key,
    required this.database,
    required this.onLanguage,
    required this.onDone,
    this.editing = false,
  });
  final ForgeDatabase database;
  final ValueChanged<String> onLanguage;
  final VoidCallback onDone;
  final bool editing;
  @override
  State<AccountFlow> createState() => _AccountFlowState();
}

class _AccountFlowState extends State<AccountFlow> {
  LocalAccount get account => LocalAccount(widget.database);
  late final Map<String, String> draft;
  late final TextEditingController nickname;
  late int step;
  bool saving = false;
  String t(String en, String zh) => tr(context, en, zh);
  bool get zh => Localizations.localeOf(context).languageCode == 'zh';
  static const fields = [
    'nickname',
    'wake',
    'bed',
    'goal',
    'plan',
    'start',
    'weeks',
  ];
  List<String> get titles => [
    t('Nickname', '暱稱'),
    t('Wake-up time', '起床時間'),
    t('Bedtime', '就寢時間'),
    t('Goal', '目標'),
    t('Training program', '訓練課表'),
    t('Start date', '開始日期'),
    t('Duration', '持續時間'),
  ];
  Map<String, String> get defaults => {
    ...LocalAccount.defaults,
    'start': WellnessRepository.dateKey(DateTime.now()),
    'plan': account.selected.isEmpty ? 'new:upper' : account.selected,
  };
  @override
  void initState() {
    super.initState();
    step = widget.editing ? fields.length : -2;
    draft = account.read();
    nickname = TextEditingController(text: draft['nickname']);
  }

  @override
  void dispose() {
    nickname.dispose();
    super.dispose();
  }

  void jump(int n) {
    FocusScope.of(context).unfocus();
    setState(() => step = n);
  }

  void fill() {
    for (final e in defaults.entries) {
      if ((draft[e.key] ?? '').isEmpty) draft[e.key] = e.value;
    }
    jump(fields.length);
  }

  bool reviewing = false;
  void advance() {
    draft['nickname'] = (draft['nickname'] ?? '').trim();
    jump(reviewing || widget.editing ? fields.length : step + 1);
  }

  void save() {
    if (saving) return;
    saving = true;
    try {
      account.complete(draft, zh: zh);
    } catch (_) {
      saving = false;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(t('Could not save. Try again.', '儲存失敗，請再試一次。'))),
      );
      return;
    }
    widget.onDone();
  }

  void back() {
    if (widget.editing && step == fields.length) {
      Navigator.pop(context);
      return;
    }
    if (step < fields.length && (reviewing || widget.editing)) {
      jump(fields.length);
      return;
    }
    reviewing = false;
    jump(step - 1);
  }

  Map<String, String> get goals => {
    'bulk': t('Bulk', '增肌'),
    'cut': t('Cut', '減脂'),
    'maintain': t('Maintain', '維持'),
  };
  Map<String, String> get programs => {
    for (final p in ProgramRepository(widget.database).programs()) p.id: p.name,
    for (final p in LocalAccount.plans.entries)
      if (!ProgramRepository(widget.database).programs().any(
        (v) => v.id == widget.database.preference('rhythm_seed_${p.key}'),
      ))
        'new:${p.key}': zh ? p.value.$2 : p.value.$1,
    LocalAccount.free: t('Free training', '自由訓練'),
  };
  String value(String key) {
    final v = draft[key] ?? '';
    if (v.isEmpty) return t('Not set', '未設定');
    if (key == 'plan') return programs[v] ?? t('Not set', '未設定');
    if (key == 'goal') return goals[v] ?? '—';
    if (key == 'weeks') return zh ? '$v 週' : '$v weeks';
    return v;
  }

  String? planSubtitle(String id) {
    if (id == LocalAccount.free) {
      return t(
        'No fixed schedule · train what you want each day',
        '不固定排程 · 每天自由安排',
      );
    }
    if (!id.startsWith('new:')) {
      return t('Your existing program', '你現有的課表');
    }
    final plan = LocalAccount.plans[id.substring(4)];
    if (plan == null) return t('New weekly program', '建立每週課表');
    const en = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    const zhDays = ['週一', '週二', '週三', '週四', '週五', '週六', '週日'];
    final days = plan.$3.map((d) => zh ? zhDays[d.$1 - 1] : en[d.$1 - 1]);
    final counts = plan.$3.map((d) => d.$4.length);
    final lo = counts.reduce((a, b) => a < b ? a : b);
    final hi = counts.reduce((a, b) => a > b ? a : b);
    final perDay = lo == hi ? '$lo' : '$lo–$hi';
    return zh
        ? '每週 ${plan.$3.length} 天 · ${days.join('、')} · 每堂 $perDay 個動作'
        : '${plan.$3.length} days/week · ${days.join(', ')} · $perDay exercises/session';
  }

  Widget title(String text) => Padding(
    padding: const EdgeInsets.only(top: 8, bottom: 12),
    child: Text(
      text,
      style: const TextStyle(
        fontSize: 30,
        fontWeight: FontWeight.w800,
        height: 1.2,
        letterSpacing: -.7,
      ),
    ),
  );
  Widget note(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Text(
      text,
      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
        color: Theme.of(context).colorScheme.onSurfaceVariant,
        height: 1.5,
      ),
    ),
  );
  Widget action(
    String label,
    VoidCallback onTap, {
    IconData icon = Icons.arrow_forward_rounded,
  }) => FilledButton.icon(
    style: FilledButton.styleFrom(
      minimumSize: const Size(0, 54),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    onPressed: onTap,
    icon: Icon(icon),
    label: Text(label, textAlign: TextAlign.center),
  );
  Widget tile(
    String label,
    Widget icon,
    VoidCallback onTap, {
    bool selected = false,
    String? subtitle,
    String? id,
  }) {
    final c = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        shape: RoundedRectangleBorder(
          side: BorderSide(color: selected ? c.primary : c.outlineVariant),
          borderRadius: BorderRadius.circular(16),
        ),
        color: c.surface,
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          minTileHeight: 60,
          key: id == null ? null : ValueKey(id),
          splashColor: Colors.transparent,
          hoverColor: Colors.transparent,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 4,
          ),
          leading: SizedBox(
            width: 28,
            child: Center(
              child: IconTheme(
                data: IconThemeData(
                  color: selected ? c.primary : c.onSurfaceVariant,
                  size: 22,
                ),
                child: icon,
              ),
            ),
          ),
          title: Text(
            label,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          subtitle: subtitle == null
              ? null
              : Text(subtitle, style: const TextStyle(height: 1.4)),
          trailing: Icon(
            selected ? Icons.check_circle : Icons.chevron_right,
            color: selected ? c.primary : c.onSurfaceVariant,
          ),
          onTap: onTap,
        ),
      ),
    );
  }

  List<Widget> login() {
    void enter() => jump(-1);
    final c = Theme.of(context).colorScheme;
    return [
      const SizedBox(height: 8),
      Text(
        t('Train. Fuel.\nRecover.', '訓練、營養\n與恢復。'),
        style: const TextStyle(
          fontSize: 38,
          fontWeight: FontWeight.w800,
          letterSpacing: -1.1,
          height: 1.12,
        ),
      ),
      const SizedBox(height: 10),
      Text(
        t(
          'Your whole day on one screen — workout, food and sleep, no account needed.',
          '訓練、飲食與睡眠都在同一個畫面，免帳號就能開始。',
        ),
        style: TextStyle(color: c.onSurfaceVariant, fontSize: 14, height: 1.45),
      ),
      const SizedBox(height: 12),
      Text(
        '${t('Training', '訓練')} · ${t('Nutrition', '營養')} · ${t('Sleep', '睡眠')}',
        style: TextStyle(
          color: c.onSurfaceVariant,
          fontSize: 13,
          fontWeight: FontWeight.w600,
        ),
      ),
      const SizedBox(height: 14),
      Row(
        children: [
          Icon(
            Icons.lock_outline_rounded,
            size: 16,
            color: Theme.of(context).colorScheme.primary,
          ),
          const SizedBox(width: 7),
          Expanded(
            child: Text(
              t(
                'Local-first: your data stays on this device.',
                '本機優先：你的資料只留在這台裝置。',
              ),
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
      title(t('Sign in', '登入')),
      note(t('Every option opens the same local account.', '所有方式都開啟同一個本機帳號。')),
      KeyedSubtree(
        key: const ValueKey('login-local'),
        child: action(
          t('Use local account', '使用本機帳號'),
          enter,
          icon: Icons.account_circle_outlined,
        ),
      ),
      const SizedBox(height: 12),
      tile(
        'Google',
        const SizedBox(
          width: 24,
          child: Center(
            child: Text(
              'G',
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                color: Color(0xff729eff),
              ),
            ),
          ),
        ),
        enter,
        id: 'login-google',
      ),
      tile(
        'Apple',
        const Icon(Icons.apple, size: 26),
        enter,
        id: 'login-apple',
      ),
      tile(
        t('Email', '電子郵件'),
        const Icon(Icons.mail_outline_rounded),
        enter,
        id: 'login-email',
      ),
    ];
  }

  List<Widget> choice() => [
    title(t('Set up your account', '設定本機帳號')),
    note(
      t(
        'Each question is optional. Change your answers anytime in Settings.',
        '每一題都能跳過，之後可隨時在設定中調整。',
      ),
    ),
    tile(
      t('Customize', '自己設定'),
      const Icon(Icons.tune),
      () => jump(0),
      id: 'customize',
      subtitle: t('Schedule, goal and program', '作息、目標與課表'),
    ),
    tile(
      t('Skip setup', '略過設定'),
      const Icon(Icons.fast_forward_outlined),
      save,
      id: 'skip-all',
      subtitle: t('Go to Today with your existing data', '保留現有資料，直接進入首頁'),
    ),
    const SizedBox(height: 14),
    OutlinedButton(
      style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52)),
      onPressed: fill,
      child: Text(t('Preview defaults', '預覽預設值')),
    ),
    const SizedBox(height: 10),
    note(
      t(
        '07:00 wake-up · 23:00 bedtime · Maintain for 12 weeks. Keep your current program or start Upper / Lower.',
        '07:00 起床、23:00 就寢、維持 12 週。沿用目前課表，首次使用採上下身分化。',
      ),
    ),
  ];
  Future<void> pickTime(String key) async {
    final raw = (draft[key]!.isEmpty ? defaults[key]! : draft[key]!).split(':');
    final h = int.tryParse(raw.first) ?? 7;
    final m = int.tryParse(raw.last) ?? 0;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: h % 24, minute: m % 60),
    );
    if (mounted && time != null) {
      setState(
        () => draft[key] =
            '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}',
      );
    }
  }

  Future<void> pickDate() async {
    final day = DateTime.tryParse(draft['start'] ?? '') ?? DateTime.now();
    final d = await showDatePicker(
      context: context,
      firstDate: DateTime(1900),
      lastDate: DateTime(2200, 12, 31),
      initialDate: day.year < 1900 || day.year > 2200 ? DateTime.now() : day,
    );
    if (mounted && d != null) {
      setState(() => draft['start'] = WellnessRepository.dateKey(d));
    }
  }

  List<Widget> question() {
    final key = fields[step];
    final n = int.tryParse(draft['weeks'] ?? '') ?? 0;
    final choices = key == 'goal'
        ? goals
        : key == 'plan'
        ? programs
        : <String, String>{};
    final helper = switch (key) {
      'nickname' => t(
        'Shown in your greeting on Today. Optional.',
        '會出現在首頁的問候裡，選填。',
      ),
      'wake' => t(
        'Anchors your day plan and sleep window.',
        '用來安排你一天的節奏與睡眠時段。',
      ),
      'bed' => t(
        'Paired with wake-up to show your sleep goal.',
        '與起床時間一起計算睡眠目標。',
      ),
      'goal' => t(
        'Tunes nutrition targets and program advice.',
        '影響營養目標與課表建議。',
      ),
      'plan' => t('You can switch programs anytime later.', '之後隨時可以更換課表。'),
      'start' => t(
        'Day 1 of your block — today is a fine start.',
        '這個週期的第一天，今天開始也很好。',
      ),
      _ => t('A block you can finish beats a perfect one.', '能完成的週期，勝過完美的計畫。'),
    };
    return [
      Semantics(
        label: t(
          'Step ${step + 1} of ${fields.length}',
          '第 ${step + 1} / ${fields.length} 步',
        ),
        child: Row(
          children: [
            for (var i = 0; i < fields.length; i++) ...[
              if (i > 0) const SizedBox(width: 5),
              Expanded(
                child: AnimatedContainer(
                  duration: MediaQuery.disableAnimationsOf(context)
                      ? Duration.zero
                      : const Duration(milliseconds: 300),
                  height: 5,
                  decoration: BoxDecoration(
                    color: i <= step
                        ? Theme.of(context).colorScheme.primary
                        : Theme.of(context).colorScheme.outlineVariant
                              .withValues(alpha: .6),
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
      const SizedBox(height: 14),
      Text(
        t(
          'Step ${step + 1} of ${fields.length} · about a minute',
          '第 ${step + 1} / ${fields.length} 步 · 大約一分鐘',
        ),
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
          color: Theme.of(context).colorScheme.onSurfaceVariant,
          fontWeight: FontWeight.w600,
        ),
      ),
      title(titles[step]),
      Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Text(
          helper,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
            height: 1.45,
          ),
        ),
      ),
      if (key == 'nickname')
        TextField(
          controller: nickname,
          maxLength: 24,
          textInputAction: TextInputAction.done,
          autofillHints: const [AutofillHints.nickname],
          decoration: InputDecoration(
            labelText: t('Optional nickname', '暱稱（選填）'),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 16,
            ),
          ),
          // Keep the raw text while typing; trimming mid-word would
          // eat spaces. advance() trims before moving on.
          onChanged: (s) => draft[key] = s,
          onSubmitted: (_) => advance(),
        ),
      if (key == 'wake' || key == 'bed')
        tile(
          value(key),
          Icon(
            key == 'wake' ? Icons.wb_sunny_outlined : Icons.bedtime_outlined,
          ),
          () => pickTime(key),
        ),
      if (key == 'start')
        tile(value(key), const Icon(Icons.calendar_month_outlined), pickDate),
      if (key == 'weeks') ...[
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final w in [4, 8, 12, 16, 24])
              ChoiceChip(
                materialTapTargetSize: MaterialTapTargetSize.padded,
                labelPadding: const EdgeInsets.symmetric(
                  horizontal: 6,
                  vertical: 4,
                ),
                label: Text(zh ? '$w 週' : '$w weeks'),
                selected: n == w,
                onSelected: (_) => setState(() => draft[key] = '$w'),
              ),
          ],
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<int>(
          key: ValueKey(n),
          initialValue: n >= 1 && n <= 104 ? n : null,
          decoration: InputDecoration(labelText: t('Weeks', '週數')),
          items: [
            for (int i = 1; i <= 104; i++)
              DropdownMenuItem(value: i, child: Text('$i')),
          ],
          onChanged: (i) {
            if (i != null) setState(() => draft[key] = '$i');
          },
        ),
      ],
      for (final item in choices.entries)
        tile(
          item.value,
          Icon(key == 'goal' ? Icons.flag_outlined : Icons.fitness_center),
          () => setState(() => draft[key] = item.key),
          selected: draft[key] == item.key,
          subtitle: key == 'plan' ? planSubtitle(item.key) : null,
        ),
      if (defaults.containsKey(key))
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            style: TextButton.styleFrom(
              minimumSize: const Size(0, 44),
              padding: EdgeInsets.zero,
            ),
            onPressed: () => setState(() => draft[key] = defaults[key]!),
            child: Text(t('Use default', '使用預設值')),
          ),
        ),
      const SizedBox(height: 18),
      action(t('Continue', '繼續'), advance),
      const SizedBox(height: 6),
      TextButton(
        style: TextButton.styleFrom(minimumSize: const Size.fromHeight(48)),
        onPressed: () {
          draft[key] = '';
          if (key == 'nickname') nickname.clear();
          advance();
        },
        child: Text(
          widget.editing
              ? t('Clear this answer', '清除此項')
              : t('Skip this question', '跳過這一題'),
        ),
      ),
    ];
  }

  /// True when a confirmed phase is current or upcoming and the new
  /// answers differ from it. Saving answers never overwrites that
  /// phase; they only prefill the next plan draft.
  bool get phaseDiffers {
    try {
      final repo = WellnessRepository(widget.database);
      final today = calendarDay(DateTime.now());
      final active =
          repo.planForDay(today) ??
          repo.plans.where((p) => !p.end.isBefore(today)).firstOrNull;
      if (active == null) return false;
      return (draft['goal'] ?? '').isNotEmpty &&
              draft['goal'] != active.phase.goal.name ||
          (draft['start'] ?? '').isNotEmpty &&
              draft['start'] != dayKey(active.phase.start) ||
          (int.tryParse(draft['weeks'] ?? '') ?? 0) != 0 &&
              int.parse(draft['weeks']!) != active.phase.weeks;
    } catch (_) {
      return false;
    }
  }

  List<Widget> review() {
    final end = LocalAccount.lastDay(draft['start'], draft['weeks']);
    return [
      title(t('Your plan', '你的計畫')),
      for (final (i, key) in fields.indexed) ...[
        if (i > 0) const Divider(height: 1),
        ListTile(
          splashColor: Colors.transparent,
          hoverColor: Colors.transparent,
          contentPadding: EdgeInsets.zero,
          minTileHeight: 60,
          title: Text(titles[i]),
          subtitle: Text(
            value(key),
            style: const TextStyle(
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
          trailing: Icon(
            Icons.edit_outlined,
            size: 20,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
          onTap: () {
            reviewing = true;
            jump(i);
          },
        ),
      ],
      if (end != null)
        note('${t("End date", "結束日期")} · ${WellnessRepository.dateKey(end)}'),
      if (phaseDiffers)
        note(
          t(
            'Your current nutrition phase stays unchanged. These answers only prefill the next plan.',
            '目前的營養階段不會被更動；這些答案只會預填下一期計畫。',
          ),
        ),
      OutlinedButton(
        style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52)),
        onPressed: fill,
        child: Text(t('Fill empty fields with defaults', '以預設值補齊空白項目')),
      ),
      const SizedBox(height: 10),
      action(widget.editing ? t('Save', '儲存') : t('Go to Today', '進入首頁'), save),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final content = step == -2
        ? login()
        : step == -1
        ? choice()
        : step == fields.length
        ? review()
        : question();
    return PopScope(
      canPop: step == -2 || (widget.editing && step == fields.length),
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && step != -2) back();
      },
      child: Scaffold(
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: ListView(
                key: ValueKey(step),
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                // Scaffold resize already lifts the body above the
                // keyboard; adding viewInsets would only add dead
                // scroll space below the last field.
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                children: [
                  Row(
                    children: [
                      if (step != -2)
                        IconButton(
                          tooltip: t('Back', '返回'),
                          onPressed: back,
                          icon: const Icon(Icons.arrow_back),
                        ),
                      const Expanded(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            'FORGE',
                            style: TextStyle(
                              fontSize: 17,
                              letterSpacing: 3,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                      ),
                      AccountLanguage(onLanguage: widget.onLanguage),
                    ],
                  ),
                  const SizedBox(height: 12),
                  _StepEntrance(
                    key: ValueKey('step-$step'),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: content,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class ResetAccountTile extends StatelessWidget {
  const ResetAccountTile({
    super.key,
    required this.database,
    required this.onReset,
  });
  final ForgeDatabase database;
  final VoidCallback onReset;
  Future<void> reset(BuildContext context) async {
    final zh = Localizations.localeOf(context).languageCode == 'zh';
    final token = zh ? '重設' : 'RESET';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (c) {
        bool valid = false;
        return StatefulBuilder(
          builder: (ctx, refresh) => AlertDialog(
            scrollable: true,
            // Dialog already adds viewInsets to insetPadding.
            insetPadding: const EdgeInsets.fromLTRB(20, 24, 20, 16),
            title: Text(tr(c, 'Erase local account?', '清除本機帳號？')),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  tr(
                    c,
                    'This permanently clears this account, settings, programs, custom exercises, workouts, timers, saved foods, meal logs and health records. Backups are kept.',
                    '這會永久清除本機帳號、設定、課表、自訂動作、訓練、計時、儲存的食品、飲食與健康紀錄。保留既有備份。',
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                  autocorrect: false,
                  enableSuggestions: false,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) {
                    if (valid) Navigator.pop(c, true);
                  },
                  decoration: InputDecoration(
                    labelText: tr(c, 'Type RESET to confirm', '輸入「重設」確認'),
                  ),
                  onChanged: (v) => refresh(() => valid = v.trim() == token),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(c, false),
                child: Text(tr(c, 'Cancel', '取消')),
              ),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: Theme.of(c).colorScheme.error,
                  foregroundColor: Theme.of(c).colorScheme.onError,
                ),
                onPressed: valid ? () => Navigator.pop(c, true) : null,
                child: Text(tr(c, 'Erase and restart', '清除並重新開始')),
              ),
            ],
          ),
        );
      },
    );
    if (confirmed != true || !context.mounted) return;
    try {
      final catalogPath = await ForgeDatabase.catalogPath();
      if (!context.mounted || ModalRoute.of(context)?.isCurrent != true) return;
      await LocalAccount(database).verifiedReset(
        store: await ForgeDatabase.defaultSafetyStore(),
        confirmed: true,
        catalogPath: catalogPath,
        zh:
            WidgetsBinding.instance.platformDispatcher.locale.languageCode ==
            'zh',
      );
      onReset();
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              tr(context, 'Reset failed. Please try again.', '重設失敗，請再試一次。'),
            ),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: EdgeInsets.zero,
    minTileHeight: 56,
    leading: const Icon(Icons.restart_alt),
    textColor: Theme.of(context).colorScheme.error,
    iconColor: Theme.of(context).colorScheme.error,
    title: Text(tr(context, 'Reset local account', '重設本機帳號')),
    onTap: () => reset(context),
  );
}

/// Gentle fade/rise when moving between onboarding steps. Instant when
/// Reduce animation is on.
class _StepEntrance extends StatefulWidget {
  const _StepEntrance({super.key, required this.child});
  final Widget child;
  @override
  State<_StepEntrance> createState() => _StepEntranceState();
}

class _StepEntranceState extends State<_StepEntrance>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 340),
  );
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _c.value = 1;
    } else if (!_c.isAnimating && _c.value == 0) {
      _c.forward();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final anim = CurvedAnimation(parent: _c, curve: Curves.easeOutCubic);
    return FadeTransition(
      opacity: anim,
      child: SlideTransition(
        position: Tween(
          begin: const Offset(0, .02),
          end: Offset.zero,
        ).animate(anim),
        child: widget.child,
      ),
    );
  }
}
