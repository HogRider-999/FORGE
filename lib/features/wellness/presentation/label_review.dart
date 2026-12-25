part of 'nutrition_page.dart';

class _LabelCrop extends StatefulWidget {
  const _LabelCrop(this.image);
  final Uint8List image;
  @override
  State<_LabelCrop> createState() => _LabelCropState();
}

class _LabelCropState extends State<_LabelCrop> {
  int turns = 0;
  RangeValues x = const RangeValues(0, 1), y = const RangeValues(0, 1);
  bool enhance = true, running = false, failed = false, cropping = false;
  double progress = 0;
  @override
  void dispose() {
    cancelVision();
    super.dispose();
  }

  Future<void> read() async {
    setState(() {
      running = true;
      failed = false;
      progress = 0;
    });
    try {
      final bytes = await compute(prepareLabel, (
        bytes: widget.image,
        turns: turns,
        top: y.start,
        bottom: y.end,
        left: x.start,
        right: x.end,
        enhance: enhance,
      ));
      if (!mounted) return;
      final lines = await recognize(bytes, (v) {
        if (mounted) setState(() => progress = v);
      }).timeout(const Duration(seconds: 90));
      if (mounted) Navigator.pop(context, LabelScanResult(widget.image, lines));
    } catch (_) {
      cancelVision();
      if (mounted) {
        setState(() {
          running = false;
          failed = true;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    String t(String en, String zh) => tr(context, en, zh);
    return Scaffold(
      appBar: AppBar(title: Text(t('Frame nutrition facts', '框選營養標示'))),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            Text(
              t(
                'Frame only the nutrition table — tighter reads better.',
                '只框住營養標示表，框得越準辨識越好。',
              ),
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            Center(
              child: LayoutBuilder(
                builder: (context, box) => Stack(
                  children: [
                    RotatedBox(
                      quarterTurns: turns,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(14),
                        child: Image.memory(
                          widget.image,
                          width: box.maxWidth.clamp(0.0, 380.0),
                          fit: BoxFit.contain,
                        ),
                      ),
                    ),
                    Positioned.fill(
                      child: CustomPaint(
                        painter: _CropFrame(
                          x,
                          y,
                          Theme.of(context).colorScheme.primary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            if (running) ...[
              LinearProgressIndicator(
                minHeight: 5,
                value: progress > 0 ? progress : null,
              ),
              const SizedBox(height: 10),
              Semantics(
                liveRegion: true,
                child: Text(t('Reading on device…', '正在裝置上辨識…')),
              ),
              const SizedBox(height: 8),
              OutlinedButton(
                style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
                onPressed: () => Navigator.pop(context),
                child: Text(t('Cancel', '取消')),
              ),
            ] else ...[
              if (failed) ...[
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.errorContainer,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.error_outline,
                        size: 19,
                        color: Theme.of(context).colorScheme.onErrorContainer,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          t(
                            'Couldn’t read that. Tighten the frame and retry, or enter values manually.',
                            '辨識失敗。縮小框選範圍再試，或手動輸入。',
                          ),
                          style: TextStyle(
                            color: Theme.of(context)
                                .colorScheme
                                .onErrorContainer,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
              ],
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 48),
                      ),
                      icon: cropping
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.crop_free, size: 18),
                      label: Text(t('Auto crop', '自動框選')),
                      onPressed: cropping
                          ? null
                          : () async {
                              setState(() => cropping = true);
                              try {
                                final bounds = await compute(
                                  findPrint,
                                  widget.image,
                                );
                                if (mounted) {
                                  setState(() {
                                    turns = 0;
                                    x = RangeValues(bounds.left, bounds.right);
                                    y = RangeValues(bounds.top, bounds.bottom);
                                  });
                                }
                              } catch (_) {
                                if (mounted) setState(() => failed = true);
                              } finally {
                                if (mounted) {
                                  setState(() => cropping = false);
                                }
                              }
                            },
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 48),
                      ),
                      icon: const Icon(Icons.rotate_right, size: 18),
                      onPressed: () => setState(() {
                        turns++;
                        x = y = const RangeValues(0, 1);
                      }),
                      label: Text(t('Rotate', '旋轉')),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              _cropSlider(
                context,
                t('Left / right', '左右裁切'),
                x,
                (v) => setState(() => x = v),
              ),
              _cropSlider(
                context,
                t('Top / bottom', '上下裁切'),
                y,
                (v) => setState(() => y = v),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                minTileHeight: 52,
                title: Text(t('Improve contrast', '增強亮度與對比')),
                value: enhance,
                onChanged: (v) => setState(() => enhance = v),
              ),
              const SizedBox(height: 8),
              FilledButton.icon(
                style: FilledButton.styleFrom(minimumSize: const Size(0, 54)),
                onPressed: read,
                icon: const Icon(Icons.document_scanner_outlined),
                label: Text(t('Read label', '開始辨識')),
              ),
              TextButton(
                style: TextButton.styleFrom(minimumSize: const Size(0, 48)),
                onPressed: () =>
                    Navigator.pop(context, LabelScanResult(widget.image, [])),
                child: Text(t('Enter manually', '手動輸入')),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

Widget _cropSlider(
  BuildContext context,
  String label,
  RangeValues values,
  ValueChanged<RangeValues> onChanged,
) {
  final pct = '${(values.start * 100).round()}–${(values.end * 100).round()}%';
  return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        children: [
          Expanded(
            child: Text(label, style: Theme.of(context).textTheme.bodySmall),
          ),
          Text(
            pct,
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
          ),
        ],
      ),
      Semantics(
        label: label,
        value: pct,
        child: RangeSlider(
          values: values,
          onChanged: (v) {
            if (v.end - v.start > .06) onChanged(v);
          },
        ),
      ),
    ],
  );
}

class _CropFrame extends CustomPainter {
  _CropFrame(this.x, this.y, this.color);
  final RangeValues x, y;
  final Color color;
  @override
  void paint(Canvas c, Size s) {
    final rect = Rect.fromLTRB(
      x.start * s.width,
      y.start * s.height,
      x.end * s.width,
      y.end * s.height,
    );
    // Dim everything outside the frame so the kept area reads at a glance.
    final scrim = Paint()..color = const Color(0x8c000000);
    c
      ..drawRect(Rect.fromLTRB(0, 0, s.width, rect.top), scrim)
      ..drawRect(Rect.fromLTRB(0, rect.bottom, s.width, s.height), scrim)
      ..drawRect(Rect.fromLTRB(0, rect.top, rect.left, rect.bottom), scrim)
      ..drawRect(
        Rect.fromLTRB(rect.right, rect.top, s.width, rect.bottom),
        scrim,
      )
      ..drawRect(
        rect,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5
          ..color = color,
      );
    // Corner handles.
    final handle = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round
      ..color = color;
    const len = 18.0;
    for (final (cx, cy, dx, dy) in [
      (rect.left, rect.top, 1.0, 1.0),
      (rect.right, rect.top, -1.0, 1.0),
      (rect.left, rect.bottom, 1.0, -1.0),
      (rect.right, rect.bottom, -1.0, -1.0),
    ]) {
      c
        ..drawLine(Offset(cx, cy), Offset(cx + len * dx, cy), handle)
        ..drawLine(Offset(cx, cy), Offset(cx, cy + len * dy), handle);
    }
  }

  @override
  bool shouldRepaint(_CropFrame old) =>
      old.x != x || old.y != y || old.color != color;
}
