import 'package:flutter/material.dart';

import 'screens/housekeeping/roomboy_shell.dart';
import 'screens/kiosk/welcome_screen.dart';
import 'screens/login_screen.dart';
import 'screens/splash_screen.dart';
import 'state/auth_store.dart';
import 'theme.dart';
import 'widgets/kiosk_ui.dart';

void main() {
  runApp(const HomiApp());
}

class HomiApp extends StatefulWidget {
  const HomiApp({super.key});

  @override
  State<HomiApp> createState() => _HomiAppState();
}

class _HomiAppState extends State<HomiApp> {
  final AuthStore _auth = AuthStore();
  final GlobalKey<NavigatorState> _nav = GlobalKey<NavigatorState>();

  /// The splash plays once, in full, while the saved sign-in is restored.
  bool _splashDone = false;

  @override
  void initState() {
    super.initState();
    _auth.restore();
  }

  @override
  void dispose() {
    _auth.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _auth,
      builder: (context, _) {
        final isKiosk = _auth.signedIn && _auth.user!.isKiosk;
        return MaterialApp(
          title: 'Homi',
          debugShowCheckedModeBanner: false,
          theme: HomiTheme.light(),
          navigatorKey: _nav,
          // On the lobby kiosk, an idle minute sends the screen back to welcome.
          builder: (context, child) => KioskIdleGuard(enabled: isKiosk, navigatorKey: _nav, child: child!),
          home: AnimatedSwitcher(
            duration: const Duration(milliseconds: 450),
            child: _home(),
          ),
        );
      },
    );
  }

  Widget _home() {
    if (!_splashDone || _auth.loading) {
      return SplashScreen(key: const ValueKey('splash'), onDone: () => setState(() => _splashDone = true));
    }
    if (!_auth.signedIn) {
      return LoginScreen(key: const ValueKey('login'), auth: _auth);
    }
    // One app, routed by the signed-in role (temporary default — see README).
    final user = _auth.user!;
    if (user.isKiosk) {
      return KioskWelcomeScreen(key: const ValueKey('kiosk'), auth: _auth);
    }
    return RoomboyShell(key: const ValueKey('roomboy'), auth: _auth);
  }
}
