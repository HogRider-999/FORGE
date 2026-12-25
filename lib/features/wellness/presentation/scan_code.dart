part of 'nutrition_page.dart';

class _ScanCode extends StatefulWidget {
  const _ScanCode();
  @override
  State<_ScanCode> createState() => _ScanCodeState();
}

class _ScanCodeState extends State<_ScanCode> with WidgetsBindingObserver {
  final controller = MobileScannerController(
    autoStart: false,
    autoZoom: !kIsWeb,
    formats: const [
      BarcodeFormat.ean8,
      BarcodeFormat.ean13,
      BarcodeFormat.upcA,
      BarcodeFormat.upcE,
    ],
  );
  bool done = false, slow = false;
  Timer? hint;
  double zoom = 0;
  Future<void> queue = Future.value();
  void run(bool start, {bool resume = false}) {
    queue = queue.then((_) async {
      if (!mounted) return;
      try {
        if (start && !done) {
          if (resume && !controller.value.hasCameraPermission) return;
          await controller.start();
        } else {
          await controller.stop();
        }
      } catch (_) {
        if (mounted) setState(() => slow = true);
      }
    });
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (kIsWeb) {
      MobileScannerPlatform.instance.setWebBarcodeReader(
        WebBarcodeReader.zxingJs,
      );
      MobileScannerPlatform.instance.setBarcodeLibraryScriptUrl(
        Uri.base.resolve('vision/zxing.js').toString(),
      );
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) run(true);
    });
    hint = Timer(const Duration(seconds: 7), () {
      if (mounted) setState(() => slow = true);
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) =>
      run(state == AppLifecycleState.resumed, resume: true);
  @override
  void dispose() {
    hint?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    unawaited(queue.whenComplete(controller.dispose));
    super.dispose();
  }

  Future<void> detect(BarcodeCapture capture) async {
    if (done || !mounted || ModalRoute.of(context)?.isCurrent != true) return;
    for (final b in capture.barcodes) {
      final raw = b.rawValue ?? '';
      if (!validBarcode(raw)) continue;
      setState(() => done = true);
      unawaited(HapticFeedback.lightImpact());
      if (!MediaQuery.disableAnimationsOf(context)) {
        await Future<void>.delayed(const Duration(milliseconds: 320));
      }
      if (mounted && ModalRoute.of(context)?.isCurrent == true) {
        Navigator.pop(context, raw);
      }
      return;
    }
  }

  @override
  Widget build(BuildContext context) {
    String t(String a, String b) => tr(context, a, b);
    return Scaffold(
      appBar: AppBar(
        title: Text(t('Scan barcode', '掃描商品條碼')),
        actions: [
          if (!kIsWeb)
            IconButton(
              tooltip: t('Torch', '手電筒'),
              constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
              icon: ValueListenableBuilder(
                valueListenable: controller,
                builder: (_, state, _) => Icon(
                  state.torchState == TorchState.on
                      ? Icons.flashlight_on
                      : Icons.flashlight_off_outlined,
                ),
              ),
              onPressed: () async {
                try {
                  await controller.toggleTorch();
                } catch (_) {
                  if (mounted) setState(() => slow = true);
                }
              },
            ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: Stack(
                alignment: Alignment.center,
                children: [
                  MobileScanner(
                    controller: controller,
                    useAppLifecycleState: false,
                    tapToFocus: !kIsWeb,
                    onDetect: detect,
                    errorBuilder: (c, e) => Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.no_photography_outlined,
                              size: 36,
                              color: Theme.of(c).colorScheme.onSurfaceVariant,
                            ),
                            const SizedBox(height: 12),
                            Text(
                              e.errorCode ==
                                      MobileScannerErrorCode.permissionDenied
                                  ? t(
                                      'Camera access is off. Allow it in system settings, or use a photo / type the digits.',
                                      '相機權限未開啟。請至系統設定允許，或改用相簿／手動輸入。',
                                    )
                                  : t(
                                      'Camera unavailable here. Use a photo or type the digits instead.',
                                      '此處無法使用相機，請改用相簿或手動輸入。',
                                    ),
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 16),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              alignment: WrapAlignment.center,
                              children: [
                                FilledButton.tonalIcon(
                                  style: FilledButton.styleFrom(
                                    minimumSize: const Size(0, 48),
                                  ),
                                  onPressed: () =>
                                      Navigator.pop(context, 'photo'),
                                  icon: const Icon(Icons.photo_outlined),
                                  label: Text(t('Gallery', '相簿')),
                                ),
                                OutlinedButton(
                                  style: OutlinedButton.styleFrom(
                                    minimumSize: const Size(0, 48),
                                  ),
                                  onPressed: () =>
                                      Navigator.pop(context, 'manual'),
                                  child: Text(t('Enter digits', '手動輸入')),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const IgnorePointer(
                    child: CustomPaint(painter: _ScanScrim()),
                  ),
                  IgnorePointer(
                    child: FractionallySizedBox(
                      widthFactor: .83,
                      heightFactor: .38,
                      child: AnimatedContainer(
                        duration: MediaQuery.disableAnimationsOf(context)
                            ? Duration.zero
                            : const Duration(milliseconds: 200),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(
                            width: done ? 5 : 2.5,
                            color: Theme.of(context).colorScheme.primary,
                          ),
                        ),
                        child: done
                            ? Icon(
                                Icons.check_circle,
                                size: 64,
                                color: Theme.of(context).colorScheme.primary,
                              )
                            : null,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (!kIsWeb)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    const Icon(Icons.zoom_out, size: 18),
                    Expanded(
                      child: Semantics(
                        label: t('Zoom', '縮放'),
                        value: '${(zoom * 100).round()}%',
                        child: Slider(
                          value: zoom,
                          onChanged: (v) async {
                            setState(() => zoom = v);
                            try {
                              await controller.setZoomScale(v);
                            } catch (_) {
                              if (mounted) setState(() => slow = true);
                            }
                          },
                        ),
                      ),
                    ),
                    const Icon(Icons.zoom_in, size: 18),
                  ],
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
              child: Semantics(
                liveRegion: true,
                child: Text(
                  done
                      ? t('Got it', '已辨識')
                      : slow
                      ? t(
                          'No match yet — more light, hold steady, or type the digits.',
                          '尚未辨識——改善光線、拿穩一點，或手動輸入。',
                        )
                      : t('Center the whole barcode', '將完整條碼置於框內'),
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.center,
                children: [
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 48),
                    ),
                    onPressed: () => Navigator.pop(context, 'manual'),
                    icon: const Icon(Icons.keyboard_outlined, size: 18),
                    label: Text(t('Enter digits', '手動輸入')),
                  ),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 48),
                    ),
                    onPressed: () => Navigator.pop(context, 'photo'),
                    icon: const Icon(Icons.photo_outlined, size: 18),
                    label: Text(t('Gallery', '相簿')),
                  ),
                  if (slow)
                    FilledButton.tonalIcon(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 48),
                      ),
                      onPressed: () {
                        setState(() => slow = false);
                        run(false);
                        run(true);
                      },
                      icon: const Icon(Icons.refresh, size: 18),
                      label: Text(t('Retry', '重試')),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Dims the camera preview outside the scan frame (same .83 × .38 box).
class _ScanScrim extends CustomPainter {
  const _ScanScrim();
  @override
  void paint(Canvas c, Size s) {
    final frame = Rect.fromCenter(
      center: Offset(s.width / 2, s.height / 2),
      width: s.width * .83,
      height: s.height * .38,
    );
    final path = Path()
      ..addRect(Offset.zero & s)
      ..addRRect(RRect.fromRectAndRadius(frame, const Radius.circular(18)))
      ..fillType = PathFillType.evenOdd;
    c.drawPath(path, Paint()..color = const Color(0x66000000));
  }

  @override
  bool shouldRepaint(_ScanScrim old) => false;
}
