import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:material_ui/material_ui.dart';

import '../../../core/forge_components.dart';
import '../../../infrastructure/forge_database.dart';
import '../../wellness/meal_plan/meal_plan_section.dart';
import '../ai_handoff.dart';

class ConnectPage extends StatefulWidget {
  const ConnectPage({super.key, required this.database});
  final ForgeDatabase database;
  @override
  State<ConnectPage> createState() => _ConnectPageState();
}

class _ConnectPageState extends State<ConnectPage> with WidgetsBindingObserver {
  late final repo = ForgeConnectRepository(widget.database);
  late final handoff = AiHandoff(widget.database);
  bool training = true, nutrition = false, recovery = false, busy = false;
  int days = 28;
  String? source;
  ForgePlan? plan;
  AiTemplate template = AiTemplate.mealPlan;
  final pasteController = TextEditingController();
  AiPreview? preview;
  String? pasteError;

  /// Step 2 done for the current choice: show where to paste next.
  bool copied = false;

  /// forge.ai.v1 reply spotted on the clipboard (page open / app resume).
  /// Only ever a banner — nothing imports until the user taps through
  /// preview and confirm.
  AiClipboardHit? clipboardHit;

  /// Clipboard text the user already dismissed, discarded or applied, so
  /// the banner does not keep coming back for the same reply.
  String? ignoredClipboard;
  final previewKey = GlobalKey();

  bool get zh => Localizations.localeOf(context).languageCode == 'zh';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => checkClipboard());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    pasteController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Coming back from ChatGPT/Miku with the reply copied: spot it here.
    if (state == AppLifecycleState.resumed) checkClipboard();
  }

  Future<void> checkClipboard() async {
    final String? text;
    try {
      text = (await Clipboard.getData(Clipboard.kTextPlain))?.text;
    } catch (_) {
      return; // Clipboard unavailable (e.g. web permission): stay silent.
    }
    if (!mounted || text == null || text == ignoredClipboard) return;
    if (preview != null && text == pasteController.text) return;
    final hit = handoff.detectClipboard(text);
    if (hit == null) {
      if (clipboardHit != null) setState(() => clipboardHit = null);
      return;
    }
    if (clipboardHit?.text != hit.text) {
      setState(() => clipboardHit = hit);
    }
  }

  /// One tap from the banner to the preview (or to the fix guidance).
  void importClipboardHit() {
    final hit = clipboardHit;
    if (hit == null) return;
    setState(() {
      clipboardHit = null;
      pasteController.text = hit.text;
      preview = hit.preview;
      pasteError = hit.error?.message(zh: zh);
    });
    _scrollToPreview();
  }

  void dismissClipboardHit() {
    setState(() {
      ignoredClipboard = clipboardHit?.text;
      clipboardHit = null;
    });
  }

  void _scrollToPreview() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final target = previewKey.currentContext;
      if (target != null) {
        Scrollable.ensureVisible(
          target,
          duration: const Duration(milliseconds: 300),
          alignment: 0.05,
        );
      }
    });
  }

  Future<void> copyPrompt() async {
    await Clipboard.setData(
      ClipboardData(text: handoff.prompt(template, zh: zh)),
    );
    if (mounted) setState(() => copied = true);
  }

  Future<void> copyFixRequest() async {
    await Clipboard.setData(ClipboardData(text: AiHandoff.fixRequest(zh: zh)));
    if (mounted) {
      message(
        tr(
          context,
          'Copied. Paste it to the AI, then copy its whole reply back here.',
          '已複製，貼給 AI 後，再把它的整段回覆複製回來。',
        ),
      );
    }
  }

  /// Paste and preview in one tap.
  Future<void> pasteFromClipboard() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    if (!mounted) return;
    final text = data?.text ?? '';
    if (text.trim().isEmpty) {
      message(
        tr(
          context,
          'Clipboard is empty. Copy the AI reply first, then come back.',
          '剪貼簿是空的，請先複製 AI 回覆再回來。',
        ),
      );
      return;
    }
    pasteController.text = text;
    checkPaste();
    _scrollToPreview();
  }

  void checkPaste() {
    try {
      setState(() {
        preview = handoff.parse(pasteController.text);
        pasteError = null;
        clipboardHit = null;
      });
    } on AiParseException catch (e) {
      setState(() {
        preview = null;
        pasteError = e.message(zh: zh);
      });
    } catch (_) {
      setState(() {
        preview = null;
        pasteError = tr(
          context,
          'Could not read that reply. Ask the AI to reply with JSON only, then copy the whole reply again.',
          '無法讀取這份回覆，請 AI 只回覆 JSON，再整段複製一次。',
        );
      });
    }
  }

  /// The preview above is the review; this button is the confirm. No
  /// second dialog on top of it.
  void applyPreview() {
    final current = preview;
    if (current == null) return;
    try {
      final result = handoff.apply(current);
      setState(() {
        ignoredClipboard = pasteController.text;
        preview = null;
        pasteError = null;
        clipboardHit = null;
        copied = false;
        pasteController.clear();
      });
      message(switch (current.kind) {
        AiPreviewKind.mealPlan => tr(
          context,
          'Added ${result.foodsAdded} foods to your log.',
          '已加入 ${result.foodsAdded} 項食物到紀錄。',
        ),
        AiPreviewKind.program => tr(
          context,
          'New program added. Choose it from Training.',
          '已新增課表，請至 Training 選擇。',
        ),
        AiPreviewKind.prGoals => tr(
          context,
          'Saved ${result.goalsSaved} PR goals.',
          '已儲存 ${result.goalsSaved} 個 PR 目標。',
        ),
      });
    } on AiParseException catch (e) {
      setState(() => pasteError = e.message(zh: zh));
    } on StateError {
      message(
        tr(
          context,
          'This reply was already applied. Nothing was added twice.',
          '這份回覆已經套用過了，不會重複加入。',
        ),
      );
    } catch (_) {
      message(
        tr(
          context,
          'Could not apply the reply. Nothing was changed.',
          '無法套用這份回覆，未變更任何資料。',
        ),
      );
    }
  }

  void discardPreview() {
    setState(() {
      ignoredClipboard = pasteController.text;
      preview = null;
      pasteError = null;
      pasteController.clear();
    });
  }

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
                '3 steps · you review before anything is added',
                '三步驟 · 加入前先由你確認',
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
            if (clipboardHit != null && preview == null) ...[
              _clipboardBanner(context, clipboardHit!),
              const SizedBox(height: 12),
            ],
            _aiFlowPanel(context),
            const SizedBox(height: 16),
            MealPlanSection(database: widget.database),
            const SizedBox(height: 8),
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: Text(
                tr(context, 'File exchange', '檔案交換'),
                style: Theme.of(context).textTheme.titleMedium,
              ),
              subtitle: Text(
                tr(
                  context,
                  'Snapshot export and plan-file import',
                  '快照匯出與計畫檔匯入',
                ),
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
              children: [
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
                        title: Text(
                          tr(context, 'Training & programs', '訓練及課表'),
                        ),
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
                        title: Text(
                          tr(context, 'Recovery & physique', '恢復與體態'),
                        ),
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
                        label: Text(
                          tr(context, 'Choose plan JSON', '選擇計畫 JSON'),
                        ),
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
                                padding: const EdgeInsets.symmetric(
                                  vertical: 4,
                                ),
                                child: Text(
                                  '${e.name} · ${e.sets} ${tr(context, 'sets', '組')}${e.min == null ? '' : ' × ${e.min}–${e.max}'}',
                                  style: const TextStyle(
                                    fontFeatures: [
                                      FontFeature.tabularFigures(),
                                    ],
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
                                      fontFeatures: [
                                        FontFeature.tabularFigures(),
                                      ],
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
              ],
            ),
            const SizedBox(height: 16),
            Text(
              tr(
                context,
                'No direct ChatGPT link and no API key — FORGE sends nothing, you copy and paste.',
                '不直連 ChatGPT、不需 API key，FORGE 不會送出任何資料，由你複製貼上。',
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

  String _kindLabel(BuildContext context, AiPreviewKind kind) => switch (kind) {
    AiPreviewKind.mealPlan => tr(context, 'Meal plan', '一週菜單'),
    AiPreviewKind.program => tr(context, 'Program', '新課表'),
    AiPreviewKind.prGoals => tr(context, 'PR goals', 'PR 目標'),
  };

  /// One-tap import offer for a reply spotted on the clipboard.
  Widget _clipboardBanner(BuildContext context, AiClipboardHit hit) {
    final theme = Theme.of(context);
    final found = hit.preview;
    final detail = found == null
        ? tr(
            context,
            'It needs a small fix first — tap to see how.',
            '需要先修正一下，點開看怎麼做。',
          )
        : switch (found.kind) {
            AiPreviewKind.mealPlan => tr(
              context,
              '${found.mealFoodCount} foods · ${found.mealDays.length} days. Nothing added yet.',
              '${found.mealFoodCount} 項食物 · ${found.mealDays.length} 天，尚未加入。',
            ),
            AiPreviewKind.program => tr(
              context,
              '${found.name ?? ''} · ${found.resolvedExercises} exercises. Nothing added yet.',
              '${found.name ?? ''} · ${found.resolvedExercises} 個動作，尚未加入。',
            ),
            AiPreviewKind.prGoals => tr(
              context,
              '${found.resolvedGoals} goals. Nothing added yet.',
              '${found.resolvedGoals} 個目標，尚未加入。',
            ),
          };
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
      decoration: BoxDecoration(
        color: theme.colorScheme.primary.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: theme.colorScheme.primary),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.auto_awesome_outlined,
                color: theme.colorScheme.primary,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      found == null
                          ? tr(context, 'AI reply found', '找到 AI 回覆')
                          : tr(
                              context,
                              'AI reply found · ${_kindLabel(context, found.kind)}',
                              '找到 AI 回覆 · ${_kindLabel(context, found.kind)}',
                            ),
                      style: theme.textTheme.titleSmall,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      detail,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: tr(context, 'Dismiss', '略過'),
                constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                onPressed: dismissClipboardHit,
                icon: const Icon(Icons.close, size: 20),
              ),
            ],
          ),
          const SizedBox(height: 8),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
            ),
            onPressed: importClipboardHit,
            icon: const Icon(Icons.download_outlined),
            label: Text(
              found == null
                  ? tr(context, 'See how to fix', '看如何修正')
                  : tr(context, 'Preview & import', '預覽並匯入'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _stepHeader(
    BuildContext context,
    int step,
    String title, {
    required bool done,
    required bool active,
  }) {
    final theme = Theme.of(context);
    final filled = done || active;
    return Row(
      children: [
        Container(
          width: 28,
          height: 28,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: filled
                ? theme.colorScheme.primary
                : theme.colorScheme.surfaceContainerHighest,
          ),
          child: done
              ? Icon(Icons.check, size: 16, color: theme.colorScheme.onPrimary)
              : Text(
                  '$step',
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: filled
                        ? theme.colorScheme.onPrimary
                        : theme.colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w700,
                  ),
                ),
        ),
        const SizedBox(width: 10),
        Expanded(child: Text(title, style: theme.textTheme.titleMedium)),
      ],
    );
  }

  Widget _choiceCard(
    BuildContext context, {
    required AiTemplate value,
    required IconData icon,
    required String title,
    required String subtitle,
  }) {
    final theme = Theme.of(context);
    final selected = template == value;
    return Semantics(
      button: true,
      selected: selected,
      label: '$title. $subtitle',
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => setState(() {
          template = value;
          copied = false;
        }),
        child: Container(
          constraints: const BoxConstraints(minHeight: 64),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: selected
                ? theme.colorScheme.primary.withValues(alpha: 0.12)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected
                  ? theme.colorScheme.primary
                  : theme.colorScheme.outlineVariant,
              width: selected ? 2 : 1,
            ),
          ),
          child: Row(
            children: [
              Icon(
                icon,
                size: 24,
                color: selected
                    ? theme.colorScheme.primary
                    : theme.colorScheme.onSurfaceVariant,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(title, style: theme.textTheme.titleSmall),
                    Text(
                      subtitle,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                selected ? Icons.check_circle : Icons.radio_button_unchecked,
                color: selected
                    ? theme.colorScheme.primary
                    : theme.colorScheme.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// The whole handoff in one panel: 1 pick, 2 copy for AI, 3 bring the
  /// reply back. Preview + confirm live in step 3.
  Widget _aiFlowPanel(BuildContext context) {
    final theme = Theme.of(context);
    final current = preview;
    final goals = handoff.savedPrGoals();
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
      height: 1.45,
    );
    return ForgePanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            tr(context, 'Ask an AI', '問 AI'),
            style: theme.textTheme.titleMedium,
          ),
          const SizedBox(height: 16),
          _stepHeader(
            context,
            1,
            tr(context, 'What do you want?', '你想要什麼？'),
            done: copied,
            active: !copied,
          ),
          const SizedBox(height: 10),
          _choiceCard(
            context,
            value: AiTemplate.mealPlan,
            icon: Icons.restaurant_outlined,
            title: tr(context, 'Meal plan', '一週菜單'),
            subtitle: tr(context, 'Foods added to your log', '加入飲食紀錄'),
          ),
          const SizedBox(height: 8),
          _choiceCard(
            context,
            value: AiTemplate.program,
            icon: Icons.fitness_center_outlined,
            title: tr(context, 'Program', '新課表'),
            subtitle: tr(context, 'Added beside your programs', '不取代舊課表'),
          ),
          const SizedBox(height: 8),
          _choiceCard(
            context,
            value: AiTemplate.pr,
            icon: Icons.flag_outlined,
            title: tr(context, 'PR goals', 'PR 目標'),
            subtitle: tr(context, 'Next target per lift', '每個動作的下一個目標'),
          ),
          const SizedBox(height: 20),
          _stepHeader(
            context,
            2,
            tr(context, 'Copy for AI', '複製給 AI'),
            done: current != null,
            active: copied && current == null,
          ),
          const SizedBox(height: 10),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(56),
            ),
            onPressed: copyPrompt,
            icon: const Icon(Icons.content_copy_outlined),
            label: Text(
              copied
                  ? tr(context, 'Copy again', '再複製一次')
                  : tr(context, 'Copy for AI', '複製給 AI'),
            ),
          ),
          if (copied) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: theme.colorScheme.primary.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.check_circle_outline,
                    size: 20,
                    color: theme.colorScheme.primary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      tr(
                        context,
                        'Copied. Paste it into ChatGPT or Miku and send. '
                            'Then copy the AI\'s whole reply and come back — '
                            'FORGE will spot it.',
                        '已複製。貼給 ChatGPT 或 Miku 送出，再把 AI 的整段回覆複製回來，'
                            'FORGE 會自動找到它。',
                      ),
                      style: theme.textTheme.bodyMedium?.copyWith(height: 1.45),
                    ),
                  ),
                ],
              ),
            ),
          ],
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            title: Text(
              tr(context, 'See what gets copied', '看複製了什麼'),
              style: theme.textTheme.bodyMedium,
            ),
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: SelectableText(
                  handoff.prompt(template, zh: zh),
                  style: theme.textTheme.bodySmall?.copyWith(height: 1.45),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          _stepHeader(
            context,
            3,
            tr(context, 'Bring the reply back', '把回覆帶回來'),
            done: false,
            active: current != null || pasteError != null,
          ),
          const SizedBox(height: 6),
          Text(
            tr(
              context,
              'Preview first. Nothing is added until you confirm, and existing data stays.',
              '先預覽，確認後才加入；既有資料保留。',
            ),
            style: muted,
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
            ),
            onPressed: pasteFromClipboard,
            icon: const Icon(Icons.content_paste_outlined),
            label: Text(tr(context, 'Paste reply', '貼上回覆')),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: pasteController,
            minLines: 3,
            maxLines: 6,
            decoration: InputDecoration(
              hintText: tr(context, '…or paste the reply here', '…或把回覆貼在這裡'),
              border: const OutlineInputBorder(),
            ),
            onChanged: (text) {
              // A pasted reply previews itself; no extra Preview tap.
              final trimmed = text.trim();
              if (trimmed.contains('forge.ai.v1') &&
                  (trimmed.endsWith('}') || trimmed.endsWith('```'))) {
                checkPaste();
              } else if (preview != null || pasteError != null) {
                setState(() {
                  preview = null;
                  pasteError = null;
                });
              }
            },
          ),
          if (pasteError != null) ...[
            const SizedBox(height: 10),
            Container(
              key: previewKey,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: theme.colorScheme.error.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: theme.colorScheme.error.withValues(alpha: 0.5),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.error_outline,
                        size: 20,
                        color: theme.colorScheme.error,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          pasteError!,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            height: 1.45,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(48),
                    ),
                    onPressed: copyFixRequest,
                    icon: const Icon(Icons.content_copy_outlined, size: 18),
                    label: Text(tr(context, 'Copy fix request', '複製修正請求')),
                  ),
                ],
              ),
            ),
          ],
          if (current != null) ...[
            const SizedBox(height: 16),
            KeyedSubtree(
              key: previewKey,
              child: _previewBody(context, current),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(56),
              ),
              onPressed: applyPreview,
              icon: const Icon(Icons.check),
              label: Text(tr(context, 'Confirm & apply', '確認套用')),
            ),
            TextButton(
              style: TextButton.styleFrom(
                minimumSize: const Size.fromHeight(44),
              ),
              onPressed: discardPreview,
              child: Text(tr(context, 'Discard', '不要了')),
            ),
          ],
          if (goals.isNotEmpty) ...[
            const Divider(height: 28),
            Text(
              tr(context, 'Saved PR goals', '已儲存的 PR 目標'),
              style: theme.textTheme.titleSmall,
            ),
            const SizedBox(height: 6),
            for (final goal in goals)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(
                  children: [
                    Expanded(child: Text(goal.name)),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        '${goal.targetKg} kg${goal.targetReps == null ? '' : ' × ${goal.targetReps}'}',
                        textAlign: TextAlign.end,
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }

  /// Plain "what will be added" lines at the top of the preview.
  List<String> _willAdd(BuildContext context, AiPreview current) {
    final lines = <String>[
      switch (current.kind) {
        AiPreviewKind.mealPlan => tr(
          context,
          '+ ${current.mealFoodCount} foods · ${current.mealDays.length} days '
              '(${current.mealDays.first.date} – ${current.mealDays.last.date})',
          '＋ ${current.mealFoodCount} 項食物 · ${current.mealDays.length} 天'
              '（${current.mealDays.first.date} – ${current.mealDays.last.date}）',
        ),
        AiPreviewKind.program => tr(
          context,
          '+ 1 new program${current.name == null ? '' : ' “${current.name}”'} · '
              '${current.programDays.length} days · ${current.resolvedExercises} exercises',
          '＋ 1 份新課表${current.name == null ? '' : '「${current.name}」'} · '
              '${current.programDays.length} 天 · ${current.resolvedExercises} 個動作',
        ),
        AiPreviewKind.prGoals => tr(
          context,
          '+ ${current.resolvedGoals} PR goals',
          '＋ ${current.resolvedGoals} 個 PR 目標',
        ),
      },
      switch (current.kind) {
        AiPreviewKind.mealPlan => tr(
          context,
          'Existing log entries stay.',
          '既有飲食紀錄保留。',
        ),
        AiPreviewKind.program => tr(
          context,
          'Existing programs stay.',
          '既有課表保留。',
        ),
        AiPreviewKind.prGoals => tr(
          context,
          'Only goals for the same exercise are replaced.',
          '僅取代相同動作的舊目標。',
        ),
      },
    ];
    final skipped = current.kind == AiPreviewKind.program
        ? current.skippedExercises
        : current.skippedGoals;
    if (skipped > 0) {
      lines.add(
        tr(
          context,
          '$skipped not in your catalog — skipped, listed below.',
          '$skipped 個不在動作庫，將略過（見下方）。',
        ),
      );
    }
    if (current.targets != null) {
      lines.add(
        tr(
          context,
          'Daily targets change to ${current.targets!.kcal.round()} kcal (below).',
          '每日目標改為 ${current.targets!.kcal.round()} kcal（見下方）。',
        ),
      );
    }
    return lines;
  }

  Widget _previewBody(BuildContext context, AiPreview current) {
    final theme = Theme.of(context);
    final weekdayLabels = zh
        ? ['週一', '週二', '週三', '週四', '週五', '週六', '週日']
        : ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    final mealLabels = {
      'Breakfast': tr(context, 'Breakfast', '早餐'),
      'Lunch': tr(context, 'Lunch', '午餐'),
      'Dinner': tr(context, 'Dinner', '晚餐'),
      'Snack': tr(context, 'Snack', '點心'),
      'Pre-workout': tr(context, 'Pre-workout', '練前'),
      'Post-workout': tr(context, 'Post-workout', '練後'),
    };
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
      height: 1.45,
    );
    final warnings = zh ? current.warningsZh : current.warningsEn;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          tr(context, 'Review before applying', '套用前審查'),
          style: theme.textTheme.titleSmall,
        ),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: theme.colorScheme.primary.withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                tr(context, 'Will add', '將加入'),
                style: theme.textTheme.titleSmall,
              ),
              const SizedBox(height: 4),
              for (final line in _willAdd(context, current))
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.check,
                        size: 16,
                        color: theme.colorScheme.primary,
                      ),
                      const SizedBox(width: 6),
                      Expanded(child: Text(line)),
                    ],
                  ),
                ),
            ],
          ),
        ),
        if (current.name != null) ...[
          const SizedBox(height: 4),
          Text(current.name!, style: theme.textTheme.titleLarge),
        ],
        if (current.summary != null) ...[
          const SizedBox(height: 4),
          Text(current.summary!, style: muted),
        ],
        for (final day in current.mealDays) ...[
          const Divider(),
          Text(
            '${weekdayLabels[day.weekday - 1]} · ${day.date} · ${day.kcal.round()} kcal',
            style: theme.textTheme.titleSmall,
          ),
          for (final entry in day.meals.entries) ...[
            Padding(
              padding: const EdgeInsets.only(top: 6, bottom: 2),
              child: Text(mealLabels[entry.key] ?? entry.key, style: muted),
            ),
            for (final food in entry.value)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(
                  children: [
                    Expanded(child: Text(food.name)),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        '${food.kcal.round()} kcal · P ${food.protein.round()}',
                        textAlign: TextAlign.end,
                        style: const TextStyle(
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ],
        for (final day in current.programDays) ...[
          const Divider(),
          Text(
            '${weekdayLabels[day.weekday - 1]} · ${day.name}',
            style: theme.textTheme.titleSmall,
          ),
          for (final exercise in day.exercises)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Text(
                exercise.resolved
                    ? '${exercise.resolvedName} · ${exercise.sets} ${tr(context, 'sets', '組')}'
                          '${exercise.repsMin == null ? '' : ' × ${exercise.repsMin}–${exercise.repsMax}'}'
                    : '${exercise.label} · ${tr(context, 'not in catalog, skipped', '不在動作庫，將略過')}',
                style: exercise.resolved
                    ? const TextStyle(
                        fontFeatures: [FontFeature.tabularFigures()],
                      )
                    : muted,
              ),
            ),
        ],
        for (final goal in current.prGoals)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(child: Text(goal.resolvedName ?? goal.label)),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        goal.current == null
                            ? '${goal.targetKg} kg${goal.targetReps == null ? '' : ' × ${goal.targetReps}'}'
                            : '${goal.current!.loadKg} → ${goal.targetKg} kg'
                                  '${goal.targetReps == null ? '' : ' × ${goal.targetReps}'}',
                        textAlign: TextAlign.end,
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ],
                ),
                if (!goal.resolved)
                  Text(
                    tr(context, 'Not in catalog, skipped', '不在動作庫，將略過'),
                    style: muted,
                  ),
                if (goal.note != null) Text(goal.note!, style: muted),
              ],
            ),
          ),
        if (current.targets != null) ...[
          const Divider(),
          Text(
            tr(
              context,
              'New daily targets: ${current.targets!.kcal.round()} kcal · '
                  'P ${current.targets!.protein.round()} · C ${current.targets!.carbs.round()} · '
                  'F ${current.targets!.fat.round()} (replaces current)',
              '新每日目標：${current.targets!.kcal.round()} kcal · '
                  '蛋白質 ${current.targets!.protein.round()} · 碳水 ${current.targets!.carbs.round()} · '
                  '脂肪 ${current.targets!.fat.round()}（取代目前目標）',
            ),
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w600,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
        for (final warning in warnings) ...[
          const SizedBox(height: 6),
          Text(
            warning,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.error,
              height: 1.45,
            ),
          ),
        ],
      ],
    );
  }
}
