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
    } catch (_) {
      if (mounted) {
        message(tr(context, 'Export failed. Try again.', '匯出失敗，請再試一次。'));
      }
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
    } catch (_) {
      if (mounted) {
        message(
          tr(
            context,
            'Could not read that plan file. Check it is a forge.plan.v1 JSON.',
            '無法讀取該計畫檔，請確認是 forge.plan.v1 JSON。',
          ),
        );
      }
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
    } catch (_) {
      if (mounted) {
        message(tr(context, 'Could not apply the plan.', '無法套用計畫。'));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final draft = plan, old = WellnessRepository(widget.database).targets;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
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
            Text(
              [
                tr(context, 'No account', '不需帳號'),
                tr(context, 'No uploads', '不會上傳'),
                tr(context, 'You review first', '先審查再套用'),
              ].join(' · '),
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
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
                  const SizedBox(height: 4),
                  Text(
                    tr(
                      context,
                      'Exercise catalog always included. You choose the rest; health notes never leave.',
                      '一律包含動作庫，其餘由你決定；健康備註不會匯出。',
                    ),
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                      height: 1.45,
                    ),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<int>(
                    isExpanded: true,
                    initialValue: days,
                    decoration: InputDecoration(
                      labelText: tr(context, 'History range', '紀錄範圍'),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 16,
                      ),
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
                    minTileHeight: 60,
                    secondary: Icon(
                      Icons.fitness_center_outlined,
                      size: 20,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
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
                    minTileHeight: 60,
                    secondary: Icon(
                      Icons.restaurant_outlined,
                      size: 20,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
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
                    minTileHeight: 60,
                    secondary: Icon(
                      Icons.monitor_heart_outlined,
                      size: 20,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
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
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      fontWeight: FontWeight.w600,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  const SizedBox(height: 10),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(52),
                    ),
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
                  const SizedBox(height: 4),
                  Text(
                    tr(
                      context,
                      'A forge.plan.v1 JSON from your assistant. Nothing applies until you confirm.',
                      '助理產生的 forge.plan.v1 JSON；確認前不會套用任何變更。',
                    ),
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                      height: 1.45,
                    ),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(52),
                    ),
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
                              style: const TextStyle(
                                fontFeatures: [FontFeature.tabularFigures()],
                              ),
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
                      const SizedBox(height: 6),
                      for (final item in [
                        ('kcal', old?.kcal, draft.targets!.kcal),
                        ('Protein', old?.protein, draft.targets!.protein),
                        ('Carbs', old?.carbs, draft.targets!.carbs),
                        ('Fat', old?.fat, draft.targets!.fat),
                      ])
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 3),
                          child: Row(
                            children: [
                              Expanded(child: Text(item.$1)),
                              Text(
                                '${item.$2?.toStringAsFixed(0) ?? '—'} → ${item.$3.toStringAsFixed(0)}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                  fontFeatures: [FontFeature.tabularFigures()],
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                    const SizedBox(height: 12),
                    FilledButton(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(52),
                      ),
                      onPressed: busy ? null : apply,
                      child: Text(tr(context, 'Confirm & apply', '確認套用')),
                    ),
                    TextButton(
                      style: TextButton.styleFrom(
                        minimumSize: const Size.fromHeight(44),
                      ),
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
                'No direct ChatGPT link yet — exported files work without a plugin.',
                '尚未直連 ChatGPT；匯出檔案不需 Plugin 也能用。',
              ),
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                height: 1.45,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
