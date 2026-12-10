import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../services/voice_service.dart';
import '../../providers/core_providers.dart';

/// Bottom sheet that listens once and returns the final transcript.
Future<String?> showVoiceSheet(BuildContext context) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    builder: (_) => const _VoiceSheet(),
  );
}

class _VoiceSheet extends ConsumerStatefulWidget {
  const _VoiceSheet();

  @override
  ConsumerState<_VoiceSheet> createState() => _VoiceSheetState();
}

class _VoiceSheetState extends ConsumerState<_VoiceSheet> {
  String _words = '';
  String? _error;
  bool _listening = false;
  bool _done = false;

  /// Cached so dispose() never touches `ref` (not allowed after unmount).
  late final VoiceService _voice;

  @override
  void initState() {
    super.initState();
    _voice = ref.read(voiceServiceProvider);
    WidgetsBinding.instance.addPostFrameCallback((_) => _start());
  }

  Future<void> _start() async {
    final voice = _voice;
    final ok = await voice.init(
      onStatus: (s) {
        if (!mounted) return;
        if (s == 'done' || s == 'notListening') {
          setState(() => _listening = false);
          if (_words.trim().isNotEmpty && !_done) _finish();
        }
      },
      onError: (e) {
        if (mounted) setState(() => _error = _describe(e));
      },
    );
    if (!mounted) return;
    if (!ok) {
      setState(() => _error = 'Speech recognition is unavailable. Check microphone permission in system settings.');
      return;
    }
    setState(() {
      _listening = true;
      _error = null;
    });
    await voice.start(
      preferOffline: ref.read(settingsProvider).offlineVoice,
      onResult: (words, isFinal) {
        if (!mounted) return;
        setState(() => _words = words);
        if (isFinal && words.trim().isNotEmpty) _finish();
      },
    );
  }

  String _describe(String code) => switch (code) {
        'error_no_match' => "Didn't catch that. Try again.",
        'error_speech_timeout' => 'No speech detected.',
        'error_network' || 'error_network_timeout' =>
          'Speech service needs a connection on this device. Enable offline recognition in Settings or type instead.',
        _ => 'Voice input error ($code).',
      };

  void _finish() {
    if (_done) return;
    _done = true;
    Navigator.of(context).pop(_words.trim());
  }

  @override
  void dispose() {
    if (_voice.isListening) _voice.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Semantics(
              liveRegion: true,
              child: Text(_listening ? 'Listening…' : (_error == null ? 'Starting…' : 'Voice entry'),
                  style: t.titleMedium),
            ),
            const SizedBox(height: 20),
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                color: _listening ? scheme.primary : scheme.surfaceContainerHighest,
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.mic, size: 36, color: _listening ? scheme.onPrimary : scheme.onSurfaceVariant),
            ),
            const SizedBox(height: 20),
            Semantics(
              liveRegion: true,
              child: Text(
                _error ?? (_words.isEmpty ? 'Say something like "Spent 300 on lunch"' : _words),
                style: _words.isEmpty || _error != null
                    ? t.bodyMedium?.copyWith(color: scheme.onSurfaceVariant)
                    : t.titleLarge,
                textAlign: TextAlign.center,
              ),
            ),
            const SizedBox(height: 24),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Cancel'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    onPressed: _error != null && _words.isEmpty
                        ? () {
                            setState(() {
                              _error = null;
                              _done = false;
                            });
                            _start();
                          }
                        : (_words.trim().isEmpty
                            ? null
                            : () async {
                                await _voice.stop();
                                _finish();
                              }),
                    child: Text(_error != null && _words.isEmpty ? 'Try again' : 'Done'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
