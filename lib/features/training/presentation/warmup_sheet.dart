import 'package:material_ui/material_ui.dart';

import '../../../core/forge_components.dart';
import '../application/warmup_plan.dart';

Future<List<WarmupLoad>?> showWarmupPlanner(
  BuildContext context, {
  required String exerciseName,
  required double? workingKg,
  required double minimumKg,
  required double incrementKg,
}) => showModalBottomSheet<List<WarmupLoad>>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  builder: (_) => _WarmupSheet(
    exerciseName: exerciseName,
    workingKg: workingKg,
    minimumKg: minimumKg,
    incrementKg: incrementKg,
  ),
);

class _WarmupSheet extends StatefulWidget {
  const _WarmupSheet({
    required this.exerciseName,
    required this.workingKg,
    required this.minimumKg,
    required this.incrementKg,
  });
  final String exerciseName;
  final double? workingKg;
  final double minimumKg, incrementKg;
  @override
  State<_WarmupSheet> createState() => _WarmupSheetState();
}

class _WarmupSheetState extends State<_WarmupSheet> {
  late final TextEditingController weight = TextEditingController(
    text: widget.workingKg?.toString() ?? '',
  );
  late final TextEditingController increment = TextEditingController(
    text: widget.incrementKg.toString(),
  );
  late final TextEditingController minimum = TextEditingController(
    text: widget.minimumKg.toString(),
  );
  final custom = TextEditingController(text: '25 x 10\n50 x 6\n75 x 3');
  String profile = 'Standard';
  @override
  void dispose() {
    weight.dispose();
    increment.dispose();
    minimum.dispose();
    custom.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    List<WarmupLoad> rows = [];
    String? error;
    try {
      rows = calculateWarmup(
        workingKg: double.parse(weight.text),
        incrementKg: double.parse(increment.text),
        minimumKg: double.parse(minimum.text),
        steps: profile == 'Custom'
            ? parseWarmupSteps(custom.text)
            : warmupProfiles[profile]!,
      );
    } catch (_) {
      error = tr(
        context,
        'Enter valid weights and ascending percentages (1–99%).',
        '請輸入有效重量及遞增百分比（1–99%）。',
      );
    }
    final inset = MediaQuery.viewInsetsOf(context).bottom;
    Widget field(TextEditingController c, String label) => TextField(
      controller: c,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      decoration: InputDecoration(labelText: label),
      onChanged: (_) => setState(() {}),
    );
    return Padding(
      padding: EdgeInsets.only(bottom: inset),
      child: SafeArea(
        top: false,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: (MediaQuery.sizeOf(context).height - inset) * .92,
          ),
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                tr(context, 'Warm-up sets', '暖身組'),
                style: theme.textTheme.headlineSmall,
              ),
              const SizedBox(height: 4),
              Text(widget.exerciseName, style: theme.textTheme.bodyMedium),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: field(
                      weight,
                      tr(context, 'Working weight (kg)', '正式組重量 (kg)'),
                    ),
                  ),
                  for (final step in const [-2.5, 2.5])
                    IconButton(
                      tooltip: step < 0 ? '−2.5 kg' : '+2.5 kg',
                      icon: Icon(step < 0 ? Icons.remove : Icons.add),
                      onPressed: () {
                        final current = double.tryParse(weight.text.trim());
                        final next = ((current ?? 0) + step).clamp(0, 1000000);
                        setState(
                          () => weight.text = next == next.roundToDouble()
                              ? next.toInt().toString()
                              : '$next',
                        );
                      },
                    ),
                ],
              ),
              const SizedBox(height: 12),
              LayoutBuilder(
                builder: (_, b) => b.maxWidth < 310
                    ? Column(
                        children: [
                          field(
                            minimum,
                            tr(context, 'Minimum (kg)', '最低重量 (kg)'),
                          ),
                          const SizedBox(height: 12),
                          field(
                            increment,
                            tr(context, 'Increment (kg)', '重量增量 (kg)'),
                          ),
                        ],
                      )
                    : Row(
                        children: [
                          Expanded(
                            child: field(
                              minimum,
                              tr(context, 'Minimum (kg)', '最低重量 (kg)'),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: field(
                              increment,
                              tr(context, 'Increment (kg)', '重量增量 (kg)'),
                            ),
                          ),
                        ],
                      ),
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final p in [...warmupProfiles.keys, 'Custom'])
                    ChoiceChip(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 11,
                      ),
                      label: Text(switch (p) {
                        'Quick' => tr(context, 'Quick', '快速'),
                        'Standard' => tr(context, 'Standard', '標準'),
                        'Heavy ramp' => tr(context, 'Heavy ramp', '大重量'),
                        'HIT' => tr(context, 'HIT', '高強度'),
                        _ => tr(context, 'Custom', '自訂'),
                      }),
                      selected: profile == p,
                      onSelected: (_) => setState(() => profile = p),
                    ),
                ],
              ),
              if (profile == 'Custom') ...[
                const SizedBox(height: 8),
                TextField(
                  controller: custom,
                  maxLines: 4,
                  decoration: InputDecoration(
                    labelText: tr(
                      context,
                      'Percent x reps (one per line)',
                      '百分比 x 次數（每行一組）',
                    ),
                  ),
                  onChanged: (_) => setState(() {}),
                ),
              ],
              const SizedBox(height: 12),
              if (error != null)
                Text(error, style: TextStyle(color: colors.error)),
              if (error == null && rows.isEmpty)
                Text(
                  tr(
                    context,
                    'No distinct warm-up loads below working weight.',
                    '沒有低於正式組的可用暖身重量。',
                  ),
                ),
              for (final (i, r) in rows.indexed)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Text(
                    'W${i + 1}',
                    style: const TextStyle(
                      color: Color(0xFFFBBF24),
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  title: Text(
                    '${r.kg} kg × ${r.reps}',
                    style: const TextStyle(
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                  trailing: Text(
                    '${r.percent}%',
                    style: const TextStyle(
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              Text(
                tr(
                  context,
                  'Percentages are of working weight. Keep warm-ups easy.',
                  '百分比以正式組重量為基準，暖身保持輕鬆。',
                ),
                style: theme.textTheme.bodySmall,
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: error != null || rows.isEmpty
                      ? null
                      : () => Navigator.pop(context, rows),
                  child: Text(
                    '${tr(context, 'Insert', '插入')} ${rows.length} ${tr(context, 'warm-up sets', '組暖身')}',
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
