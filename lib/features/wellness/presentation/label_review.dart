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
  bool enhance = true, running = false, failed = false;
  double progress = 0;
  @override
  void dispose() {
    cancelVision();
    super.dispose();
  }

  Future<void> read() async {
    setState(() {
      running = true;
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
          padding: const EdgeInsets.all(16),
          children: [
            Center(
              child: Stack(
                children: [
                  RotatedBox(
                    quarterTurns: turns,
                    child: Image.memory(
                      widget.image,
                      width: 320,
                      fit: BoxFit.contain,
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
            if (running) ...[
              LinearProgressIndicator(value: progress > 0 ? progress : null),
              Text(t('Reading on device…', '正在裝置上辨識…')),
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(t('Cancel', '取消')),
              ),
            ] else ...[
              TextButton.icon(
                icon: const Icon(Icons.crop_free),
                label: Text(t('Auto crop', '自動框選')),
                onPressed: () async {
                  setState(() => running = true);
                  try {
                    final bounds = await compute(findPrint, widget.image);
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
                    if (mounted) setState(() => running = false);
                  }
                },
              ),
              Text(t('Left / right', '左右裁切')),
              RangeSlider(
                values: x,
                onChanged: (v) {
                  if (v.end - v.start > .06) setState(() => x = v);
                },
              ),
              Text(t('Top / bottom', '上下裁切')),
              RangeSlider(
                values: y,
                onChanged: (v) {
                  if (v.end - v.start > .06) setState(() => y = v);
                },
              ),
              SwitchListTile(
                title: Text(t('Improve contrast', '增強亮度與對比')),
                value: enhance,
                onChanged: (v) => setState(() => enhance = v),
              ),
              Wrap(
                children: [
                  TextButton.icon(
                    icon: const Icon(Icons.rotate_right),
                    onPressed: () => setState(() {
                      turns++;
                      x = y = const RangeValues(0, 1);
                    }),
                    label: Text(t('Rotate', '旋轉')),
                  ),
                  FilledButton(
                    onPressed: read,
                    child: Text(t('Read label', '開始辨識')),
                  ),
                ],
              ),
              if (failed)
                Text(
                  t(
                    'OCR unavailable. Retry or enter values manually.',
                    '辨識失敗，請重試或手動輸入。',
                  ),
                ),
              TextButton(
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

class _CropFrame extends CustomPainter {
  _CropFrame(this.x, this.y, this.color);
  final RangeValues x, y;
  final Color color;
  @override
  void paint(Canvas c, Size s) {
    c.drawRect(
      Rect.fromLTRB(
        x.start * s.width,
        y.start * s.height,
        x.end * s.width,
        y.end * s.height,
      ),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = color,
    );
  }

  @override
  bool shouldRepaint(_CropFrame old) =>
      old.x != x || old.y != y || old.color != color;
}
