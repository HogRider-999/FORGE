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

class _ConnectPageState extends State<ConnectPage> {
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

  bool get zh => Localizations.localeOf(context).languageCode == 'zh';

  @override
  void dispose() {
    pasteController.dispose();
    super.dispose();
  }

  Future<void> copyPrompt() async {
    await Clipboard.setData(
      ClipboardData(text: handoff.prompt(template, zh: zh)),
    );
    if (mounted) {
      message(
        tr(
          context,
          'Prompt copied. Paste it into ChatGPT or any AI, then paste the reply below.',
          '已複製 prompt，貼給 ChatGPT 或任何 AI，再把回覆貼到下方。',
        ),
      );
    }
  }

  Future<void> pasteFromClipboard() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    if (!mounted) return;
    final text = data?.text ?? '';
    if (text.trim().isEmpty) {
      message(tr(context, 'Clipboard is empty.', '剪貼簿是空的。'));
      return;
    }
    pasteController.text = text;
    checkPaste();
  }

  void checkPaste() {
    try {
      setState(() {
        preview = handoff.parse(pasteController.text);
        pasteError = null;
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
          'Could not read that reply. Ask the AI for JSON only and try again.',
          '無法讀取這份回覆，請 AI 只回覆 JSON 後再試一次。',
        );
      });
    }
  }

  Future<void> applyPreview() async {
    final current = preview;
    if (current == null) return;
    final approved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr(ctx, 'Apply this reply?', '套用這份回覆？')),
        content: Text(_applySummary(ctx, current)),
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
    if (!mounted || approved != true || preview != current) return;
    try {
      final result = handoff.apply(current);
      setState(() {
        preview = null;
        pasteError = null;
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
      message(e.message(zh: zh));
    } on StateError {
      message(tr(context, 'This reply was already applied.', '這份回覆已經套用過了。'));
    } catch (_) {
      message(tr(context, 'Could not apply the reply.', '無法套用這份回覆。'));
    }
  }

  String _applySummary(BuildContext ctx, AiPreview current) {
    final targetsNote = current.targets == null
        ? ''
        : tr(
            ctx,
            ' Nutrition targets will be replaced with the previewed values.',
            ' 營養目標將換成預覽中的數值。',
          );
    return switch (current.kind) {
          AiPreviewKind.mealPlan => tr(
            ctx,
            'Adds ${current.mealFoodCount} foods to the dates shown. Existing log entries stay.',
            '將 ${current.mealFoodCount} 項食物加入預覽顯示的日期，既有紀錄保留。',
          ),
          AiPreviewKind.program => tr(
            ctx,
            'Creates a new program (${current.resolvedExercises} exercises). Existing programs stay.',
            '將新增一份課表（${current.resolvedExercises} 個動作），既有課表保留。',
          ),
          AiPreviewKind.prGoals => tr(
            ctx,
            'Saves ${current.resolvedGoals} PR goals, replacing goals for the same exercise only.',
            '將儲存 ${current.resolvedGoals} 個 PR 目標，僅取代相同動作的舊目標。',
          ),
        } +
        targetsNote;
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
                'Ask any AI · you review before anything applies',
                '問任何 AI · 套用前先由你審查',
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
            _askAiPanel(context),
            const SizedBox(height: 16),
            _pastePanel(context),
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

  Widget _askAiPanel(BuildContext context) {
    final theme = Theme.of(context);
    final labels = {
      AiTemplate.mealPlan: tr(context, 'Meal plan', '菜單'),
      AiTemplate.program: tr(context, 'Program', '課表'),
      AiTemplate.pr: tr(context, 'PR analysis', 'PR 分析'),
    };
    return ForgePanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            tr(context, 'Ask an AI', '問 AI'),
            style: theme.textTheme.titleMedium,
          ),
          const SizedBox(height: 4),
          Text(
            tr(
              context,
              'Copies a prompt with your targets, phase, recent training and PRs. Paste it into ChatGPT or any AI.',
              '複製含目標、階段、近期訓練與 PR 的 prompt，貼給 ChatGPT 或任何 AI。',
            ),
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              height: 1.45,
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            children: [
              for (final entry in labels.entries)
                ChoiceChip(
                  label: Text(entry.value),
                  selected: template == entry.key,
                  onSelected: (_) => setState(() => template = entry.key),
                ),
            ],
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
            ),
            onPressed: copyPrompt,
            icon: const Icon(Icons.content_copy_outlined),
            label: Text(tr(context, 'Copy prompt', '複製 prompt')),
          ),
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            title: Text(
              tr(context, 'Preview prompt', '預覽 prompt'),
              style: theme.textTheme.bodyMedium,
            ),
            children: [
              SelectableText(
                handoff.prompt(template, zh: zh),
                style: theme.textTheme.bodySmall?.copyWith(height: 1.45),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _pastePanel(BuildContext context) {
    final theme = Theme.of(context);
    final current = preview;
    final goals = handoff.savedPrGoals();
    return ForgePanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            tr(context, 'Paste AI reply', '貼上 AI 回覆'),
            style: theme.textTheme.titleMedium,
          ),
          const SizedBox(height: 4),
          Text(
            tr(
              context,
              'Preview first. Nothing is written until you confirm, and existing data is never deleted.',
              '先預覽，確認後才寫入；既有資料不會被刪除。',
            ),
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              height: 1.45,
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: pasteController,
            minLines: 4,
            maxLines: 8,
            decoration: InputDecoration(
              hintText: '{"schema":"forge.ai.v1", ...}',
              border: const OutlineInputBorder(),
            ),
            onChanged: (_) {
              if (preview != null || pasteError != null) {
                setState(() {
                  preview = null;
                  pasteError = null;
                });
              }
            },
          ),
          if (pasteError != null) ...[
            const SizedBox(height: 8),
            Text(
              pasteError!,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.error,
                height: 1.45,
              ),
            ),
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(52),
                  ),
                  onPressed: pasteFromClipboard,
                  icon: const Icon(Icons.content_paste_outlined),
                  label: Text(tr(context, 'Paste', '貼上')),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(52),
                  ),
                  onPressed: checkPaste,
                  icon: const Icon(Icons.visibility_outlined),
                  label: Text(tr(context, 'Preview', '預覽')),
                ),
              ),
            ],
          ),
          if (current != null) ...[
            const SizedBox(height: 16),
            _previewBody(context, current),
            const SizedBox(height: 12),
            FilledButton(
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
              ),
              onPressed: applyPreview,
              child: Text(tr(context, 'Confirm & apply', '確認套用')),
            ),
            TextButton(
              style: TextButton.styleFrom(
                minimumSize: const Size.fromHeight(44),
              ),
              onPressed: () => setState(() {
                preview = null;
                pasteError = null;
              }),
              child: Text(tr(context, 'Discard preview', '取消預覽')),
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
                    Text(
                      '${goal.targetKg} kg${goal.targetReps == null ? '' : ' × ${goal.targetReps}'}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        fontFeatures: [FontFeature.tabularFigures()],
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
                    Text(
                      '${food.kcal.round()} kcal · P ${food.protein.round()}',
                      style: const TextStyle(
                        fontFeatures: [FontFeature.tabularFigures()],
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
                    Text(
                      goal.current == null
                          ? '${goal.targetKg} kg${goal.targetReps == null ? '' : ' × ${goal.targetReps}'}'
                          : '${goal.current!.loadKg} → ${goal.targetKg} kg'
                                '${goal.targetReps == null ? '' : ' × ${goal.targetReps}'}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        fontFeatures: [FontFeature.tabularFigures()],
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
