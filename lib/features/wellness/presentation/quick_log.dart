part of 'nutrition_page.dart';

/// Foods from the user's own history/favorites that can close a
/// protein gap: at least 8 g protein a serving (below that it is not
/// a real step toward the goal), biggest protein first, at most
/// three. Nothing is invented — every pick is a serving the user has
/// actually logged or starred, at the portion they used.
List<FoodEntry> proteinGapSuggestions(List<FoodEntry> pool, double gap) {
  if (gap <= 0) return const [];
  final seen = <String>{};
  final picks = [
    for (final f in pool)
      if (f.protein >= 8 && seen.add(f.name.trim().toLowerCase())) f,
  ]..sort((a, b) => b.protein.compareTo(a.protein));
  return picks.take(3).toList();
}

extension _QuickLog on _NutritionPageState {
  void undoEntry(FoodEntry food) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          persist: false,
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 4),
          content: Row(
            children: [
              Expanded(
                child: Text(
                  '${t('Logged', '記好了')} · +${_n(food.kcal)} kcal',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              TextButton(
                style: TextButton.styleFrom(
                  minimumSize: const Size(0, 44),
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  visualDensity: VisualDensity.compact,
                  foregroundColor: const Color(0xffa3e635),
                ),
                onPressed: () {
                  ScaffoldMessenger.of(context).hideCurrentSnackBar();
                  logFoodSheet(food.meal);
                },
                child: Text(t('More', '再記')),
              ),
            ],
          ),
          action: SnackBarAction(
            label: t('Undo', '復原'),
            onPressed: () {
              if (mounted) _save(() => repo.deleteFood(food.id));
            },
          ),
        ),
      );
  }

  FoodEntry portion(ForgeFood f, double amount, String meal) {
    final n = f.nutrientsForGrams(amount);
    return FoodEntry(
      id: const Uuid().v4(),
      name: '${f.name} · ${_n(amount)} ${f.unit}',
      day: day,
      meal: meal,
      kcal: n['kcal']!,
      protein: n['protein']!,
      carbs: n['carbs']!,
      fat: n['fat']!,
    );
  }

  /// The one way in: four big plain-language choices. Everything
  /// advanced (label photo, recipe, templates, smart text…) lives
  /// one level down under "More ways" so the first screen never
  /// asks a new user to decode jargon.
  Future<void> logFoodSheet([String? meal]) async {
    final target = meal ?? autoMeal;
    final choice = await panel<int>(
      t('Log food', '記錄食物'),
      (c, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '${_mealLabel(c, target)} · '
            '${t('pick whichever is easiest', '選最方便的方式就好')}',
            style: Theme.of(c).textTheme.bodyMedium
                ?.copyWith(color: Theme.of(c).colorScheme.onSurfaceVariant),
          ),
          const SizedBox(height: 14),
          for (final option in [
            (
              Icons.qr_code_scanner,
              t('Scan the barcode', '掃條碼'),
              t('Packaged food — point and done', '有包裝的食物，掃一下就好'),
              0,
            ),
            (
              Icons.search,
              t('Search by name', '搜尋食物'),
              t('Type a name, like chicken or 豆漿', '打名字找，例如雞胸肉、豆漿'),
              1,
            ),
            (
              Icons.history,
              t('Ate it before', '最近吃過'),
              t('One tap to log it again', '點一下就再記一次'),
              2,
            ),
            (
              Icons.edit_outlined,
              t('Type it myself', '自己輸入'),
              t('Just a name and calories is enough', '填名字和熱量就好'),
              3,
            ),
          ])
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Material(
                color: Theme.of(c).colorScheme.surfaceContainerHigh,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                  side: BorderSide(
                    color: Theme.of(c).colorScheme.outlineVariant,
                  ),
                ),
                clipBehavior: Clip.antiAlias,
                child: ListTile(
                  minTileHeight: 68,
                  leading: Icon(
                    option.$1,
                    size: 26,
                    color: Theme.of(c).colorScheme.primary,
                  ),
                  title: Text(
                    option.$2,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  subtitle: Text(option.$3),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.pop(c, option.$4),
                ),
              ),
            ),
          TextButton(
            style: TextButton.styleFrom(minimumSize: const Size(0, 48)),
            onPressed: () => Navigator.pop(c, 4),
            child: Text(t('More ways…', '更多方式…')),
          ),
        ],
      ),
    );
    if (!mounted || choice == null) return;
    switch (choice) {
      case 0:
        await add(1, target);
      case 1:
        await add(0, target);
      case 2:
        await _recent();
      case 3:
        await _edit();
      case 4:
        await moreWaysSheet(target);
    }
  }

  /// Secondary paths, kept out of the way: label photo, copy
  /// yesterday, saved meals, recipe, smart text, favorites.
  Future<void> moreWaysSheet(String meal) async {
    final choice = await menu(t('More ways', '更多方式'), [
      if (canScan) t('Photo of the nutrition label', '拍營養標示'),
      t('Copy yesterday', '複製昨天吃的'),
      t('Saved meals', '我存好的餐'),
      t('Favorites', '收藏的食物'),
      t('Build a recipe', '自己組合一道菜'),
      t('Type several foods at once', '一次打好幾樣'),
      t('Copy another day', '複製其他天的'),
    ]);
    if (!mounted || choice == null) return;
    var i = choice;
    if (canScan) {
      if (i == 0) return add(2, meal);
      i--;
    }
    switch (i) {
      case 0:
        await _copyYesterday();
      case 1:
        await guard(_mealTemplates);
      case 2:
        await guard(() async {
          final db = await openCatalog();
          if (!mounted) return;
          final f = await pick(db, favoritesOnly: true, quickAddMeal: meal);
          if (mounted && f != null) await logFood(f, meal);
        });
      case 3:
        await add(3, meal);
      case 4:
        await guard(() => smart());
      case 5:
        await _copyDay();
    }
  }

  Future<void> smart({Uint8List? photo}) async {
    String text = '';
    final input = await panel<String>(
      t('Smart input', '智慧輸入'),
      (c, update) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (photo != null) ...[
            ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: SizedBox(
                height: 160,
                child: InteractiveViewer(child: Image.memory(photo)),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              t(
                'Photo is just a reference — type the foods and amounts.',
                '照片僅供對照，請輸入食物與份量。',
              ),
              style: Theme.of(c).textTheme.bodySmall,
            ),
            const SizedBox(height: 10),
          ],
          TextField(
            autofocus: true,
            maxLines: 3,
            textInputAction: TextInputAction.newline,
            onChanged: (v) => update(() => text = v),
            decoration: InputDecoration(
              hintText: t('Rice 200g, chicken breast 150g', '豆漿 2 瓶 + 飯糰 1 個'),
              helperText: t(
                'Typing or keyboard dictation both work.',
                '可打字，也可用鍵盤麥克風聽寫。',
              ),
            ),
          ),
          const SizedBox(height: 14),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(0, 52)),
            onPressed: text.trim().isEmpty
                ? null
                : () => Navigator.pop(c, text),
            child: Text(t('Review', '核對清單')),
          ),
        ],
      ),
    );
    if (!mounted || input == null) return;
    final db = await openCatalog();
    if (!mounted) return;
    final all = db.all();
    final phrases = FoodPhrase.parse(input);
    if (phrases.isEmpty) return;
    final foods = <ForgeFood?>[
      for (final q in phrases)
        q.candidates(all).where((f) => f.hasCore).firstOrNull,
    ];
    final amounts = [
      for (final (i, q) in phrases.indexed)
        foods[i] == null
            ? ''
            // No amount typed: prefill the remembered portion so
            // Add all works without typing grams.
            : (q.amount(foods[i]!) ?? db.library.amount(foods[i]!)).toString(),
    ];
    var meal = autoMeal;
    final ok = await panel<bool>(
      t('Confirm foods and portions', '確認食品與份量'),
      (c, update) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final m in WellnessRepository.meals)
                ChoiceChip(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 8,
                  ),
                  label: Text(_mealLabel(c, m)),
                  selected: meal == m,
                  onSelected: (_) => update(() => meal = m),
                ),
            ],
          ),
          const SizedBox(height: 8),
          for (final (i, q) in phrases.indexed) ...[
            Text(
              '${q.name} ${q.quantity ?? ""} ${q.unit}',
              style: Theme.of(c).textTheme.titleMedium,
            ),
            ListTile(
              minTileHeight: 52,
              contentPadding: EdgeInsets.zero,
              title: Text(
                foods[i]?.name ?? t('Choose or create food', '選擇或建立食品'),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: const Icon(Icons.search),
              onTap: () async {
                final chosen = await pick(db, initialQuery: q.name);
                if (c.mounted && chosen != null) {
                  update(() {
                    foods[i] = chosen;
                    amounts[i] = (q.amount(chosen) ?? db.library.amount(chosen))
                        .toString();
                  });
                }
              },
            ),
            if (foods[i] != null)
              field(
                '${t('Confirm amount', '確認份量')} (${foods[i]!.unit})',
                amounts[i],
                (v) => update(() => amounts[i] = v),
                key: ValueKey('$i-${foods[i]!.dedupeKey}'),
              ),
            if (foods[i] != null && valid(amounts[i]) != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Text(
                  '${_n(foods[i]!.kcal100g! * valid(amounts[i])! / 100)} kcal'
                  ' · P ${_n((foods[i]!.protein100g ?? 0) * valid(amounts[i])! / 100)} g',
                  style: Theme.of(c).textTheme.bodyMedium?.copyWith(
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
          ],
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(0, 52)),
            onPressed:
                foods.contains(null) || amounts.any((v) => (valid(v) ?? 0) <= 0)
                ? null
                : () => Navigator.pop(c, true),
            child: Text(t('Add all', '全部加入')),
          ),
        ],
      ),
    );
    if (!mounted || ok != true) return;
    final entries = [
      for (final (i, food) in foods.indexed)
        portion(food!, valid(amounts[i])!, meal),
    ];
    _save(() {
      for (final (i, food) in foods.indexed) {
        db.save(food!, portion: valid(amounts[i]));
      }
      repo.applyMealTemplate(
        MealTemplate(
          id: const Uuid().v4(),
          name: 'Smart input',
          foods: entries,
        ),
        day,
        meal,
      );
    });
  }

  Future<void> editSaved(MealTemplate template, bool copy) async {
    var name = copy ? '${template.name} (2)' : template.name;
    final entries = [...template.foods];
    final ok = await panel<bool>(
      t('Edit saved meal', '編輯餐點範本'),
      (c, update) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          field(
            t('Name', '名稱'),
            name,
            (v) => update(() => name = v),
            number: false,
          ),
          for (final (i, item) in entries.indexed)
            ListTile(
              minTileHeight: 56,
              contentPadding: EdgeInsets.zero,
              title: Text(
                item.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: Text('${_n(item.kcal)} kcal'),
              trailing: IconButton(
                tooltip: t('Remove', '移除'),
                constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                icon: const Icon(Icons.remove_circle_outline),
                onPressed: () => update(() => entries.removeAt(i)),
              ),
              onTap: () async {
                String ratio = '1';
                var ratioRevision = 0;
                final factor = await panel<double>(
                  item.name,
                  (ctx, set) => Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final m in [0.5, 1.0, 1.5, 2.0])
                            ChoiceChip(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 8,
                              ),
                              label: Text('× $m'),
                              selected: valid(ratio) == m,
                              onSelected: (_) => set(() {
                                ratio = '$m';
                                ratioRevision++;
                              }),
                            ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      field(
                        t('Portion multiplier', '份量倍數'),
                        ratio,
                        (v) => set(() => ratio = v),
                        key: ValueKey('ratio-$ratioRevision'),
                      ),
                      FilledButton(
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(0, 52),
                        ),
                        onPressed: (valid(ratio) ?? 0) <= 0
                            ? null
                            : () => Navigator.pop(ctx, valid(ratio)),
                        child: Text(t('Apply', '套用')),
                      ),
                    ],
                  ),
                );
                if (c.mounted && factor != null) {
                  update(
                    () => entries[i] = FoodEntry(
                      id: item.id,
                      day: item.day,
                      meal: item.meal,
                      name: '${item.name} ×${_n(factor)}',
                      kcal: item.kcal * factor,
                      protein: item.protein * factor,
                      carbs: item.carbs * factor,
                      fat: item.fat * factor,
                    ),
                  );
                }
              },
            ),
          TextButton.icon(
            style: TextButton.styleFrom(minimumSize: const Size(0, 48)),
            onPressed: () async {
              final food = await showDialog<FoodEntry>(
                context: c,
                builder: (_) => _FoodDialog(day: day),
              );
              if (c.mounted && food != null) update(() => entries.add(food));
            },
            icon: const Icon(Icons.add),
            label: Text(t('Add food', '新增食品')),
          ),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(0, 52)),
            onPressed: entries.isEmpty || name.trim().isEmpty
                ? null
                : () => Navigator.pop(c, true),
            child: Text(t('Save', '儲存')),
          ),
        ],
      ),
    );
    if (mounted && ok == true) {
      _save(
        () => repo.saveMealTemplate(
          MealTemplate(
            id: copy ? const Uuid().v4() : template.id,
            name: name.trim(),
            foods: entries,
          ),
        ),
      );
    }
  }

  Widget quick() {
    // 最近記錄過的排最前（同名只留最新一筆），常用食品補在後面。
    final seen = <String>{};
    bool fresh(FoodEntry f) => seen.add(f.name.trim().toLowerCase());
    final history = [
      ...repo.recentFoods(limit: 12).where(fresh).take(5),
      ...repo.frequentFoods().where(fresh),
    ].take(8).toList();
    final library = FoodLibrary.decode(
      widget.database.preference(FoodLibrary.key),
    );
    final favorites = library.items.values
        .map(FoodLibrary.food)
        .where((f) => library.starred(f) && f.hasCore)
        .toList();
    // 收藏跟最近/常用同名的不重複列，排在它們後面。
    final favoriteEntries = [
      for (final f in favorites.take(6))
        if (!history.any(
          (h) => h.name == f.name || h.name.startsWith('${f.name} ·'),
        ))
          portion(f, library.amount(f), autoMeal),
    ];
    final yesterdayCount = repo
        .foods(
          WellnessRepository.dateKey(
            DateTime(date.year, date.month, date.day - 1),
          ),
        )
        .length;
    final dayEmpty = repo.foods(day).isEmpty;
    // Protein still short today: offer the user's own high-protein
    // foods as one-tap top-ups instead of leaving "還差 X g" as a
    // dead number. Only once something is logged (before that the
    // whole target is "missing" and this would just nag), only for
    // today, and only when the gap is worth a serving.
    final goal = repo.targetsForDay(date);
    final proteinGap = goal == null
        ? 0.0
        : goal.protein - repo.totals(day).protein;
    final proteinPicks = isToday && !dayEmpty && proteinGap >= 15
        ? proteinGapSuggestions([...history, ...favoriteEntries], proteinGap)
        : const <FoodEntry>[];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 今天還沒記錄、昨天有東西時，把複製昨天放最顯眼的位置。
        if (dayEmpty && yesterdayCount > 0)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(0, 52),
                alignment: Alignment.centerLeft,
              ),
              onPressed: busy ? null : _copyYesterday,
              icon: const Icon(Icons.content_copy_outlined, size: 18),
              label: Text(
                t(
                  'Copy yesterday ($yesterdayCount '
                      '${yesterdayCount == 1 ? 'entry' : 'entries'})',
                  '複製昨天餐點（$yesterdayCount 筆）',
                ),
              ),
            ),
          ),
        if (proteinPicks.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text(
            t(
              '${_n(proteinGap)} g protein to go',
              '再補 ${_n(proteinGap)} g 蛋白質',
            ),
            style: Theme.of(context).textTheme.titleMedium,
          ),
          Padding(
            padding: const EdgeInsets.only(top: 2, bottom: 8),
            child: Text(
              t('From foods you already eat — tap + to log', '用你常吃的補，點 + 就記好了'),
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          for (final food in proteinPicks)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Material(
                color: Theme.of(context).colorScheme.surface,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                  side: BorderSide(
                    color: Theme.of(context).colorScheme.outlineVariant,
                  ),
                ),
                clipBehavior: Clip.antiAlias,
                child: ListTile(
                  minTileHeight: 56,
                  title: Text(
                    food.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(
                    'P ${_n(food.protein)} g · ${_n(food.kcal)} kcal'
                    '${food.protein >= proteinGap ? t(' · one serving covers it', ' · 一份就補滿') : ''}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  onTap: () => repeatFood(food, true),
                  trailing: IconButton(
                    tooltip: t('Quick add', '快速加入'),
                    constraints: const BoxConstraints(
                      minWidth: 44,
                      minHeight: 44,
                    ),
                    icon: Icon(
                      Icons.add_circle,
                      color: Theme.of(context).colorScheme.primary,
                      size: 26,
                    ),
                    onPressed: () => repeatFood(food, false),
                  ),
                ),
              ),
            ),
        ],
        if (history.isNotEmpty || favoriteEntries.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text(
            t('Ate it before', '最近吃過'),
            style: Theme.of(context).textTheme.titleMedium,
          ),
          // Two tap targets, two meanings — say so once, quietly.
          Padding(
            padding: const EdgeInsets.only(top: 2, bottom: 8),
            child: Text(
              t('Tap + and it is logged', '點 + 就記好了'),
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final food in [...history, ...favoriteEntries])
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: Material(
                      color: Theme.of(context).colorScheme.surface,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                        side: BorderSide(
                          color: Theme.of(context).colorScheme.outlineVariant,
                        ),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: SizedBox(
                        width: (MediaQuery.sizeOf(context).width * .72).clamp(
                          180.0,
                          205.0,
                        ),
                        child: ListTile(
                          minTileHeight: 64,
                          title: Text(
                            food.name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          subtitle: Text(
                            '${_n(food.kcal)} kcal · P ${_n(food.protein)} g · ${_mealLabel(context, repeatMeal(food))}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                          ),
                          onTap: () => repeatFood(food, true),
                          trailing: IconButton(
                            tooltip: t('Quick add', '快速加入'),
                            constraints: const BoxConstraints(
                              minWidth: 44,
                              minHeight: 44,
                            ),
                            icon: Icon(
                              Icons.add_circle,
                              color: Theme.of(context).colorScheme.primary,
                              size: 26,
                            ),
                            onPressed: () => repeatFood(food, false),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Future<void> repeatFood(FoodEntry food, bool edit) async {
    var entry = FoodEntry(
      id: const Uuid().v4(),
      name: food.name,
      meal: repeatMeal(food),
      day: day,
      kcal: food.kcal,
      protein: food.protein,
      carbs: food.carbs,
      fat: food.fat,
    );
    if (edit) {
      final typed = RegExp(r'^(.+) · ([0-9.]+) (g|ml)$').firstMatch(food.name);
      if (typed != null) {
        final library = FoodLibrary.decode(
          widget.database.preference(FoodLibrary.key),
        );
        final candidates = library.items.values
            .map(FoodLibrary.food)
            .where((f) => f.name == typed[1] && f.unit == typed[3] && f.hasCore)
            .toList();
        if (candidates.length == 1) {
          await logFood(candidates.single, repeatMeal(food));
          return;
        }
      }
      final copy = await showDialog<FoodEntry>(
        context: context,
        builder: (_) => _FoodDialog(day: day, existing: entry, isCopy: true),
      );
      if (!mounted || copy == null) return;
      entry = copy;
    }
    if (_save(() => repo.saveFood(entry))) {
      undoEntry(entry);
      // 快速重用手動食物也同步進食品庫（舊紀錄藉此補進庫、
      // 使用次數/最近使用更新）；食品庫來的份量後綴紀錄會自動跳過。
      _syncManualFood(entry);
    }
  }
}
