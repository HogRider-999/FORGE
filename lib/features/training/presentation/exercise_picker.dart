import 'package:material_ui/material_ui.dart';

import '../../../core/forge_components.dart';
import '../../../infrastructure/forge_database.dart';
import 'equipment_icon.dart';

Future<List<Exercise>?> pickExercises(
  BuildContext context, {
  required List<Exercise> exercises,
  Set<String> recent = const {},
  bool multiple = true,
  String? destination,
  Map<String, String> previous = const {},
}) => Navigator.of(context).push<List<Exercise>>(
  MaterialPageRoute<List<Exercise>>(
    builder: (_) => ExercisePicker(
      exercises: exercises,
      recent: recent,
      multiple: multiple,
      destination: destination,
      previous: previous,
    ),
  ),
);

class ExercisePicker extends StatefulWidget {
  const ExercisePicker({
    super.key,
    required this.exercises,
    this.recent = const {},
    this.multiple = true,
    this.destination,
    this.previous = const {},
  });
  final List<Exercise> exercises;
  final Set<String> recent;
  final bool multiple;
  final String? destination;

  /// Last recorded result per exercise id, e.g. "60 kg × 8".
  final Map<String, String> previous;

  @override
  State<ExercisePicker> createState() => _ExercisePickerState();
}

class _ExercisePickerState extends State<ExercisePicker> {
  final search = TextEditingController();
  final selected = <String, Exercise>{};
  String? muscle, equipment;
  int scope = 0;
  late final List<Exercise> available = widget.exercises
      .where((e) => !e.archived)
      .toList();
  late final Set<String> builtIn = ExerciseRepository.movements
      .map((m) => m.$1)
      .toSet();
  late final Map<String, int> recentOrder = {
    for (final (index, id) in widget.recent.indexed) id: index,
  };

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  Future<void> filter(bool muscles) async {
    FocusScope.of(context).unfocus();
    final current = muscles ? muscle : equipment;
    final values =
        available
            .map((e) => muscles ? e.muscle : e.equipment)
            .where((s) => s.isNotEmpty)
            .toSet()
            .toList()
          ..sort();
    final choice = await showDialog<String>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: Text(
          muscles ? tr(ctx, 'Muscle group', '肌群') : tr(ctx, 'Equipment', '器材'),
        ),
        children: [
          for (final value in ['', ...values])
            SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, value),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 9),
                child: Row(
                  children: [
                    if (!muscles) ...[
                      EquipmentIcon(value),
                      const SizedBox(width: 16),
                    ],
                    Expanded(
                      child: Text(
                        value.isEmpty
                            ? (muscles
                                  ? tr(ctx, 'All muscles', '所有肌群')
                                  : tr(ctx, 'All equipment', '所有器材'))
                            : gearLabel(context, value),
                      ),
                    ),
                    if ((current ?? '') == value)
                      Icon(
                        Icons.check,
                        color: Theme.of(ctx).colorScheme.primary,
                      ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
    if (!mounted || choice == null) return;
    setState(() {
      if (muscles) {
        muscle = choice.isEmpty ? null : choice;
      } else {
        equipment = choice.isEmpty ? null : choice;
      }
    });
  }

  void _reset() {
    setState(() {
      search.clear();
      muscle = null;
      equipment = null;
      scope = 0;
    });
  }

  void _toggle(Exercise e) {
    if (!widget.multiple) {
      FocusScope.of(context).unfocus();
      Navigator.pop(context, <Exercise>[e]);
      return;
    }
    setState(() {
      if (selected.containsKey(e.id)) {
        selected.remove(e.id);
      } else {
        selected[e.id] = e;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final query = search.text.trim().toLowerCase();
    final matches = available
        .where(
          (e) =>
              (muscle == null || e.muscle == muscle) &&
              (equipment == null || e.equipment == equipment) &&
              (scope == 0 ||
                  (scope == 1 && e.favorite) ||
                  (scope == 2 && widget.recent.contains(e.id)) ||
                  (scope == 3 && !builtIn.contains(e.id))) &&
              ExerciseRepository.matches(e, query),
        )
        .toList();
    int rank(Exercise e) {
      final names = ExerciseRepository.namesFor(e.id);
      if (query.isNotEmpty &&
          (e.name.toLowerCase().startsWith(query) ||
              (names?.$1.toLowerCase().startsWith(query) ?? false) ||
              (names?.$2.startsWith(query) ?? false))) {
        return 0;
      }
      return e.favorite
          ? 1
          : widget.recent.contains(e.id)
          ? 2
          : 3;
    }

    matches.sort((a, b) {
      if (scope == 2 && query.isEmpty) {
        final order = (recentOrder[a.id] ?? 999999).compareTo(
          recentOrder[b.id] ?? 999999,
        );
        if (order != 0) return order;
      }
      final r = rank(a).compareTo(rank(b));
      return r != 0 ? r : a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
    final scopes = [
      tr(context, 'All', '全部'),
      tr(context, 'Favorites', '收藏'),
      tr(context, 'Recent', '近期'),
      tr(context, 'Custom', '自訂'),
    ];
    final filtered =
        query.isNotEmpty || muscle != null || equipment != null || scope != 0;
    // Most-populated muscle groups first, so the chips beginners reach for
    // are visible without scrolling (or opening a dialog at all).
    final muscleCounts = <String, int>{};
    for (final e in available) {
      if (e.muscle.isNotEmpty) {
        muscleCounts.update(e.muscle, (n) => n + 1, ifAbsent: () => 1);
      }
    }
    final muscles = muscleCounts.keys.toList()
      ..sort((a, b) {
        final byCount = muscleCounts[b]!.compareTo(muscleCounts[a]!);
        return byCount != 0 ? byCount : a.compareTo(b);
      });
    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      resizeToAvoidBottomInset: true,
      appBar: AppBar(
        title: Text(
          widget.destination ?? tr(context, 'Add exercises', '新增動作'),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          if (selected.isNotEmpty)
            IconButton(
              tooltip: tr(context, 'Clear selection', '清除已選取動作'),
              icon: const Icon(Icons.close),
              onPressed: () => setState(selected.clear),
            ),
        ],
      ),
      body: SafeArea(
        top: false,
        bottom: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 800),
            child: ListView.builder(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              itemCount: 1 + (matches.isEmpty ? 1 : matches.length),
              itemBuilder: (ctx, index) {
                if (index == 0) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      TextField(
                        controller: search,
                        onChanged: (_) => setState(() {}),
                        textInputAction: TextInputAction.search,
                        onSubmitted: (_) => FocusScope.of(context).unfocus(),
                        decoration: InputDecoration(
                          hintText: tr(context, 'Search exercises', '搜尋動作'),
                          prefixIcon: const Icon(Icons.search),
                          suffixIcon: search.text.isEmpty
                              ? null
                              : IconButton(
                                  tooltip: tr(context, 'Clear search', '清除搜尋'),
                                  icon: const Icon(Icons.close),
                                  onPressed: () => setState(search.clear),
                                ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: ChoiceChip(
                                showCheckmark: false,
                                side: BorderSide.none,
                                backgroundColor: colors.surfaceContainerLow,
                                selectedColor: colors.primary.withValues(
                                  alpha: .16,
                                ),
                                label: Text(tr(context, 'All muscles', '所有肌群')),
                                selected: muscle == null,
                                onSelected: (_) =>
                                    setState(() => muscle = null),
                              ),
                            ),
                            for (final value in muscles)
                              Padding(
                                padding: const EdgeInsets.only(right: 8),
                                child: ChoiceChip(
                                  showCheckmark: false,
                                  side: BorderSide.none,
                                  backgroundColor: colors.surfaceContainerLow,
                                  selectedColor: colors.primary.withValues(
                                    alpha: .16,
                                  ),
                                  label: Text(gearLabel(context, value)),
                                  selected: muscle == value,
                                  onSelected: (on) => setState(
                                    () => muscle = on ? value : null,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        children: [
                          ActionChip(
                            side: BorderSide.none,
                            backgroundColor: colors.surfaceContainerLow,
                            avatar: EquipmentIcon(equipment ?? '', size: 18),
                            label: Text(
                              equipment != null
                                  ? gearLabel(context, equipment!)
                                  : tr(context, 'All equipment', '所有器材'),
                            ),
                            onPressed: () => filter(false),
                          ),
                          if (filtered)
                            TextButton(
                              onPressed: _reset,
                              child: Text(tr(context, 'Reset', '重設')),
                            ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            for (final (i, name) in scopes.indexed)
                              Padding(
                                padding: const EdgeInsets.only(right: 8),
                                child: ChoiceChip(
                                  showCheckmark: false,
                                  side: BorderSide.none,
                                  backgroundColor: colors.surfaceContainerLow,
                                  selectedColor: colors.primary.withValues(
                                    alpha: .16,
                                  ),
                                  label: Text(name),
                                  selected: scope == i,
                                  onSelected: (_) => setState(() => scope = i),
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        '${matches.length} ${tr(context, matches.length == 1 ? 'exercise' : 'exercises', '個動作')} · ${selected.length} ${tr(context, 'selected', '已選取')}',
                        style: theme.textTheme.bodySmall,
                      ),
                      if (selected.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: [
                            for (final e in selected.values.take(3))
                              ActionChip(
                                side: BorderSide.none,
                                backgroundColor: colors.surfaceContainerLow,
                                avatar: const Icon(Icons.close, size: 16),
                                label: Text(
                                  movementLabel(context, e.id, e.name),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                onPressed: () => _toggle(e),
                              ),
                            if (selected.length > 3)
                              TextButton(
                                onPressed: () async {
                                  await showDialog<void>(
                                    context: context,
                                    builder: (dialogContext) => SimpleDialog(
                                      title: Text(
                                        tr(
                                          dialogContext,
                                          'Selected exercises',
                                          '已選動作',
                                        ),
                                      ),
                                      children: [
                                        for (final item in selected.values)
                                          SimpleDialogOption(
                                            child: Row(
                                              children: [
                                                Expanded(
                                                  child: Text(
                                                    movementLabel(
                                                      context,
                                                      item.id,
                                                      item.name,
                                                    ),
                                                  ),
                                                ),
                                                const Icon(Icons.close),
                                              ],
                                            ),
                                            onPressed: () {
                                              Navigator.pop(dialogContext);
                                              if (mounted) _toggle(item);
                                            },
                                          ),
                                      ],
                                    ),
                                  );
                                },
                                child: Text('+${selected.length - 3}'),
                              ),
                          ],
                        ),
                      ],
                      const SizedBox(height: 10),
                    ],
                  );
                }
                if (matches.isEmpty) {
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 24),
                    child: Column(
                      children: [
                        Icon(
                          Icons.search_off,
                          size: 34,
                          color: colors.onSurfaceVariant,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          available.isEmpty
                              ? tr(
                                  context,
                                  'Exercise library is empty. Return to Exercises to add movements.',
                                  '動作庫沒有資料，請返回動作庫新增動作。',
                                )
                              : tr(context, 'No matching exercises', '沒有符合的動作'),
                          textAlign: TextAlign.center,
                        ),
                        if (filtered)
                          TextButton(
                            onPressed: _reset,
                            child: Text(
                              tr(
                                context,
                                'Clear search and filters',
                                '清除搜尋與篩選',
                              ),
                            ),
                          ),
                      ],
                    ),
                  );
                }
                final e = matches[index - 1];
                final checked = selected.containsKey(e.id);
                final prev = widget.previous[e.id];
                final meta = [
                  gearLabel(context, e.muscle),
                  gearLabel(context, e.equipment),
                  if (prev != null) '${tr(context, 'Previous', '上次')}: $prev',
                ].where((s) => s.isNotEmpty).join(' · ');
                // Flat list rows: selection reads from the light tint,
                // lime title and check; hairline divider between rows.
                return Column(
                  children: [
                    AnimatedContainer(
                      duration: MediaQuery.disableAnimationsOf(context)
                          ? Duration.zero
                          : const Duration(milliseconds: 160),
                      curve: Curves.easeOut,
                      decoration: BoxDecoration(
                        color: checked
                            ? colors.primary.withValues(alpha: .08)
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Material(
                        type: MaterialType.transparency,
                        child: ListTile(
                          key: ValueKey(e.id),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 4,
                          ),
                          selected: checked,
                          leading: EquipmentIcon(
                            e.equipment,
                            exerciseId: e.id,
                            favorite: e.favorite,
                          ),
                          title: Text(
                            movementLabel(context, e.id, e.name),
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                              letterSpacing: -0.3,
                              color: checked ? colors.primary : null,
                            ),
                          ),
                          subtitle: meta.isEmpty
                              ? null
                              : Text(meta, style: theme.textTheme.bodySmall),
                          trailing: Icon(
                            checked ? Icons.check : Icons.add,
                            size: 22,
                            color: checked
                                ? colors.primary
                                : colors.onSurfaceVariant,
                          ),
                          onTap: () => _toggle(e),
                        ),
                      ),
                    ),
                    Divider(
                      height: 1,
                      indent: 68,
                      color: colors.outlineVariant.withValues(alpha: .6),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
      bottomNavigationBar: !widget.multiple
          ? null
          : SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(54),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    textStyle: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  onPressed: selected.isEmpty
                      ? null
                      : () {
                          FocusScope.of(context).unfocus();
                          Navigator.pop(
                            context,
                            selected.values.toList(growable: false),
                          );
                        },
                  child: Text(
                    selected.isEmpty
                        ? tr(context, 'Select exercises', '請選擇動作')
                        : '${tr(context, 'Add', '新增')} ${selected.length} ${tr(context, selected.length == 1 ? 'exercise' : 'exercises', '個動作')}',
                  ),
                ),
              ),
            ),
    );
  }
}
