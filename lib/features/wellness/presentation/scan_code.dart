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
              icon: const Icon(Icons.flashlight_on),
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
                      child: Text(
                        e.errorCode == MobileScannerErrorCode.permissionDenied
                            ? t(
                                'Camera access denied. Allow it in settings.',
                                '相機權限遭拒，請至設定開啟。',
                              )
                            : t(
                                'Camera unavailable. Check HTTPS or use a photo.',
                                '相機無法使用，請確認 HTTPS 或改用照片。',
                              ),
                      ),
                    ),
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
                            width: done ? 5 : 2,
                            color: Theme.of(context).colorScheme.primary,
                          ),
                        ),
                        child: done
                            ? const Icon(Icons.check_circle, size: 64)
                            : null,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (!kIsWeb)
              Slider(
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
            Text(
              slow
                  ? t(
                      'No match yet. Try more light or type the digits.',
                      '尚未辨識，請改善光線或手動輸入。',
                    )
                  : t('Center the whole barcode', '將完整條碼置於框內'),
            ),
            Wrap(
              children: [
                TextButton(
                  onPressed: () => Navigator.pop(context, 'manual'),
                  child: Text(t('Enter digits', '手動輸入')),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(context, 'photo'),
                  child: Text(t('Gallery', '相簿')),
                ),
                if (slow)
                  TextButton(
                    onPressed: () {
                      run(false);
                      run(true);
                    },
                    child: Text(t('Retry', '重試')),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
