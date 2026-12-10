import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../providers/core_providers.dart';
import 'lock_screen.dart';

/// Two-step PIN creation. Pops `true` when a PIN was saved.
class PinSetupScreen extends ConsumerStatefulWidget {
  const PinSetupScreen({super.key});

  @override
  ConsumerState<PinSetupScreen> createState() => _PinSetupScreenState();
}

class _PinSetupScreenState extends ConsumerState<PinSetupScreen> {
  String _first = '';
  String _current = '';
  bool _confirming = false;
  String? _error;

  void _digit(String d) {
    if (_current.length >= 6) return;
    setState(() {
      _current += d;
      _error = null;
    });
  }

  void _backspace() {
    if (_current.isEmpty) return;
    setState(() => _current = _current.substring(0, _current.length - 1));
  }

  Future<void> _next() async {
    if (_current.length < 4) {
      setState(() => _error = 'Use 4 to 6 digits');
      return;
    }
    if (!_confirming) {
      setState(() {
        _first = _current;
        _current = '';
        _confirming = true;
      });
      return;
    }
    if (_current != _first) {
      setState(() {
        _error = 'PINs did not match. Start again.';
        _first = '';
        _current = '';
        _confirming = false;
      });
      return;
    }
    await ref.read(authServiceProvider).setPin(_current);
    if (mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Set PIN')),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              children: [
                Text(_confirming ? 'Confirm your PIN' : 'Choose a 4–6 digit PIN', style: t.titleMedium),
                const SizedBox(height: 20),
                Semantics(
                  label: '${_current.length} digits entered',
                  excludeSemantics: true,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      for (var i = 0; i < 6; i++)
                        Container(
                          margin: const EdgeInsets.symmetric(horizontal: 6),
                          width: 14,
                          height: 14,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: i < _current.length ? scheme.primary : Colors.transparent,
                            border: Border.all(color: scheme.outline),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Semantics(
                  liveRegion: true,
                  child: Text(_error ?? ' ', style: t.bodyMedium?.copyWith(color: scheme.error)),
                ),
                const SizedBox(height: 16),
                PinPad(onDigit: _digit, onBackspace: _backspace),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: _current.length >= 4 ? _next : null,
                  child: Text(_confirming ? 'Save PIN' : 'Next'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
