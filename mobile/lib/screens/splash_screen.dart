import 'dart:async';

import 'package:flutter/material.dart';

import '../theme.dart';
import '../widgets/homi.dart';
import '../widgets/kiosk_art.dart';
import '../widgets/kiosk_ui.dart';

/// The splash: the door draws itself, a key card unlocks it, then the Homi
/// wordmark rises in. Shown while the saved sign-in is restored; [onDone]
/// fires once the animation has played, so the app never cuts it short.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key, required this.onDone});

  final VoidCallback onDone;

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  bool _showName = false;
  Timer? _nameTimer;

  @override
  void initState() {
    super.initState();
    // The name rises in as the card reaches the lock.
    _nameTimer = Timer(const Duration(milliseconds: 1250), () {
      if (mounted) setState(() => _showName = true);
    });
  }

  @override
  void dispose() {
    _nameTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final art = (MediaQuery.sizeOf(context).shortestSide * 0.55).clamp(200.0, 380.0);
    return Scaffold(
      backgroundColor: Colors.white,
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DoorUnlockArt(
              size: art,
              onDone: () async {
                await Future<void>.delayed(const Duration(milliseconds: 650));
                if (mounted) widget.onDone();
              },
            ),
            SizedBox(height: context.k(12)),
            Builder(
              builder: (context) {
                return AnimatedOpacity(
                  opacity: _showName ? 1 : 0,
                  duration: const Duration(milliseconds: 500),
                  child: AnimatedSlide(
                    offset: _showName ? Offset.zero : const Offset(0, 0.3),
                    duration: const Duration(milliseconds: 500),
                    curve: Curves.easeOutCubic,
                    child: Column(
                      children: [
                        HomiLogo(size: context.k(52)),
                        SizedBox(height: context.k(10)),
                        Text('Rooms by the hour or the night,\nready when you walk in.',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: HomiColors.muted, fontSize: context.k(15), height: 1.45)),
                      ],
                    ),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
