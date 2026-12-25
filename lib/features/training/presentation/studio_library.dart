part of 'training_workspace.dart';

class _StudioLibrary extends StatefulWidget {
  const _StudioLibrary({
    required this.items,
    required this.days,
    required this.changed,
    required this.database,
    required this.manage,
  });
  final List<Exercise> items;
  final List<WorkoutTemplate> days;
  final ForgeDatabase database;
  final VoidCallback changed, manage;
  @override
  State<_StudioLibrary> createState() => _LibraryState();
}

class _LibraryState extends State<_StudioLibrary> {
  String query = '', muscle = '', equipment = '';
  bool starred = false, custom = false;
  final picks = <String, Exercise>{};
  final search = TextEditingController();
  late List<Exercise> visible;
  late List<String> muscles, gear;
  bool restored = false;
  static const filterKey = 'training-library-filter-v1';
  void remember() {
    PageStorage.maybeOf(context)?.writeState(context, (
      query,
      muscle,
      equipment,
      starred,
      custom,
    ), identifier: filterKey);
  }

  String t(String a, String b) => tr(context, a, b);
  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!restored) {
      restored = true;
      final saved = PageStorage.maybeOf(context)
          ?.readState(context, identifier: filterKey);
      if (saved is (String, String, String, bool, bool)) {
        query = saved.$1;
        muscle = saved.$2;
        equipment = saved.$3;
        starred = saved.$4;
        custom = saved.$5;
        search.text = query;
      }
    }
    reload();
  }

  @override
  void didUpdateWidget(_StudioLibrary old) {
    super.didUpdateWidget(old);
    if (widget.items != old.items) {
      reload();
    }
  }

  void reload() {
    muscles =
        widget.items
            .map((x) => x.muscle)
            .where((s) => s.isNotEmpty)
            .toSet()
            .toList()
          ..sort();
    gear =
        widget.items
            .map((x) => x.equipment)
            .where((s) => s.isNotEmpty)
            .toSet()
            .toList()
          ..sort();
    picks.removeWhere((id, _) => !widget.items.any((e) => e.id == id));
    filter();
  }

  void filter() {
    remember();
    visible = widget.items
        .where(
          (e) =>
              (muscle.isEmpty || muscle == e.muscle) &&
              (equipment.isEmpty || equipment == e.equipment) &&
              (!starred || e.favorite) &&
              (!custom || ExerciseRepository.namesFor(e.id) == null) &&
              (query.isEmpty ||
                  ExerciseRepository.matches(e, query) ||
                  gearLabel(context, e.muscle).contains(query) ||
                  gearLabel(context, e.equipment).contains(query)),
        )
        .toList();
  }

  Future<void> add(List<Exercise> items) async {
    FocusScope.of(context).unfocus();
    if (widget.days.isEmpty) {
      widget.manage();
      return;
    }
    final labels = SeedLabels(context, widget.database);
    final d = await showDialog<WorkoutTemplate>(
      context: context,
      builder: (c) => SimpleDialog(
        title: Text(t('Add to training day', '加入訓練日')),
        children: [
          for (final day in widget.days)
            SimpleDialogOption(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
              onPressed: () => Navigator.pop(c, day),
              child: Text(labels.day(day)),
            ),
        ],
      ),
    );
    if (!mounted || d == null) {
      return;
    }
    final result = await showDialog<(String, int, int?, int?)>(
      context: context,
      builder: (c) => TrainingTargetsDialog(
        existing: TemplateExercise(
          id: '',
          exerciseId: items.first.id,
          name: '${labels.day(d)} · ${items.length} ${t("exercises", "個動作")}',
          targetSets: 3,
          archived: false,
        ),
      ),
    );
    if (!mounted || result == null) {
      return;
    }
    try {
      ProgramRepository(widget.database).addExercisesBatch(
        d.id,
        items,
        targetSets: result.$2,
        minReps: result.$3,
        maxReps: result.$4,
      );
      setState(picks.clear);
      widget.changed();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${labels.day(d)} · +${items.length}')),
      );
    } catch (_) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(ForgeStrings.of(context).saveError)),
      );
    }
  }

  Widget menu(bool group) {
    final v = group ? muscle : equipment;
    return PopupMenuButton<String>(
      onSelected: (x) => setState(() {
        if (group) {
          muscle = x;
        } else {
          equipment = x;
        }
        filter();
      }),
      itemBuilder: (_) => [
        for (final item in ['', ...group ? muscles : gear])
          PopupMenuItem(
            value: item,
            child: Row(
              children: [
                if (!group) ExerciseIcon(item, size: 18),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(gearLabel(context, item.isEmpty ? 'All' : item)),
                ),
              ],
            ),
          ),
      ],
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
        child: Text(
          v.isEmpty
              ? group
                    ? t('Muscles ▾', '肌群 ▾')
                    : t('Equipment ▾', '器材 ▾')
              : gearLabel(context, v),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = ForgeStrings.of(context);
    return SliverMainAxisGroup(
      slivers: [
        PinnedHeaderSliver(
          child: Material(
            color: Theme.of(context).scaffoldBackgroundColor,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: search,
                  textInputAction: TextInputAction.search,
                  onSubmitted: (_) => FocusScope.of(context).unfocus(),
                  decoration: InputDecoration(
                    hintText: t('Search exercises', '搜尋動作'),
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: query.isEmpty
                        ? null
                        : IconButton(
                            tooltip: t('Clear search', '清除搜尋'),
                            onPressed: () {
                              search.clear();
                              setState(() {
                                query = '';
                                filter();
                              });
                            },
                            icon: const Icon(Icons.clear),
                          ),
                  ),
                  onChanged: (v) => setState(() {
                    query = v.trim();
                    filter();
                  }),
                ),
                SingleChildScrollView(
                  key: const PageStorageKey('studio-filters'),
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      menu(true),
                      menu(false),
                      FilterChip(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 11,
                        ),
                        label: Text(t('Favorites', '收藏')),
                        selected: starred,
                        onSelected: (v) => setState(() {
                          starred = v;
                          filter();
                        }),
                      ),
                      const SizedBox(width: 8),
                      FilterChip(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 11,
                        ),
                        label: Text(t('Custom', '自訂')),
                        selected: custom,
                        onSelected: (v) => setState(() {
                          custom = v;
                          filter();
                        }),
                      ),
                    ],
                  ),
                ),
                if (picks.isNotEmpty)
                  Row(
                    children: [
                      IconButton(
                        tooltip: t('Clear selection', '清除已選取動作'),
                        onPressed: () => setState(picks.clear),
                        icon: const Icon(Icons.close),
                      ),
                      Expanded(
                        child: FilledButton(
                          onPressed: () => add(picks.values.toList()),
                          child: Text(
                            '${t("Choose day", "選擇訓練日")} · ${picks.length}',
                          ),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ),
        if (visible.isEmpty)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                children: [
                  Text(t('No matches', '沒有符合的動作')),
                  if (query.isNotEmpty ||
                      muscle.isNotEmpty ||
                      equipment.isNotEmpty ||
                      starred ||
                      custom)
                    TextButton(
                      onPressed: () => setState(() {
                        query = '';
                        search.clear();
                        muscle = '';
                        equipment = '';
                        starred = false;
                        custom = false;
                        filter();
                      }),
                      child: Text(t('Clear search & filters', '清除搜尋與篩選')),
                    ),
                ],
              ),
            ),
          ),
        SliverList.builder(
          itemCount: visible.length,
          itemBuilder: (context, i) {
            final e = visible[i], selected = picks.containsKey(e.id);
            void toggle() => setState(() {
              if (selected) {
                picks.remove(e.id);
              } else {
                picks[e.id] = e;
              }
            });
            return ListTile(
              key: ValueKey('library-${e.id}'),
              contentPadding: EdgeInsets.zero,
              selected: selected,
              onTap: toggle,
              leading: ExerciseIcon(
                e.equipment,
                exerciseId: e.id,
                favorite: e.favorite,
                size: 32,
              ),
              title: Text(movementLabel(context, e.id, e.name)),
              subtitle: Text(
                [
                  gearLabel(context, e.muscle),
                  gearLabel(context, e.equipment),
                ].where((x) => x.isNotEmpty).join(' · '),
              ),
              trailing: IconButton(
                tooltip: selected
                    ? t('Remove selection', '取消選取')
                    : picks.isEmpty
                    ? s.addExercise
                    : t('Select', '選取'),
                icon: Icon(
                  selected ? Icons.check_circle : Icons.add_circle_outline,
                ),
                onPressed: picks.isEmpty ? () => add([e]) : toggle,
              ),
            );
          },
        ),
      ],
    );
  }
}
