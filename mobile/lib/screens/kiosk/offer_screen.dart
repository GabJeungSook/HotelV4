import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import '../../api/api_client.dart';
import '../../api/kiosk_api.dart';
import '../../state/auth_store.dart';
import '../../theme.dart';
import '../../util/money.dart';
import '../../widgets/kiosk_art.dart';
import '../../widgets/kiosk_ui.dart';
import 'held_screen.dart';

/// Kiosk "your details" + the offer (screen 29): the room and stay on a blue
/// summary card, the senior/PWD switches when this rate allows them, the price
/// breakdown, the guest's name and optional mobile, and a pinned bar with the
/// total and Hold my room.
class OfferScreen extends StatefulWidget {
  const OfferScreen({
    super.key,
    required this.auth,
    required this.roomTypeId,
    required this.kind,
    required this.quantity,
  });

  final AuthStore auth;
  final int roomTypeId;
  final String kind;
  final int quantity;

  @override
  State<OfferScreen> createState() => _OfferScreenState();
}

class _OfferScreenState extends State<OfferScreen> {
  late final KioskApi _api = KioskApi(ApiClient(), widget.auth.token!);
  final _name = TextEditingController();
  final _mobile = TextEditingController();
  final String _idempotencyKey = const Uuid().v4();

  Map<String, dynamic>? _offer;
  bool _loading = true;
  bool _holding = false;
  bool _mobileTouched = false;
  String? _error;

  /// The senior/PWD discount the guest ticked, or null. One discount per stay.
  int? _chosenId;

  @override
  void initState() {
    super.initState();
    _load();
    _name.addListener(() => setState(() {}));
    _mobile.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _name.dispose();
    _mobile.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final data = await _api.offer(roomType: widget.roomTypeId, kind: widget.kind, quantity: widget.quantity);
      if (mounted) setState(() => _offer = data['offer'] as Map<String, dynamic>);
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.isOffline) return KioskStatus.goOffline(context);
      // The type filled up between the two screens: back to the picker with why.
      if (e.isRoomTaken) return Navigator.of(context).pop(e.message);
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  // Same rules as the web kiosk: a name with 3+ letters; a mobile that is blank
  // or a full 11-digit 09… number.
  bool get _nameOk => RegExp(r'\p{L}', unicode: true).allMatches(_name.text).length >= 3;
  String get _digits => _mobile.text.replaceAll(RegExp(r'\D'), '');
  bool get _mobileOk => _digits.isEmpty || RegExp(r'^09\d{9}$').hasMatch(_digits);
  bool get _ready => _nameOk && _mobileOk && !_holding;

  List<Map<String, dynamic>> get _selectable =>
      (_offer?['selectable'] as List<dynamic>? ?? const []).cast<Map<String, dynamic>>();

  Map<String, dynamic>? get _chosen {
    for (final s in _selectable) {
      if (s['id'] == _chosenId) return s;
    }
    return null;
  }

  /// The discount actually on the bill: the ticked one, else the auto promo.
  ({String name, int amount, String text})? get _activeDiscount {
    final c = _chosen;
    if (c != null) {
      return (name: c['name'] as String, amount: c['discount_amount'] as int, text: 'Show your ID at the front desk.');
    }
    final d = _offer?['discount'] as Map<String, dynamic>?;
    if (d == null) return null;
    return (name: d['name'] as String, amount: d['amount'] as int, text: d['text'] as String? ?? '');
  }

  int get _total => (_chosen?['total'] as int?) ?? (_offer?['total'] as int? ?? 0);

  Future<void> _hold() async {
    FocusScope.of(context).unfocus();
    if (!_ready) {
      setState(() {
        _mobileTouched = true;
        _error = _nameOk ? null : 'Type your name, at least 3 letters.';
      });
      return;
    }
    setState(() {
      _holding = true;
      _error = null;
    });
    try {
      final res = await _api.hold(
        roomTypeId: widget.roomTypeId,
        kind: widget.kind,
        quantity: widget.quantity,
        guestName: _name.text.trim(),
        guestMobile: _digits,
        discountId: _chosenId,
        idempotencyKey: _idempotencyKey,
      );
      if (!mounted) return;
      Navigator.of(context).pushReplacement(kioskRoute<void>(HeldScreen(auth: widget.auth, code: res['code'] as String)));
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.isOffline) return KioskStatus.goOffline(context);
      if (e.isRoomTaken) {
        // Another guest took this room a moment ago (53): back to the picker,
        // which shows the next free room.
        final taken = e.details?['room'] ?? (_offer?['room'] is Map ? (_offer!['room'] as Map)['number'] : null);
        Navigator.of(context).pop(taken == null
            ? e.message
            : 'Room $taken was just taken by another guest. Here is the next free room.');
        return;
      }
      setState(() {
        _holding = false;
        _error = e.message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return BusyOverlay(
      busy: _holding,
      label: 'Holding your room…',
      child: KioskFrame(
        title: 'Your details',
        subtitle: 'Check your stay and tell us your name.',
        step: 2,
        onBack: () => Navigator.of(context).maybePop(),
        bottom: _offer == null ? null : _bottomBar(),
        body: _loading
            ? Center(child: KeyCardLoader(size: context.k(110)))
            : _offer == null
                ? Center(
                    child: Padding(
                      padding: EdgeInsets.all(context.k(24)),
                      child: Text(_error ?? 'That option is not available any more.',
                          textAlign: TextAlign.center, style: TextStyle(color: HomiColors.muted, fontSize: context.k(15))),
                    ),
                  )
                : _form(),
      ),
    );
  }

  Widget _form() {
    final left = [
      EnterUp(child: _summaryCard()),
      SizedBox(height: context.k(16)),
      EnterUp(delay: const Duration(milliseconds: 80), child: _breakdown()),
    ];
    final right = [
      if (_selectable.isNotEmpty) ...[
        EnterUp(delay: const Duration(milliseconds: 140), child: _discounts()),
        SizedBox(height: context.k(16)),
      ],
      EnterUp(delay: const Duration(milliseconds: 200), child: _details()),
    ];
    final pad = EdgeInsets.fromLTRB(context.k(20), context.k(20), context.k(20), context.k(28));

    if (context.kioskWide) {
      return SingleChildScrollView(
        padding: pad,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: Column(children: left)),
            SizedBox(width: context.k(20)),
            Expanded(child: Column(children: right)),
          ],
        ),
      );
    }
    return ListView(padding: pad, children: [...left, SizedBox(height: context.k(16)), ...right]);
  }

  /// The blue card at the top: what you're getting.
  Widget _summaryCard() {
    final offer = _offer!;
    final room = offer['room'] is Map ? (offer['room'] as Map)['label'] as String? : null;
    return Container(
      padding: EdgeInsets.all(context.k(22)),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(context.k(26)),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF1AA3F0), HomiColors.primary, Color(0xFF005A96)],
        ),
        boxShadow: [BoxShadow(color: HomiColors.primary.withValues(alpha: 0.3), blurRadius: 30, offset: const Offset(0, 14))],
      ),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // Faint rings in the corner, like light on a key card.
          Positioned(
            right: -context.k(60),
            top: -context.k(70),
            child: Container(
              width: context.k(200),
              height: context.k(200),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white.withValues(alpha: 0.12), width: context.k(22)),
              ),
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('YOUR ROOM',
                  style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.75),
                      fontSize: context.k(12),
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.4)),
              SizedBox(height: context.k(6)),
              Text(offer['type']['name'] as String,
                  style: TextStyle(color: Colors.white, fontSize: context.k(32), fontWeight: FontWeight.w700, letterSpacing: -1, height: 1.05)),
              SizedBox(height: context.k(18)),
              Wrap(
                spacing: context.k(10),
                runSpacing: context.k(10),
                children: [
                  _fact(Icons.schedule_rounded, offer['stay_label'] as String),
                  if (room != null) _fact(Icons.meeting_room_outlined, room),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _fact(IconData icon, String text) => Container(
        padding: EdgeInsets.symmetric(horizontal: context.k(12), vertical: context.k(8)),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.16),
          borderRadius: BorderRadius.circular(context.k(12)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: Colors.white, size: context.k(17)),
            SizedBox(width: context.k(7)),
            Text(text, style: TextStyle(color: Colors.white, fontSize: context.k(14.5), fontWeight: FontWeight.w600)),
          ],
        ),
      );

  Widget _discounts() {
    return KioskCard(
      padding: EdgeInsets.fromLTRB(context.k(20), context.k(18), context.k(20), context.k(10)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Senior citizen or PWD?',
              style: TextStyle(color: HomiColors.ink, fontSize: context.k(18), fontWeight: FontWeight.w700)),
          SizedBox(height: context.k(4)),
          Text('Turn one on and show your ID at the front desk. Staff confirm it when you pay.',
              style: TextStyle(color: HomiColors.muted, fontSize: context.k(14), height: 1.4)),
          SizedBox(height: context.k(8)),
          for (final s in _selectable)
            Padding(
              padding: EdgeInsets.symmetric(vertical: context.k(4)),
              child: PressScale(
                scale: 0.985,
                onTap: () => setState(() => _chosenId = _chosenId == s['id'] ? null : s['id'] as int),
                child: Container(
                  padding: EdgeInsets.symmetric(horizontal: context.k(14), vertical: context.k(10)),
                  decoration: BoxDecoration(
                    color: _chosenId == s['id'] ? HomiColors.primary50 : HomiColors.bg,
                    borderRadius: BorderRadius.circular(context.k(16)),
                    border: Border.all(color: _chosenId == s['id'] ? HomiColors.selectLine : Colors.transparent),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(s['name'] as String,
                                style: TextStyle(color: HomiColors.ink, fontSize: context.k(16), fontWeight: FontWeight.w600)),
                            Text('−${pesos(s['discount_amount'] as int)} · ID at the desk',
                                style: TextStyle(color: HomiColors.muted, fontSize: context.k(13.5), fontFeatures: tabular)),
                          ],
                        ),
                      ),
                      Transform.scale(
                        scale: context.kioskScale.clamp(1.0, 1.3),
                        child: Switch(
                          value: _chosenId == s['id'],
                          onChanged: (on) => setState(() => _chosenId = on ? s['id'] as int : null),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _breakdown() {
    final offer = _offer!;
    final deposit = offer['deposit'] as Map<String, dynamic>;
    final d = _activeDiscount;
    return KioskCard(
      padding: EdgeInsets.all(context.k(20)),
      child: Column(
        children: [
          if (d != null) ...[
            Container(
              padding: EdgeInsets.all(context.k(14)),
              decoration: BoxDecoration(
                color: HomiColors.accent50,
                borderRadius: BorderRadius.circular(context.k(16)),
              ),
              child: Row(
                children: [
                  Container(
                    width: context.k(38),
                    height: context.k(38),
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(context.k(12))),
                    child: Icon(Icons.local_offer_rounded, size: context.k(19), color: HomiColors.accent),
                  ),
                  SizedBox(width: context.k(12)),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('${pesos(d.amount)} off this stay',
                            style: TextStyle(color: HomiColors.ink, fontWeight: FontWeight.w700, fontSize: context.k(15.5))),
                        if (d.text.isNotEmpty)
                          Text(d.text, style: TextStyle(color: HomiColors.muted, fontSize: context.k(13))),
                      ],
                    ),
                  ),
                  Text('Applied', style: TextStyle(color: HomiColors.ok, fontWeight: FontWeight.w700, fontSize: context.k(13.5))),
                ],
              ),
            ),
            SizedBox(height: context.k(16)),
          ],
          _row('Room', pesos(offer['room_amount'] as int)),
          if (d != null) _row(d.name, '−${pesos(d.amount)}', amountColor: HomiColors.ok),
          if ((deposit['amount'] as int? ?? 0) > 0)
            _row('${deposit['name'] ?? 'Key'} deposit', pesos(deposit['amount'] as int)),
          Padding(
            padding: EdgeInsets.symmetric(vertical: context.k(12)),
            child: const _Dashes(),
          ),
          _row('Pay at the front desk', pesos(_total), bold: true),
        ],
      ),
    );
  }

  Widget _details() {
    final mobileError = _mobileTouched && !_mobileOk ? 'Enter all 11 digits, or leave it blank.' : null;
    return KioskCard(
      padding: EdgeInsets.all(context.k(20)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Who’s staying?', style: TextStyle(color: HomiColors.ink, fontSize: context.k(18), fontWeight: FontWeight.w700)),
          SizedBox(height: context.k(4)),
          Text('The desk calls you by this name.', style: TextStyle(color: HomiColors.muted, fontSize: context.k(14))),
          SizedBox(height: context.k(16)),
          if (_error != null) ...[
            Container(
              width: double.infinity,
              padding: EdgeInsets.all(context.k(12)),
              decoration: BoxDecoration(color: HomiColors.bad50, borderRadius: BorderRadius.circular(context.k(12))),
              child: Text(_error!, style: TextStyle(color: HomiColors.bad, fontSize: context.k(14), fontWeight: FontWeight.w500)),
            ),
            SizedBox(height: context.k(12)),
          ],
          _field(
            controller: _name,
            label: 'Your name',
            icon: Icons.person_outline_rounded,
            caps: TextCapitalization.words,
            action: TextInputAction.next,
            done: _nameOk,
          ),
          SizedBox(height: context.k(12)),
          _field(
            controller: _mobile,
            label: 'Mobile (optional)',
            hint: '09XX XXX XXXX',
            icon: Icons.phone_iphone_rounded,
            keyboard: TextInputType.phone,
            action: TextInputAction.done,
            error: mobileError,
            done: _digits.isNotEmpty && _mobileOk,
            onBlur: () => setState(() => _mobileTouched = true),
          ),
        ],
      ),
    );
  }

  Widget _field({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    String? hint,
    String? error,
    bool done = false,
    TextInputType? keyboard,
    TextInputAction? action,
    TextCapitalization caps = TextCapitalization.none,
    VoidCallback? onBlur,
  }) {
    final radius = BorderRadius.circular(context.k(16));
    OutlineInputBorder border(Color c, [double w = 1]) => OutlineInputBorder(borderRadius: radius, borderSide: BorderSide(color: c, width: w));
    return Focus(
      onFocusChange: (has) {
        if (!has) onBlur?.call();
      },
      child: TextField(
        controller: controller,
        keyboardType: keyboard,
        textInputAction: action,
        textCapitalization: caps,
        style: TextStyle(color: HomiColors.ink, fontSize: context.k(17), fontWeight: FontWeight.w500),
        decoration: InputDecoration(
          labelText: label,
          hintText: hint,
          errorText: error,
          filled: true,
          fillColor: HomiColors.bg,
          labelStyle: TextStyle(color: HomiColors.muted, fontSize: context.k(15)),
          contentPadding: EdgeInsets.symmetric(horizontal: context.k(16), vertical: context.k(18)),
          prefixIcon: Icon(icon, color: HomiColors.faint, size: context.k(22)),
          suffixIcon: done ? Icon(Icons.check_circle_rounded, color: const Color(0xFF12B76A), size: context.k(22)) : null,
          enabledBorder: border(Colors.transparent),
          border: border(Colors.transparent),
          focusedBorder: border(HomiColors.primary, 1.5),
          errorBorder: border(HomiColors.badLine),
          focusedErrorBorder: border(HomiColors.bad, 1.5),
        ),
        onSubmitted: (_) => action == TextInputAction.done ? _hold() : null,
      ),
    );
  }

  Widget _bottomBar() {
    return KioskBottomBar(
      child: Row(
        children: [
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Pay at the desk', style: TextStyle(color: HomiColors.muted, fontSize: context.k(13))),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 200),
                child: Text(
                  pesos(_total),
                  key: ValueKey(_total),
                  style: TextStyle(
                      color: HomiColors.ink, fontSize: context.k(24), fontWeight: FontWeight.w700, letterSpacing: -0.6, fontFeatures: tabular),
                ),
              ),
            ],
          ),
          SizedBox(width: context.k(16)),
          Expanded(child: KioskButton(label: 'Hold my room', onPressed: _ready ? _hold : null)),
        ],
      ),
    );
  }

  Widget _row(String label, String amount, {bool bold = false, Color? amountColor}) {
    return Padding(
      padding: EdgeInsets.symmetric(vertical: context.k(5)),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(
            child: Text(label,
                style: TextStyle(
                  color: bold ? HomiColors.ink : HomiColors.text,
                  fontSize: context.k(bold ? 17 : 15.5),
                  fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
                )),
          ),
          Text(amount,
              style: TextStyle(
                color: amountColor ?? HomiColors.ink,
                fontSize: context.k(bold ? 22 : 15.5),
                fontWeight: bold ? FontWeight.w700 : FontWeight.w600,
                fontFeatures: tabular,
              )),
        ],
      ),
    );
  }
}

/// A dashed rule, like the tear line on a receipt.
class _Dashes extends StatelessWidget {
  const _Dashes();

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, box) {
      final n = (box.maxWidth / 9).floor();
      return Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: List.generate(n, (_) => Container(width: 5, height: 1.5, color: HomiColors.lineStrong)),
      );
    });
  }
}
