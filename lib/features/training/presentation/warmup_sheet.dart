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
            maxHeight: MediaQuery.sizeOf(context).height * .83,
          ),
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                tr(context, 'Warm-up generator', '暖身組生成器'),
                style: theme.textTheme.headlineSmall,
              ),
              const SizedBox(height: 4),
              Text(widget.exerciseName, style: theme.textTheme.bodyMedium),
              const SizedBox(height: 16),
              field(weight, tr(context, 'Working weight (kg)', '正式組重量 (kg)')),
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
              const SizedBox(height: 8),
              Text(
                tr(
                  context,
                  'Set the actual empty-bar / machine minimum and available increment.',
                  '請設定器材的空槓／最低重量及可用重量增量。',
                ),
                style: theme.textTheme.bodySmall,
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  for (final p in [...warmupProfiles.keys, 'Custom'])
                    ChoiceChip(
                      label: Text(p),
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
                  title: Text('${r.kg} kg × ${r.reps}'),
                  trailing: Text('${r.percent}%'),
                ),
              Text(
                tr(
                  context,
                  'Percentages refer to working weight, not 1RM. Rounded loads may differ. Keep warm-ups easy; use the 95% step only if needed, and reduce reps for very heavy working sets.',
                  '百分比以正式組重量為基準，並非 1RM；取整後可能不同。暖身應遠離力竭，95% 組僅在需要時使用，低次數大重量正式組應降低暖身次數。',
                ),
                style: theme.textTheme.bodySmall,
              ),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: error != null || rows.isEmpty
                    ? null
                    : () => Navigator.pop(context, rows),
                child: Text(
                  '${tr(context, 'Insert', '插入')} ${rows.length} ${tr(context, 'warm-up sets', '組暖身')}',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
