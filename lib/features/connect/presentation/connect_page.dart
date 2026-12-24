import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/forge_components.dart';
import '../../../infrastructure/forge_database.dart';

class ConnectPage extends StatefulWidget {
  const ConnectPage({super.key, required this.database});
  final ForgeDatabase database;
  @override
  State<ConnectPage> createState() => _ConnectPageState();
}

class _ConnectPageState extends State<ConnectPage> {
  late final repo = ForgeConnectRepository(widget.database);
  bool training = true, nutrition = false, recovery = false, busy = false;
  int days = 28;
  String? source;
  ForgePlan? plan;
  void message(String value) {
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(value)));
    }
  }

  Future<void> export() async {
    setState(() => busy = true);
    try {
      final data = repo.snapshot(
        now: DateTime.now(),
        days: days,
        training: training,
        nutrition: nutrition,
        recovery: recovery,
      );
      final name =
          'forge_snapshot_${WellnessRepository.dateKey(DateTime.now())}.json';
      final saved = await FilePicker.saveFile(
        fileName: name,
        mimeType: 'application/json',
        bytes: Uint8List.fromList(
          utf8.encode(const JsonEncoder.withIndent('  ').convert(data)),
        ),
      );
      if (saved != null && mounted) {
        message(
          tr(
            context,
            'Snapshot exported. Share only with assistants you trust.',
            '已匯出快照，請僅分享給信任的助理。',
          ),
        );
      }
    } catch (e) {
      message('Export: $e');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> load() async {
    setState(() {
      busy = true;
      source = null;
      plan = null;
    });
    try {
      final file = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: ['json'],
      );
      if (file == null) return;
      final length = file.lengthSync();
      if (length != null && length > ForgeConnectRepository.maxPlanBytes) {
        throw const FormatException('Plan too large');
      }
      final bytes = BytesBuilder(copy: false);
      await for (final chunk in file.readAsByteStream()) {
        if (bytes.length + chunk.length > ForgeConnectRepository.maxPlanBytes) {
          throw const FormatException('Plan too large');
        }
        bytes.add(chunk);
      }
      final draft = utf8.decode(bytes.takeBytes());
      final checked = repo.validatePlan(draft);
      if (mounted) {
        setState(() {
          source = draft;
          plan = checked;
        });
      }
    } catch (e) {
      message('Import: $e');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> apply() async {
    final draft = source;
    if (draft == null || plan == null) return;
    final approved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr(ctx, 'Apply reviewed plan?', '套用已審查計畫？')),
        content: Text(
          tr(
            ctx,
            'A new program is created without changing existing programs. If included, nutrition targets replace your current targets.',
            '將新增課表，不修改既有課表；若包含營養目標，將取代目前目標。',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(tr(ctx, 'Cancel', '取消')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(tr(ctx, 'Apply', '套用')),
          ),
        ],
      ),
    );
    if (!mounted || approved != true || source != draft) return;
    try {
      repo.applyPlan(draft);
      setState(() {
        source = null;
        plan = null;
      });
      message(
        tr(
          context,
          'Plan applied. Choose the new program from Training.',
          '計畫已套用，請至 Training 選擇新課表。',
        ),
      );
    } catch (e) {
      message('Apply: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final draft = plan, old = WellnessRepository(widget.database).targets;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            ForgeHeading(
              title: 'FORGE Connect',
              subtitle: tr(
                context,
                'Local file exchange · no automatic uploads',
                '本機檔案交換 · 不會自動上傳',
              ),
            ),
            const SizedBox(height: 12),
            // Trust, at a glance, before any toggle: glass pills on the
            // dark canvas, no account / upload / surprise apply.
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final (icon, label) in [
                  (Icons.lock_outline, tr(context, 'No account', '不需帳號')),
                  (Icons.cloud_off_outlined, tr(context, 'No uploads', '不會上傳')),
                  (
                    Icons.fact_check_outlined,
                    tr(context, 'You review first', '先審查再套用'),
                  ),
                ])
                  Container(
                    constraints: BoxConstraints(
                      maxWidth: MediaQuery.sizeOf(context).width - 64,
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.primary
                          .withValues(alpha: .12),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: Theme.of(context).colorScheme.primary
                            .withValues(alpha: .4),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          icon,
                          size: 15,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                        const SizedBox(width: 5),
                        Flexible(
                          child: Text(
                            label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.labelMedium
                                ?.copyWith(fontWeight: FontWeight.w700),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            ForgePanel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    tr(context, 'Export assistant snapshot', '匯出助理資料快照'),
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  Text(
                    tr(
                      context,
                      'The active exercise catalog is always included. Choose which private history to share. Free-text health notes are excluded.',
                      '一律包含可用動作庫；自行選擇要分享的私人紀錄。不包含健康備註。',
                    ),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<int>(
                    isExpanded: true,
                    initialValue: days,
                    decoration: InputDecoration(
                      labelText: tr(context, 'History range', '紀錄範圍'),
                    ),
                    items: [
                      for (final n in [7, 14, 28, 60, 90])
                        DropdownMenuItem(
                          value: n,
                          child: Text('$n ${tr(context, 'days', '天')}'),
                        ),
                    ],
                    onChanged: busy
                        ? null
                        : (n) {
                            if (n != null) setState(() => days = n);
                          },
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    secondary: const Icon(Icons.fitness_center_outlined),
                    title: Text(tr(context, 'Training & programs', '訓練及課表')),
                    subtitle: Text(
                      tr(
                        context,
                        'Sessions, sets and your programs',
                        '訓練紀錄、組數與課表',
                      ),
                    ),
                    value: training,
                    onChanged: busy
                        ? null
                        : (v) => setState(() => training = v),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    secondary: const Icon(Icons.restaurant_outlined),
                    title: Text(
                      tr(context, 'Daily nutrition totals', '每日飲食總量'),
                    ),
                    subtitle: Text(
                      tr(
                        context,
                        'Daily kcal and macro totals only',
                        '僅每日熱量與三大營養素總量',
                      ),
                    ),
                    value: nutrition,
                    onChanged: busy
                        ? null
                        : (v) => setState(() => nutrition = v),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    secondary: const Icon(Icons.monitor_heart_outlined),
                    title: Text(tr(context, 'Recovery & physique', '恢復與體態')),
                    subtitle: Text(
                      tr(
                        context,
                        'Sleep, weight and body metrics',
                        '睡眠、體重與身體測量',
                      ),
                    ),
                    value: recovery,
                    onChanged: busy
                        ? null
                        : (v) => setState(() => recovery = v),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    () {
                      final parts = [
                        if (training) tr(context, 'Training', '訓練'),
                        if (nutrition) tr(context, 'Nutrition', '飲食'),
                        if (recovery) tr(context, 'Recovery', '恢復'),
                      ];
                      final what = parts.isEmpty
                          ? tr(context, 'Exercise catalog only', '僅動作庫')
                          : parts.join(' · ');
                      return tr(
                        context,
                        'Sharing: $what · last $days days',
                        '將分享：$what · 最近 $days 天',
                      );
                    }(),
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 10),
                  FilledButton.icon(
                    onPressed: busy ? null : export,
                    icon: const Icon(Icons.file_upload_outlined),
                    label: Text(tr(context, 'Export JSON', '匯出 JSON')),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            ForgePanel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    tr(context, 'Import reviewed plan', '匯入計畫'),
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  Text(
                    tr(
                      context,
                      'Ask your assistant for a forge.plan.v1 JSON file. Review all changes before applying.',
                      '請助理產生 forge.plan.v1 JSON，先檢查所有變更再套用。',
                    ),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: busy ? null : load,
                    icon: const Icon(Icons.file_download_outlined),
                    label: Text(tr(context, 'Choose plan JSON', '選擇計畫 JSON')),
                  ),
                  if (draft != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      tr(context, 'Review pending changes', '審查待套用變更'),
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    if (draft.name != null) ...[
                      Text(
                        draft.name!,
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      for (final day in draft.days) ...[
                        const Divider(),
                        Text(
                          '${(Localizations.localeOf(context).languageCode == 'zh' ? ['週一', '週二', '週三', '週四', '週五', '週六', '週日'] : ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'])[day.weekday - 1]} · ${day.name}',
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        for (final e in day.exercises)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            child: Text(
                              '${e.name} · ${e.sets} ${tr(context, 'sets', '組')}${e.min == null ? '' : ' × ${e.min}–${e.max}'}',
                            ),
                          ),
                      ],
                    ],
                    if (draft.targets != null) ...[
                      const Divider(),
                      Text(
                        tr(
                          context,
                          'Current → proposed nutrition targets',
                          '目前 → 建議營養目標',
                        ),
                      ),
                      for (final item in [
                        ('kcal', old?.kcal, draft.targets!.kcal),
                        ('Protein', old?.protein, draft.targets!.protein),
                        ('Carbs', old?.carbs, draft.targets!.carbs),
                        ('Fat', old?.fat, draft.targets!.fat),
                      ])
                        Text(
                          '${item.$1}: ${item.$2?.toStringAsFixed(0) ?? '—'} → ${item.$3.toStringAsFixed(0)}',
                        ),
                    ],
                    const SizedBox(height: 12),
                    FilledButton(
                      onPressed: busy ? null : apply,
                      child: Text(tr(context, 'Confirm & apply', '確認套用')),
                    ),
                    TextButton(
                      onPressed: () => setState(() {
                        source = null;
                        plan = null;
                      }),
                      child: Text(tr(context, 'Discard preview', '取消預覽')),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 16),
            Text(
              tr(
                context,
                'Direct ChatGPT connection is not configured. You can use exported files without a plugin.',
                '尚未連接 ChatGPT，可不透過 Plugin 直接使用匯出的檔案。',
              ),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}
