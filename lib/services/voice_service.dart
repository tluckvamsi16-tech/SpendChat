import 'package:flutter/foundation.dart';
import 'package:speech_to_text/speech_to_text.dart';

/// Wraps the platform speech recogniser (Android SpeechRecognizer /
/// iOS SFSpeechRecognizer). No third-party or paid AI services involved.
class VoiceService {
  final SpeechToText _stt = SpeechToText();
  bool _available = false;
  bool _initialised = false;

  bool get isListening => _stt.isListening;

  /// Returns false if the device has no recogniser or permission was denied.
  Future<bool> init({void Function(String status)? onStatus, void Function(String error)? onError}) async {
    if (_initialised) return _available;
    try {
      _available = await _stt.initialize(
        onStatus: (s) => onStatus?.call(s),
        onError: (e) => onError?.call(e.errorMsg),
      );
    } catch (e) {
      debugPrint('Speech init failed: $e');
      _available = false;
    }
    _initialised = _available;
    return _available;
  }

  /// Starts listening. [onResult] receives partial and final transcripts.
  Future<void> start({
    required void Function(String words, bool isFinal) onResult,
    bool preferOffline = false,
    String? localeId,
  }) async {
    if (!_available) return;
    await _stt.listen(
      onResult: (r) => onResult(r.recognizedWords, r.finalResult),
      listenFor: const Duration(seconds: 20),
      pauseFor: const Duration(seconds: 3),
      localeId: localeId,
      listenOptions: SpeechListenOptions(
        partialResults: true,
        cancelOnError: true,
        onDevice: preferOffline,
        listenMode: ListenMode.confirmation,
      ),
    );
  }

  Future<void> stop() => _stt.stop();
  Future<void> cancel() => _stt.cancel();
}
