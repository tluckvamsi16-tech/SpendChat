import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../providers/core_providers.dart';

/// Full-screen overlay shown while the app is locked.
class LockScreen extends ConsumerStatefulWidget {
  const LockScreen({super.key});

  @override
  ConsumerState<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends ConsumerState<LockScreen> {
  String _pin = '';
  String? _error;
  int _failures = 0;
  DateTime? _lockedUntil;
  Timer? _ticker;
  int _pinLength = 4;

  @override
  void initState() {
    super.initState();
    ref.read(authServiceProvider).pinLength().then((n) {
      if (mounted) setState(() => _pinLength = n);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _tryBiometric());
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  Future<void> _tryBiometric() async {
    final s = ref.read(settingsProvider);
    if (!s.biometricEnabled) return;
    final ok = await ref.read(authServiceProvider).authenticateBiometric();
    if (ok && mounted) ref.read(appLockProvider.notifier).unlock();
  }

  bool get _throttled => _lockedUntil != null && DateTime.now().isBefore(_lockedUntil!);

  Future<void> _press(String digit) async {
    if (_throttled) return;
    if (_pin.length >= _pinLength) return;
    setState(() {
      _pin += digit;
      _error = null;
    });
    if (_pin.length == _pinLength) await _verify();
  }

  /// Verifies automatically once the stored PIN length is reached.
  Future<void> _verify() async {
    final ok = await ref.read(authServiceProvider).verifyPin(_pin);
    if (!mounted) return;
    if (ok) {
      HapticFeedback.lightImpact();
      _failures = 0;
      ref.read(appLockProvider.notifier).unlock();
      return;
    }
    _failures++;
    HapticFeedback.heavyImpact();
    setState(() {
      _pin = '';
      if (_failures >= 5) {
        _lockedUntil = DateTime.now().add(Duration(seconds: 30 * (_failures - 4)));
        _error = 'Too many attempts. Try again shortly.';
        _ticker?.cancel();
        _ticker = Timer.periodic(const Duration(seconds: 1), (t) {
          if (!_throttled) {
            t.cancel();
            if (mounted) setState(() => _error = null);
          } else if (mounted) {
            setState(() {});
          }
        });
      } else {
        _error = 'Incorrect PIN';
      }
    });
  }

  void _backspace() {
    if (_pin.isEmpty) return;
    setState(() => _pin = _pin.substring(0, _pin.length - 1));
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final bio = ref.watch(settingsProvider).biometricEnabled;
    final wait = _throttled ? _lockedUntil!.difference(DateTime.now()).inSeconds + 1 : 0;

    return Material(
      color: Theme.of(context).scaffoldBackgroundColor,
      child: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 360),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.lock_outline, size: 40, color: scheme.primary),
                  const SizedBox(height: 16),
                  Text('Enter PIN', style: t.titleLarge),
                  const SizedBox(height: 20),
                  Semantics(
                    label: '${_pin.length} digits entered',
                    excludeSemantics: true,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        for (var i = 0; i < _pinLength; i++)
                          Container(
                            margin: const EdgeInsets.symmetric(horizontal: 6),
                            width: 14,
                            height: 14,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: i < _pin.length ? scheme.primary : Colors.transparent,
                              border: Border.all(color: scheme.outline),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      _throttled ? 'Try again in ${wait}s' : (_error ?? ' '),
                      style: t.bodyMedium?.copyWith(color: scheme.error),
                    ),
                  ),
                  const SizedBox(height: 16),
                  PinPad(
                    onDigit: _press,
                    onBackspace: _backspace,
                    extra: bio
                        ? IconButton(
                            tooltip: 'Use biometrics',
                            iconSize: 28,
                            onPressed: _tryBiometric,
                            icon: const Icon(Icons.fingerprint),
                          )
                        : null,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class PinPad extends StatelessWidget {
  const PinPad({super.key, required this.onDigit, required this.onBackspace, this.extra});

  final ValueChanged<String> onDigit;
  final VoidCallback onBackspace;
  final Widget? extra;

  @override
  Widget build(BuildContext context) {
    Widget key(String d) => SizedBox(
          width: 76,
          height: 64,
          child: TextButton(
            onPressed: () => onDigit(d),
            child: Text(d, style: Theme.of(context).textTheme.headlineSmall),
          ),
        );
    return Column(
      children: [
        for (final row in const [
          ['1', '2', '3'],
          ['4', '5', '6'],
          ['7', '8', '9'],
        ])
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [for (final d in row) key(d)]),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            SizedBox(width: 76, height: 64, child: Center(child: extra)),
            key('0'),
            SizedBox(
              width: 76,
              height: 64,
              child: IconButton(
                tooltip: 'Delete digit',
                onPressed: onBackspace,
                icon: const Icon(Icons.backspace_outlined),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
