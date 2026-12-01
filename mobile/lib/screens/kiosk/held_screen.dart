import 'dart:async';

import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../api/api_client.dart';
import '../../api/kiosk_api.dart';
import '../../state/auth_store.dart';
import '../../theme.dart';
import '../../util/money.dart';
import '../../widgets/kiosk_art.dart';
import '../../widgets/kiosk_ui.dart';

/// Kiosk "room held" (screen 30): a success burst, then a ticket with the QR,
/// the code, what to pay at the desk and a ring counting down the hold, and
/// the three things to do next.
class HeldScreen extends StatefulWidget {
  const HeldScreen({super.key, required this.auth, required this.code});

  final AuthStore auth;
  final String code;

  @override
  State<HeldScreen> createState() => _HeldScreenState();
}

class _HeldScreenState extends State<HeldScreen> {
  late final KioskApi _api = KioskApi(ApiClient(), widget.auth.token!);
  Map<String, dynamic>? _hold;
  bool _loading = true;
  String? _error;
  Timer? _ticker;
  Timer? _idle;
  Duration _left = Duration.zero;
  Duration _total = const Duration(minutes: 1);

  @override
  void initState() {
    super.initState();
    _load();
    _armIdle();
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _idle?.cancel();
    super.dispose();
  }

  /// Like the web kiosk: back to the welcome screen 30 s after the last touch.
  void _armIdle() {
    _idle?.cancel();
    _idle = Timer(const Duration(seconds: 30), () {
      if (mounted) _done();
    });
  }

  Future<void> _load() async {
    try {
      final data = await _api.held(widget.code);
      final hold = data['hold'] as Map<String, dynamic>;
      if (!mounted) return;
      setState(() => _hold = hold);
      _startTicker(hold['expires_at'] as String?, hold['now'] as String?);
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.isOffline) return KioskStatus.goOffline(context);
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _startTicker(String? expiresAt, String? serverNow) {
    final expiry = expiresAt == null ? null : DateTime.tryParse(expiresAt);
    if (expiry == null) return;
    // Count from the server's clock, so a kiosk with a wrong clock still shows
    // the right time left.
    final now = serverNow == null ? null : DateTime.tryParse(serverNow);
    final skew = now == null ? Duration.zero : DateTime.now().difference(now);
    final initial = expiry.difference(DateTime.now().subtract(skew));
    _total = initial.isNegative || initial == Duration.zero ? const Duration(minutes: 1) : initial;

    void tick() {
      final left = expiry.difference(DateTime.now().subtract(skew));
      if (mounted) setState(() => _left = left.isNegative ? Duration.zero : left);
    }

    tick();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) => tick());
  }

  String get _countdown {
    final m = _left.inMinutes.toString().padLeft(2, '0');
    final s = (_left.inSeconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  void _done() => Navigator.of(context).popUntil((r) => r.isFirst);

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) => _armIdle(),
      child: _frame(),
    );
  }

  Widget _frame() {
    return KioskFrame(
      title: 'You’re all set',
      subtitle: 'Your room is held. Head to the front desk.',
      step: 3,
      maxWidth: 560,
      bottom: _hold == null ? null : KioskBottomBar(child: KioskButton(label: 'Done', onPressed: _done, icon: Icons.check_rounded)),
      body: _loading
          ? Center(child: KeyCardLoader(size: context.k(110)))
          : _error != null
              ? Center(child: Text(_error!, style: TextStyle(color: HomiColors.muted, fontSize: context.k(15))))
              : _content(),
    );
  }

  Widget _content() {
    final hold = _hold!;
    final ticket = EnterUp(delay: const Duration(milliseconds: 350), child: _ticket(hold));
    final steps = EnterUp(delay: const Duration(milliseconds: 550), child: _nextSteps());
    final burst = Center(child: SuccessBurst(size: context.k(120)));
    final pad = EdgeInsets.fromLTRB(context.k(20), context.k(8), context.k(20), context.k(28));

    final released = Padding(
      padding: EdgeInsets.only(top: context.k(14)),
      child: Text('If you do not pay in time the room is released and you can start again.',
          textAlign: TextAlign.center, style: TextStyle(color: HomiColors.muted, fontSize: context.k(14), height: 1.4)),
    );

    if (context.kioskWide) {
      return SingleChildScrollView(
        padding: pad,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: Column(children: [ticket, released])),
            SizedBox(width: context.k(20)),
            Expanded(child: Column(children: [burst, SizedBox(height: context.k(8)), steps])),
          ],
        ),
      );
    }
    return ListView(padding: pad, children: [burst, ticket, released, SizedBox(height: context.k(16)), steps]);
  }

  Widget _ticket(Map<String, dynamic> hold) {
    final expired = _left == Duration.zero;
    final soon = !expired && _left.inMinutes < 2;
    final tone = expired || soon ? HomiColors.warn : HomiColors.primary;
    final notch = context.k(14);

    return KioskCard(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(context.k(24), context.k(22), context.k(24), context.k(18)),
            child: Column(
              children: [
                Text(hold['room'] == null ? 'Your room is held' : 'Room ${hold['room']} is held for you',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: HomiColors.ink, fontWeight: FontWeight.w700, fontSize: context.k(20))),
                SizedBox(height: context.k(4)),
                Text('Show this at the front desk', style: TextStyle(color: HomiColors.muted, fontSize: context.k(14))),
                SizedBox(height: context.k(18)),
                Container(
                  padding: EdgeInsets.all(context.k(12)),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(context.k(20)),
                    border: Border.all(color: HomiColors.line),
                  ),
                  child: QrImageView(
                    data: hold['code'] as String,
                    size: context.k(190),
                    padding: EdgeInsets.zero,
                    backgroundColor: Colors.white,
                    eyeStyle: const QrEyeStyle(eyeShape: QrEyeShape.circle, color: HomiColors.ink),
                    dataModuleStyle: const QrDataModuleStyle(dataModuleShape: QrDataModuleShape.circle, color: HomiColors.ink),
                  ),
                ),
                SizedBox(height: context.k(14)),
                SelectableText(
                  hold['code'] as String,
                  style: TextStyle(
                    fontFamily: 'GeistMono',
                    color: HomiColors.ink,
                    fontSize: context.k(26),
                    fontWeight: FontWeight.w600,
                    letterSpacing: 3,
                  ),
                ),
              ],
            ),
          ),
          // Tear line with notches, like a ticket stub.
          SizedBox(
            height: notch * 2,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned(left: -notch, top: 0, child: _notch(notch)),
                Positioned(right: -notch, top: 0, child: _notch(notch)),
                Center(
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: notch + context.k(6)),
                    child: LayoutBuilder(
                      builder: (context, box) => Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: List.generate(
                            (box.maxWidth / 10).floor(), (_) => Container(width: 5, height: 1.5, color: HomiColors.lineStrong)),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(context.k(24), context.k(12), context.k(24), context.k(22)),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Pay at the desk', style: TextStyle(color: HomiColors.muted, fontSize: context.k(13.5))),
                      SizedBox(height: context.k(2)),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(pesos(hold['amount'] as int),
                            style: TextStyle(
                                color: HomiColors.ink,
                                fontSize: context.k(28),
                                fontWeight: FontWeight.w700,
                                letterSpacing: -0.8,
                                fontFeatures: tabular)),
                      ),
                    ],
                  ),
                ),
                // The countdown ring.
                SizedBox.square(
                  dimension: context.k(76),
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      SizedBox.expand(
                        child: CircularProgressIndicator(
                          value: _total.inSeconds == 0 ? 0 : (_left.inSeconds / _total.inSeconds).clamp(0.0, 1.0),
                          strokeWidth: context.k(5),
                          strokeCap: StrokeCap.round,
                          color: tone,
                          backgroundColor: tone.withValues(alpha: 0.12),
                        ),
                      ),
                      Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(expired ? '0:00' : _countdown,
                              style: TextStyle(
                                  color: tone, fontSize: context.k(15), fontWeight: FontWeight.w700, fontFeatures: tabular)),
                          Text(expired ? 'expired' : 'left',
                              style: TextStyle(color: HomiColors.muted, fontSize: context.k(10.5))),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _notch(double r) => Container(
        width: r * 2,
        height: r * 2,
        decoration: const BoxDecoration(color: HomiColors.bg, shape: BoxShape.circle),
      );

  Widget _nextSteps() {
    const steps = [
      (Icons.directions_walk_rounded, 'Go to the front desk'),
      (Icons.qr_code_2_rounded, 'Show this code or say your name'),
      (Icons.vpn_key_rounded, 'Pay and get your key'),
    ];
    return KioskCard(
      padding: EdgeInsets.all(context.k(20)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('What’s next', style: TextStyle(color: HomiColors.ink, fontSize: context.k(17), fontWeight: FontWeight.w700)),
          SizedBox(height: context.k(10)),
          for (var i = 0; i < steps.length; i++)
            Padding(
              padding: EdgeInsets.symmetric(vertical: context.k(6)),
              child: Row(
                children: [
                  Container(
                    width: context.k(40),
                    height: context.k(40),
                    decoration: BoxDecoration(color: HomiColors.primary50, borderRadius: BorderRadius.circular(context.k(12))),
                    child: Icon(steps[i].$1, color: HomiColors.primary, size: context.k(21)),
                  ),
                  SizedBox(width: context.k(14)),
                  Expanded(
                    child: Text(steps[i].$2,
                        style: TextStyle(color: HomiColors.text, fontSize: context.k(15.5), fontWeight: FontWeight.w500)),
                  ),
                  Text('${i + 1}',
                      style: TextStyle(color: HomiColors.faint, fontSize: context.k(15), fontWeight: FontWeight.w700, fontFeatures: tabular)),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
