import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../api/api_client.dart';
import '../../api/kiosk_api.dart';
import '../../state/auth_store.dart';
import '../../theme.dart';
import '../../util/money.dart';
import '../../widgets/kiosk_art.dart';
import '../../widgets/kiosk_ui.dart';
import 'offer_screen.dart';

/// Kiosk "room and stay" (screen 28), the same flow as the web kiosk: every room
/// type is listed at the top as a compact row so the guest sees them all at
/// once; the chosen type's hour tiles and a "stay whole days" row (typed, or
/// − / +, up to the branch's longest stay) sit below; a pinned bar shows the
/// choice and its price with Continue.
class PickRoomScreen extends StatefulWidget {
  const PickRoomScreen({super.key, required this.auth});

  final AuthStore auth;

  @override
  State<PickRoomScreen> createState() => _PickRoomScreenState();
}

class _PickRoomScreenState extends State<PickRoomScreen> {
  late final KioskApi _api = KioskApi(ApiClient(), widget.auth.token!);
  final _daysCtrl = TextEditingController(text: '1');
  final _daysFocus = FocusNode();
  final _replaceDays = _ReplaceOnFirstType();

  List<Map<String, dynamic>> _types = const [];
  bool _loading = true;
  String? _error;

  /// "Room 111 was just taken by another guest…" after a hold lost the race (53).
  String? _notice;

  int? _typeId;
  String _kind = 'hourly'; // 'hourly' | 'long_stay'
  int? _quantity; // hours or days
  int _days = 1;

  @override
  void initState() {
    super.initState();
    _load();
    _daysFocus.addListener(() {
      if (_daysFocus.hasFocus) {
        // Tapping the box picks long stay and selects the number, so what the
        // guest types replaces it (typing 7 gives 7, not 17).
        _setDays(_days);
        _selectAllDays();
      } else {
        // Leaving the field tidies what was typed back to a valid number.
        _setDays(_days);
      }
    });
  }

  @override
  void dispose() {
    _daysCtrl.dispose();
    _daysFocus.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await _api.rooms();
      final types = (data['types'] as List<dynamic>? ?? const []).cast<Map<String, dynamic>>();
      if (!mounted) return;
      setState(() => _types = types);
      final firstOpen = types.where((t) => t['full'] != true).firstOrNull;
      if (firstOpen != null) _selectType(firstOpen['id'] as int);
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.isOffline) return KioskStatus.goOffline(context);
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  // ── Selection ────────────────────────────────────────────────────────────

  Map<String, dynamic>? get _type => _types.where((t) => t['id'] == _typeId).firstOrNull;

  List<Map<String, dynamic>> _hours(Map<String, dynamic>? t) =>
      (t?['options'] as List<dynamic>? ?? const []).cast<Map<String, dynamic>>();

  Map<String, dynamic>? _longStay(Map<String, dynamic>? t) => t?['long_stay'] as Map<String, dynamic>?;

  int get _maxDays => _longStay(_type)?['max_days'] as int? ?? 1;

  /// Pick a type, keeping the current stay if it still fits, else a sensible default.
  void _selectType(int id) {
    setState(() {
      _typeId = id;
      final t = _type;
      final hours = _hours(t);
      final long = _longStay(t);
      if (_kind == 'hourly' && hours.any((o) => o['hours'] == _quantity)) return;
      if (_kind == 'long_stay' && long != null && _quantity != null && _quantity! <= (long['max_days'] as int)) return;
      if (hours.isNotEmpty) {
        _kind = 'hourly';
        _quantity = hours.first['hours'] as int;
      } else if (long != null) {
        _kind = 'long_stay';
        _days = _days.clamp(1, long['max_days'] as int);
        _quantity = _days;
        _daysCtrl.text = '$_days';
      } else {
        _quantity = null;
      }
    });
  }

  void _chooseHours(int h) => setState(() {
        _kind = 'hourly';
        _quantity = h;
        _daysFocus.unfocus();
      });

  void _setDays(int n, {bool fromTyping = false}) {
    final clamped = n.clamp(1, _maxDays);
    setState(() {
      _days = clamped;
      _kind = 'long_stay';
      _quantity = clamped;
    });
    // While typing, leave the field alone unless the number went past the limit.
    if (!fromTyping || clamped != n) {
      _daysCtrl.value = TextEditingValue(text: '$clamped', selection: TextSelection.collapsed(offset: '$clamped'.length));
    }
  }

  void _selectAllDays() {
    _replaceDays.armed = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _daysCtrl.selection = TextSelection(baseOffset: 0, extentOffset: _daysCtrl.text.length);
    });
  }

  int? get _amount {
    final t = _type;
    if (t == null || _quantity == null) return null;
    if (_kind == 'long_stay') return (_longStay(t)?['per_day'] as int? ?? 0) * _quantity!;
    return _hours(t).where((o) => o['hours'] == _quantity).firstOrNull?['amount'] as int?;
  }

  String get _stayLabel {
    if (_quantity == null) return '';
    if (_kind == 'long_stay') return _quantity == 1 ? '1 day' : '$_quantity days';
    return '$_quantity hours';
  }

  bool get _ready => _type != null && _type!['full'] != true && _quantity != null && _amount != null;

  Future<void> _continue() async {
    if (!_ready) return;
    _daysFocus.unfocus();
    setState(() => _notice = null);
    // The details screen comes back with a notice when the room was taken
    // meanwhile: show it and load the next free rooms.
    final notice = await Navigator.of(context).push<String>(kioskRoute<String>(
      OfferScreen(auth: widget.auth, roomTypeId: _typeId!, kind: _kind, quantity: _quantity!),
    ));
    if (notice != null && mounted) {
      setState(() => _notice = notice);
      await _load();
    }
  }

  // ── Build ────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return KioskFrame(
      title: 'Choose your room',
      subtitle: 'One room is ready in each type. Pick one, then how long you’ll stay.',
      step: 1,
      onBack: () => Navigator.of(context).maybePop(),
      bottom: _loading || _error != null ? null : _bottomBar(),
      body: _body(),
    );
  }

  Widget _body() {
    if (_loading) return Center(child: KeyCardLoader(size: context.k(110)));
    if (_error != null) {
      return Center(
        child: Padding(
          padding: EdgeInsets.all(context.k(24)),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_error!, textAlign: TextAlign.center, style: TextStyle(color: HomiColors.muted, fontSize: context.k(15))),
              SizedBox(height: context.k(16)),
              SizedBox(width: context.k(260), child: KioskButton(label: 'Try again', onPressed: _load, icon: Icons.refresh_rounded)),
            ],
          ),
        ),
      );
    }

    final types = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < _types.length; i++) ...[
          if (i > 0) SizedBox(height: context.k(10)),
          EnterUp(delay: Duration(milliseconds: 50 * i), child: _typeRow(_types[i], i)),
        ],
      ],
    );
    final stay = _type == null || _type!['full'] == true
        ? const SizedBox.shrink()
        : EnterUp(delay: const Duration(milliseconds: 200), child: _stayPanel());
    final pad = EdgeInsets.fromLTRB(context.k(20), context.k(18), context.k(20), context.k(24));

    if (context.kioskWide) {
      return SingleChildScrollView(
        padding: pad,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_notice != null) _noticeCard(),
            Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: types),
            SizedBox(width: context.k(20)),
            Expanded(child: stay),
          ],
        ),
          ],
        ),
      );
    }
    return SingleChildScrollView(
      padding: pad,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [if (_notice != null) _noticeCard(), types, SizedBox(height: context.k(20)), stay],
      ),
    );
  }

  /// The "room just taken" notice, in the warn tone, above the room list.
  Widget _noticeCard() {
    return Padding(
      padding: EdgeInsets.only(bottom: context.k(14)),
      child: EnterUp(
        child: Container(
          padding: EdgeInsets.all(context.k(14)),
          decoration: BoxDecoration(
            color: HomiColors.warn50,
            borderRadius: BorderRadius.circular(context.k(18)),
            border: Border.all(color: HomiColors.warnLine),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.info_outline_rounded, color: HomiColors.warn, size: context.k(22)),
              SizedBox(width: context.k(10)),
              Expanded(
                child: Text(_notice!,
                    style: TextStyle(color: HomiColors.ink, fontSize: context.k(15), height: 1.4, fontWeight: FontWeight.w500)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// A compact, selectable room-type row: picture, name, the ready room and
  /// the lowest price. All of them fit on the first screen.
  Widget _typeRow(Map<String, dynamic> t, int index) {
    final full = t['full'] == true;
    final selected = t['id'] == _typeId;
    final prices = [
      ..._hours(t).map((o) => o['amount'] as int),
      if (_longStay(t) != null) _longStay(t)!['per_day'] as int,
    ];
    final from = prices.isEmpty ? null : prices.reduce((a, b) => a < b ? a : b);
    final room = t['room'] is Map ? (t['room'] as Map)['label'] as String? : null;

    return Semantics(
      button: true,
      selected: selected,
      enabled: !full,
      label: '${t['name']}${full ? ', full' : ''}',
      child: Opacity(
        opacity: full ? 0.55 : 1,
        child: KioskCard(
          selected: selected,
          onTap: full ? null : () => _selectType(t['id'] as int),
          padding: EdgeInsets.all(context.k(12)),
          child: Row(
            children: [
              RoomGlyph(variant: index, size: context.k(60)),
              SizedBox(width: context.k(14)),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(t['name'] as String? ?? '',
                        style: TextStyle(color: HomiColors.ink, fontWeight: FontWeight.w700, fontSize: context.k(18), letterSpacing: -0.3)),
                    SizedBox(height: context.k(3)),
                    if (full)
                      Text('Full right now', style: TextStyle(color: HomiColors.muted, fontSize: context.k(13.5), fontWeight: FontWeight.w600))
                    else if (room != null)
                      Row(
                        children: [
                          Container(
                            width: context.k(7),
                            height: context.k(7),
                            decoration: const BoxDecoration(color: Color(0xFF12B76A), shape: BoxShape.circle),
                          ),
                          SizedBox(width: context.k(6)),
                          Flexible(
                            child: Text(room,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(color: HomiColors.ok, fontSize: context.k(13.5), fontWeight: FontWeight.w600)),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
              if (!full && from != null) ...[
                SizedBox(width: context.k(8)),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text('from', style: TextStyle(color: HomiColors.muted, fontSize: context.k(12))),
                    Text(pesos(from),
                        style: TextStyle(
                            color: HomiColors.ink, fontSize: context.k(16), fontWeight: FontWeight.w700, fontFeatures: tabular)),
                  ],
                ),
              ],
              SizedBox(width: context.k(12)),
              _Radio(on: selected),
            ],
          ),
        ),
      ),
    );
  }

  /// "How long will you stay?": hour tiles two across, then the whole-days row.
  Widget _stayPanel() {
    final t = _type!;
    final hours = _hours(t);
    final long = _longStay(t);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('How long will you stay?',
            style: TextStyle(color: HomiColors.ink, fontSize: context.k(20), fontWeight: FontWeight.w700, letterSpacing: -0.4)),
        SizedBox(height: context.k(12)),
        if (hours.isNotEmpty)
          LayoutBuilder(builder: (context, box) {
            final gap = context.k(10);
            final perRow = box.maxWidth >= context.k(560) ? 4 : 2;
            final w = ((box.maxWidth - gap * (perRow - 1)) / perRow).floorToDouble();
            return Wrap(
              spacing: gap,
              runSpacing: gap,
              children: [
                for (final o in hours)
                  SizedBox(
                    width: w,
                    child: _StayTile(
                      amount: '${o['hours']}',
                      unit: 'hours',
                      price: pesos(o['amount'] as int),
                      selected: _kind == 'hourly' && _quantity == o['hours'],
                      onTap: () => _chooseHours(o['hours'] as int),
                    ),
                  ),
              ],
            );
          }),
        if (long != null) ...[
          SizedBox(height: context.k(10)),
          _daysRow(long),
        ],
      ],
    );
  }

  Widget _daysRow(Map<String, dynamic> long) {
    final on = _kind == 'long_stay';
    final max = long['max_days'] as int;
    final h = context.k(52);
    return KioskCard(
      selected: on,
      onTap: on ? null : () => _setDays(_days),
      padding: EdgeInsets.fromLTRB(context.k(16), context.k(14), context.k(12), context.k(14)),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Stay whole days',
                    style: TextStyle(color: HomiColors.ink, fontSize: context.k(17), fontWeight: FontWeight.w700)),
                SizedBox(height: context.k(2)),
                Text('Up to $max days · ${pesos(long['per_day'] as int)} a day',
                    style: TextStyle(color: HomiColors.muted, fontSize: context.k(13.5), fontFeatures: tabular)),
              ],
            ),
          ),
          _StepButton(icon: Icons.remove_rounded, label: 'Fewer days', size: h, onTap: _days > 1 ? () => _setDays(_days - 1) : null),
          SizedBox(width: context.k(8)),
          SizedBox(
            width: context.k(68),
            height: h,
            child: TextField(
              controller: _daysCtrl,
              focusNode: _daysFocus,
              keyboardType: TextInputType.number,
              textAlign: TextAlign.center,
              textAlignVertical: TextAlignVertical.center,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly, _replaceDays, LengthLimitingTextInputFormatter(3)],
              onTap: _selectAllDays,
              expands: true,
              maxLines: null,
              minLines: null,
              onChanged: (v) {
                final n = int.tryParse(v);
                if (n != null) _setDays(n, fromTyping: true);
              },
              onSubmitted: (_) => _setDays(_days),
              style: TextStyle(color: HomiColors.ink, fontSize: context.k(22), fontWeight: FontWeight.w700, fontFeatures: tabular),
              decoration: InputDecoration(
                isDense: true,
                filled: true,
                fillColor: Colors.white,
                contentPadding: EdgeInsets.zero,
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(context.k(14)),
                  borderSide: const BorderSide(color: HomiColors.lineStrong),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(context.k(14)),
                  borderSide: const BorderSide(color: HomiColors.primary, width: 1.5),
                ),
              ),
            ),
          ),
          SizedBox(width: context.k(8)),
          _StepButton(icon: Icons.add_rounded, label: 'More days', size: h, onTap: _days < max ? () => _setDays(_days + 1) : null),
        ],
      ),
    );
  }

  Widget _bottomBar() {
    final t = _type;
    final amount = _amount;
    final room = t?['room'] is Map ? (t!['room'] as Map)['number'] : null;
    return KioskBottomBar(
      child: Row(
        children: [
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _ready ? '${t!['name']} · $_stayLabel${room != null ? ' · Room $room' : ''}' : 'Pick a room and a stay',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: HomiColors.muted, fontSize: context.k(13)),
                ),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 200),
                  child: Text(
                    amount == null ? '—' : pesos(amount),
                    key: ValueKey(amount),
                    style: TextStyle(
                        color: HomiColors.ink, fontSize: context.k(24), fontWeight: FontWeight.w700, letterSpacing: -0.6, fontFeatures: tabular),
                  ),
                ),
              ],
            ),
          ),
          SizedBox(width: context.k(14)),
          Expanded(child: KioskButton(label: 'Continue', onPressed: _ready ? _continue : null)),
        ],
      ),
    );
  }
}

/// After the guest taps the days box, the first digit they type replaces the
/// number instead of joining it (tap, type 7 → 7, not 17), wherever the caret
/// landed. Deleting works as normal.
class _ReplaceOnFirstType extends TextInputFormatter {
  bool armed = false;

  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    // Caret moves don't count; the first real edit uses up the "replace".
    if (!armed || newValue.text == oldValue.text) return newValue;
    armed = false;
    // A select-all already replaced the number, or the guest deleted: keep it.
    if (newValue.text.length <= oldValue.text.length) return newValue;
    // What was inserted: the new text minus the part it shares with the old
    // text at the front and at the back. Doesn't rely on where the caret is.
    final old = oldValue.text;
    final now = newValue.text;
    var head = 0;
    while (head < old.length && old[head] == now[head]) {
      head++;
    }
    var tail = 0;
    while (tail < old.length - head && old[old.length - 1 - tail] == now[now.length - 1 - tail]) {
      tail++;
    }
    final typed = now.substring(head, now.length - tail);
    if (typed.isEmpty) return newValue;
    return TextEditingValue(text: typed, selection: TextSelection.collapsed(offset: typed.length));
  }
}

/// The selection mark on a room-type row: an empty ring, or a filled blue dot.
class _Radio extends StatelessWidget {
  const _Radio({required this.on});

  final bool on;

  @override
  Widget build(BuildContext context) {
    final d = context.k(24);
    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      width: d,
      height: d,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: on ? HomiColors.primary : Colors.white,
        border: Border.all(color: on ? HomiColors.primary : HomiColors.lineStrong, width: 1.5),
      ),
      child: on ? Icon(Icons.check_rounded, color: Colors.white, size: d * 0.66) : null,
    );
  }
}

/// A round − / + button for the days.
class _StepButton extends StatelessWidget {
  const _StepButton({required this.icon, required this.label, required this.size, required this.onTap});

  final IconData icon;
  final String label;
  final double size;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      child: PressScale(
        onTap: onTap,
        scale: 0.9,
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: Colors.white,
            shape: BoxShape.circle,
            border: Border.all(color: HomiColors.lineStrong),
          ),
          child: Icon(icon, size: size * 0.46, color: enabled ? HomiColors.ink : HomiColors.lineStrong),
        ),
      ),
    );
  }
}

/// An hours tile: the number large, "hours" beside it, the price below in
/// blue. Selected = the soft blue fill and edge.
class _StayTile extends StatelessWidget {
  const _StayTile({required this.amount, required this.unit, required this.price, required this.selected, required this.onTap});

  final String amount;
  final String unit;
  final String price;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: '$amount $unit, $price',
      child: PressScale(
        onTap: onTap,
        scale: 0.96,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: EdgeInsets.fromLTRB(context.k(16), context.k(12), context.k(12), context.k(12)),
          decoration: BoxDecoration(
            color: selected ? HomiColors.primary50 : Colors.white,
            borderRadius: BorderRadius.circular(context.k(18)),
            border: Border.all(color: selected ? HomiColors.selectLine : HomiColors.lineStrong, width: selected ? 1.5 : 1),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        Text(amount,
                            style: TextStyle(
                                color: HomiColors.ink,
                                fontSize: context.k(26),
                                height: 1.1,
                                fontWeight: FontWeight.w700,
                                letterSpacing: -0.8,
                                fontFeatures: tabular)),
                        SizedBox(width: context.k(4)),
                        Text(unit, style: TextStyle(color: HomiColors.muted, fontSize: context.k(14), fontWeight: FontWeight.w500)),
                      ],
                    ),
                    SizedBox(height: context.k(2)),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(price,
                          style: TextStyle(
                              color: HomiColors.primary, fontSize: context.k(15), fontWeight: FontWeight.w700, fontFeatures: tabular)),
                    ),
                  ],
                ),
              ),
              _Radio(on: selected),
            ],
          ),
        ),
      ),
    );
  }
}
