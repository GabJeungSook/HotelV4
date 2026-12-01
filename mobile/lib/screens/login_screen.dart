import 'package:flutter/material.dart';

import '../api/api_client.dart';
import '../state/auth_store.dart';
import '../theme.dart';
import '../widgets/homi.dart';
import '../widgets/kiosk_art.dart';
import '../widgets/kiosk_ui.dart';

/// One sign-in for both device roles; the returned role decides which app
/// shows (the lobby kiosk or the roomboy phone). Same kit as the kiosk: the lit
/// background, the logo, the door-and-key art, filled rounded fields and the
/// big blue button; the blurred key-card overlay while it signs in.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, required this.auth});

  final AuthStore auth;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _username = TextEditingController();
  final _password = TextEditingController();
  final _passwordFocus = FocusNode();
  bool _busy = false;
  bool _showPassword = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _username.addListener(() => setState(() {}));
    _password.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _username.dispose();
    _password.dispose();
    _passwordFocus.dispose();
    super.dispose();
  }

  bool get _ready => _username.text.trim().isNotEmpty && _password.text.isNotEmpty && !_busy;

  Future<void> _submit() async {
    if (!_ready) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.auth.login(_username.text.trim(), _password.text, 'Homi mobile');
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return BusyOverlay(
      busy: _busy,
      label: 'Signing you in…',
      child: Scaffold(
        backgroundColor: HomiColors.bg,
        body: KioskBackground(
          wash: 0.55,
          child: SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: EdgeInsets.symmetric(horizontal: context.k(24), vertical: context.k(24)),
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: context.k(420)),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(child: DoorUnlockArt(size: context.k(130))),
                      SizedBox(height: context.k(8)),
                      EnterUp(
                        delay: const Duration(milliseconds: 100),
                        child: Center(child: HomiLogo(size: context.k(40))),
                      ),
                      SizedBox(height: context.k(14)),
                      EnterUp(
                        delay: const Duration(milliseconds: 160),
                        child: Column(
                          children: [
                            Text('Sign in to this device',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                    color: HomiColors.ink, fontSize: context.k(24), fontWeight: FontWeight.w700, letterSpacing: -0.6)),
                            SizedBox(height: context.k(4)),
                            Text('The lobby kiosk or a housekeeping phone.',
                                textAlign: TextAlign.center, style: TextStyle(color: HomiColors.muted, fontSize: context.k(15))),
                          ],
                        ),
                      ),
                      SizedBox(height: context.k(24)),
                      EnterUp(delay: const Duration(milliseconds: 240), child: _form()),
                      SizedBox(height: context.k(18)),
                      EnterUp(
                        delay: const Duration(milliseconds: 320),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.lock_outline_rounded, size: context.k(15), color: HomiColors.faint),
                            SizedBox(width: context.k(6)),
                            Flexible(
                              child: Text('Kiosk or housekeeping accounts only. Ask your admin for one.',
                                  textAlign: TextAlign.center, style: TextStyle(color: HomiColors.faint, fontSize: context.k(13))),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _form() {
    return KioskCard(
      padding: EdgeInsets.all(context.k(20)),
      child: AutofillGroup(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_error != null) ...[
              Container(
                padding: EdgeInsets.all(context.k(12)),
                decoration: BoxDecoration(
                  color: HomiColors.bad50,
                  borderRadius: BorderRadius.circular(context.k(14)),
                  border: Border.all(color: HomiColors.badLine),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.error_outline_rounded, size: context.k(19), color: HomiColors.bad),
                    SizedBox(width: context.k(8)),
                    Expanded(
                      child: Text(_error!,
                          style: TextStyle(color: HomiColors.bad, fontSize: context.k(14), fontWeight: FontWeight.w500, height: 1.35)),
                    ),
                  ],
                ),
              ),
              SizedBox(height: context.k(14)),
            ],
            _field(
              controller: _username,
              label: 'Username',
              icon: Icons.person_outline_rounded,
              action: TextInputAction.next,
              autofill: const [AutofillHints.username],
              onSubmitted: (_) => _passwordFocus.requestFocus(),
            ),
            SizedBox(height: context.k(12)),
            _field(
              controller: _password,
              focus: _passwordFocus,
              label: 'Password',
              icon: Icons.lock_outline_rounded,
              obscure: !_showPassword,
              action: TextInputAction.done,
              autofill: const [AutofillHints.password],
              onSubmitted: (_) => _submit(),
              suffix: IconButton(
                tooltip: _showPassword ? 'Hide password' : 'Show password',
                icon: Icon(_showPassword ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                    color: HomiColors.faint, size: context.k(22)),
                onPressed: () => setState(() => _showPassword = !_showPassword),
              ),
            ),
            SizedBox(height: context.k(18)),
            KioskButton(label: 'Sign in', icon: Icons.arrow_forward_rounded, onPressed: _ready ? _submit : null),
          ],
        ),
      ),
    );
  }

  Widget _field({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    FocusNode? focus,
    bool obscure = false,
    TextInputAction? action,
    Iterable<String>? autofill,
    ValueChanged<String>? onSubmitted,
    Widget? suffix,
  }) {
    final radius = BorderRadius.circular(context.k(16));
    OutlineInputBorder border(Color c, [double w = 1]) => OutlineInputBorder(borderRadius: radius, borderSide: BorderSide(color: c, width: w));
    return TextField(
      controller: controller,
      focusNode: focus,
      obscureText: obscure,
      autocorrect: false,
      enableSuggestions: false,
      textInputAction: action,
      autofillHints: autofill,
      onSubmitted: onSubmitted,
      style: TextStyle(color: HomiColors.ink, fontSize: context.k(17), fontWeight: FontWeight.w500),
      decoration: InputDecoration(
        labelText: label,
        filled: true,
        fillColor: HomiColors.bg,
        labelStyle: TextStyle(color: HomiColors.muted, fontSize: context.k(15)),
        contentPadding: EdgeInsets.symmetric(horizontal: context.k(16), vertical: context.k(18)),
        prefixIcon: Icon(icon, color: HomiColors.faint, size: context.k(22)),
        suffixIcon: suffix,
        enabledBorder: border(Colors.transparent),
        border: border(Colors.transparent),
        focusedBorder: border(HomiColors.primary, 1.5),
      ),
    );
  }
}
