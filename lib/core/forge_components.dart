import 'package:material_ui/material_ui.dart';

String tr(BuildContext context, String en, String zh) =>
    Localizations.localeOf(context).languageCode == 'zh' ? zh : en;

class ForgePanel extends StatelessWidget {
  const ForgePanel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
  });
  final Widget child;
  final EdgeInsetsGeometry padding;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        gradient: dark
            ? LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  colors.surfaceContainerHigh.withValues(alpha: .55),
                  colors.surface,
                ],
                stops: const [0, .45],
              )
            : null,
        color: dark ? null : colors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: colors.outlineVariant),
        boxShadow: Theme.of(context).brightness == Brightness.light
            ? [
                BoxShadow(
                  color: Colors.black.withValues(alpha: .04),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ]
            : null,
      ),
      child: Material(type: MaterialType.transparency, child: child),
    );
  }
}

class ForgeHeading extends StatelessWidget {
  const ForgeHeading({
    super.key,
    required this.title,
    this.subtitle,
    this.actions = const [],
  });
  final String title;
  final String? subtitle;
  final List<Widget> actions;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: theme.textTheme.headlineMedium),
              if (subtitle != null) ...[
                const SizedBox(height: 4),
                Text(
                  subtitle!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ],
          ),
        ),
        ...actions,
      ],
    );
  }
}

class ForgeSection extends StatelessWidget {
  const ForgeSection({super.key, required this.title, this.action});
  final String title;
  final Widget? action;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10, top: 4),
      child: Row(
        children: [
          Container(
            width: 3,
            height: 18,
            decoration: BoxDecoration(
              color: theme.colorScheme.primary,
              borderRadius: BorderRadius.circular(999),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              title,
              style: theme.textTheme.titleMedium?.copyWith(
                color: theme.colorScheme.onSurface,
                letterSpacing: -0.2,
              ),
            ),
          ),
          ?action,
        ],
      ),
    );
  }
}

class ForgeTrendCard extends StatelessWidget {
  const ForgeTrendCard({
    super.key,
    required this.points,
    required this.unit,
    required this.description,
  });
  final List<(DateTime, double)> points;
  final String unit, description;
  String number(double v) =>
      v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1);
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context),
        c = theme.colorScheme,
        local = MaterialLocalizations.of(context);
    final data = points.where((p) => p.$2.isFinite).toList()
      ..sort((a, b) => a.$1.compareTo(b.$1));
    if (data.isEmpty) {
      return ForgePanel(
        child: Text(
          tr(context, 'No recorded data for this period.', '這段期間尚無紀錄。'),
        ),
      );
    }
    final low = data.map((p) => p.$2).reduce((a, b) => a < b ? a : b),
        high = data.map((p) => p.$2).reduce((a, b) => a > b ? a : b);
    final avg = data.fold<double>(0, (a, b) => a + b.$2) / data.length;
    return ForgePanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${number(data.last.$2)} $unit',
                      style: theme.textTheme.headlineSmall,
                    ),
                    Text(description, style: theme.textTheme.bodySmall),
                  ],
                ),
              ),
              if (data.length > 1)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: c.primary.withValues(alpha: .14),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        data.last.$2 >= data.first.$2
                            ? Icons.trending_up
                            : Icons.trending_down,
                        size: 15,
                        color: c.primary,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        '${data.last.$2 >= data.first.$2 ? '+' : ''}${number(data.last.$2 - data.first.$2)} $unit',
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: c.primary,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              SizedBox(
                width: 54,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(number(high), style: theme.textTheme.bodySmall),
                    const SizedBox(height: 85),
                    Text(number(low), style: theme.textTheme.bodySmall),
                  ],
                ),
              ),
              Expanded(
                child: SizedBox(
                  height: 122,
                  child: CustomPaint(
                    painter: _TrendPainter(data, c.primary, c.outlineVariant),
                  ),
                ),
              ),
            ],
          ),
          Row(
            children: [
              const SizedBox(width: 54),
              Expanded(
                child: Text(
                  local.formatShortDate(data.first.$1.toLocal()),
                  style: theme.textTheme.bodySmall,
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  local.formatShortDate(data.last.$1.toLocal()),
                  textAlign: TextAlign.end,
                  style: theme.textTheme.bodySmall,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            '${tr(context, 'Average', '平均')} ${number(avg)} $unit · ${data.length} ${tr(context, data.length == 1 ? 'record' : 'records', '筆紀錄')}',
            style: theme.textTheme.bodySmall,
          ),
          if (data.length == 1)
            Text(
              tr(context, 'Record more data to see a trend.', '增加紀錄以查看趨勢。'),
              style: theme.textTheme.bodySmall,
            ),
        ],
      ),
    );
  }
}

class _TrendPainter extends CustomPainter {
  _TrendPainter(this.data, this.accent, this.line);
  final List<(DateTime, double)> data;
  final Color accent, line;
  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 8 || size.height <= 8 || data.isEmpty) return;
    final lo = data.map((p) => p.$2).reduce((a, b) => a < b ? a : b),
        hi = data.map((p) => p.$2).reduce((a, b) => a > b ? a : b);
    final start = data.first.$1.millisecondsSinceEpoch,
        end = data.last.$1.millisecondsSinceEpoch;
    final grid = Paint()
      ..color = line
      ..strokeWidth = 1;
    for (var i = 0; i < 4; i++) {
      final y = 4.0 + (size.height - 8) * i / 3;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }
    final points = data
        .map(
          (p) => Offset(
            4.0 +
                (end == start
                        ? 0.5
                        : (p.$1.millisecondsSinceEpoch - start) /
                              (end - start)) *
                    (size.width - 8),
            4.0 +
                (hi == lo ? 0.5 : (hi - p.$2) / (hi - lo)) * (size.height - 8),
          ),
        )
        .toList();
    final paint = Paint()
      ..color = accent
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    final path = Path()..moveTo(points.first.dx, points.first.dy);
    for (final p in points.skip(1)) {
      path.lineTo(p.dx, p.dy);
    }
    if (points.length > 1) {
      final fill = Path.from(path)
        ..lineTo(points.last.dx, size.height)
        ..lineTo(points.first.dx, size.height)
        ..close();
      canvas.drawPath(
        fill,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              accent.withValues(alpha: .22),
              accent.withValues(alpha: 0),
            ],
          ).createShader(Offset.zero & size),
      );
    }
    canvas.drawPath(path, paint);
    canvas.drawCircle(
      points.last,
      5,
      Paint()..color = accent.withValues(alpha: .25),
    );
    canvas.drawCircle(points.last, 3.5, Paint()..color = accent);
  }

  @override
  bool shouldRepaint(covariant _TrendPainter oldDelegate) =>
      oldDelegate.data != data ||
      oldDelegate.accent != accent ||
      oldDelegate.line != line;
}
