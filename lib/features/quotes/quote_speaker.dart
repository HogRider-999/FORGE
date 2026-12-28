import 'package:flutter_tts/flutter_tts.dart';

/// Reads a quote aloud. Injectable so widget tests can record calls
/// instead of touching the platform speech engine.
abstract interface class QuoteSpeaker {
  Future<void> speak(String text);
}

/// System text-to-speech in English, pitched a little lower and slower
/// than default for a firmer delivery. This is the device voice — it is
/// not Greg Plitt's voice and not Miku's.
class SystemQuoteSpeaker implements QuoteSpeaker {
  SystemQuoteSpeaker({FlutterTts? tts}) : _tts = tts ?? FlutterTts();

  final FlutterTts _tts;
  bool _configured = false;

  Future<void> _configure() async {
    if (_configured) return;
    _configured = true;
    await _tts.setLanguage('en-US');
    await _tts.setPitch(0.75);
    await _tts.setSpeechRate(0.45);
    await _tts.setVolume(1);
  }

  @override
  Future<void> speak(String text) async {
    try {
      await _configure();
      await _tts.stop();
      await _tts.speak(text);
    } catch (_) {
      // No speech engine (or it refused): the quote is still on screen.
    }
  }
}

/// Shared instance so the Today card and rest timer don't stack voices.
final QuoteSpeaker sharedQuoteSpeaker = SystemQuoteSpeaker();
