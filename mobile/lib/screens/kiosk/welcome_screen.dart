import 'dart:async';

import 'package:flutter/material.dart';

import '../../api/api_client.dart';
import '../../api/kiosk_api.dart';
import '../../state/auth_store.dart';
import '../../theme.dart';
import '../../widgets/homi.dart';
import '../../widgets/kiosk_art.dart';
import '../../widgets/kiosk_ui.dart';
import 'pick_room_screen.dart';

/// Kiosk welcome (screen 27): the lobby's attract screen. The hotel scene, the
/// hotel's name, how many rooms are free right now (kept live), one big
/// "Get a room" and the house rules. Runs portrait on the K2, landscape on a
/// tablet, or on a phone.
class KioskWelcomeScreen extends StatefulWidget {
  const KioskWelcomeScreen({super.key, required this.auth});

  final AuthStore auth;

  @override
  State<KioskWelcomeScreen> createState() => _KioskWelcomeScreenState();
}

class _KioskWelcomeScreenState extends State<KioskWelcomeScreen> {
  late final KioskApi _api = KioskApi(ApiClient(), widget.auth.token!);
  Map<String, dynamic>? _data;
  bool _loading = true;
  bool _checking = false;
  Timer? _poll;
  Timer? _clock;
  DateTime _now = DateTime.now();

  @override
  void initState() {
    super.initState();
    _load();
    _clock = Timer.periodic(const Duration(seconds: 20), (_) => setState(() => _now = DateTime.now()));
    KioskStatus.offline.addListener(_offlineChanged);
  }

  /// Another kiosk screen lost the server and sent us back here: show the
  /// offline screen and start retrying straight away.
  void _offlineChanged() {
    if (!mounted) return;
    setState(() {});
    if (KioskStatus.offline.value) _schedulePoll(3);
  }

  @override
  void dispose() {
    KioskStatus.offline.removeListener(_offlineChanged);
    _poll?.cancel();
    _clock?.cancel();
    super.dispose();
  }

  Future<void> _load({bool quiet = false}) async {
    if (!quiet) setState(() => _loading = true);
    try {
      final data = await _api.welcome();
      if (!mounted) return;
      setState(() => _data = data);
      KioskStatus.offline.value = false;
      _schedulePoll(data['poll']);
    } on ApiException {
      // Any failure reads as offline (31b); keep trying every 10 s.
      KioskStatus.offline.value = true;
      _schedulePoll(10);
    } finally {
      if (mounted && !quiet) setState(() => _loading = false);
    }
  }

  /// "Check again" on the no-rooms screen: ask now.
  Future<void> _checkAgain() async {
    setState(() => _checking = true);
    await _load(quiet: true);
    if (mounted) setState(() => _checking = false);
  }

  /// Keeps "N rooms free now" live at the interval the server asks for (20 s),
  /// and is the reconnect loop while offline.
  void _schedulePoll(Object? seconds) {
    _poll?.cancel();
    final s = seconds is int && seconds > 0 ? seconds : 20;
    _poll = Timer(Duration(seconds: s), () {
      if (mounted) _load(quiet: true);
    });
  }

  void _start() => Navigator.of(context).push(kioskRoute<void>(PickRoomScreen(auth: widget.auth)));

  @override
  Widget build(BuildContext context) {
    final offline = KioskStatus.offline.value;
    final free = _data?['free'];
    final noRooms = _data != null && !(free is int && free > 0);

    final Widget body;
    Widget? bar;
    if (offline) {
      body = const _OfflinePanel();
    } else if (_loading && _data == null) {
      body = Center(child: KeyCardLoader(size: context.k(120)));
    } else if (noRooms) {
      body = const _NoRoomsPanel();
      bar = _bottomAction(KioskButton(label: 'Check again', icon: Icons.refresh_rounded, onPressed: _checking ? null : _checkAgain));
    } else {
      body = _content();
      bar = _bottomAction(KioskButton(label: 'Get a room', onPressed: _start));
    }

    return Scaffold(
      backgroundColor: HomiColors.bg,
      body: KioskBackground(
        wash: 0.62,
        child: SafeArea(
          child: Column(
            children: [
              _topBar(),
              Expanded(
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 300),
                  child: KeyedSubtree(key: ValueKey('$offline$noRooms${_data == null}'), child: body),
                ),
              ),
              if (bar != null) bar,
            ],
          ),
        ),
      ),
    );
  }

  /// The screen's one action, pinned to the bottom where a guest's hand lands first.
  Widget _bottomAction(Widget button) {
    return EnterUp(
      delay: const Duration(milliseconds: 280),
      child: Padding(
        padding: EdgeInsets.fromLTRB(context.k(24), context.k(8), context.k(24), context.k(20)),
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: context.kioskWide ? context.k(520) : context.k(560)),
            child: button,
          ),
        ),
      ),
    );
  }

  Widget _topBar() {
    return Padding(
      padding: EdgeInsets.fromLTRB(context.k(24), context.k(14), context.k(12), 0),
      child: Row(
        children: [
          HomiLogo(size: context.k(26)),
          const Spacer(),
          Text(_clockLabel(_now),
              style: TextStyle(color: HomiColors.text, fontSize: context.k(15), fontWeight: FontWeight.w500, fontFeatures: tabular)),
          SizedBox(width: context.k(4)),
          // Staff only: a long press signs the device out, so a guest's tap can't.
          Tooltip(
            message: 'Staff: press and hold to sign out',
            child: GestureDetector(
              onLongPress: widget.auth.logout,
              child: Padding(
                padding: EdgeInsets.all(context.k(12)),
                child: Icon(Icons.more_vert_rounded, color: HomiColors.faint, size: context.k(22)),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _content() {
    const scene = EnterUp(child: HotelScene());
    final text = _textBlock();
    if (context.kioskWide) {
      return Padding(
        padding: EdgeInsets.symmetric(horizontal: context.k(32)),
        child: Row(
          children: [
            Expanded(flex: 6, child: Padding(padding: EdgeInsets.all(context.k(24)), child: scene)),
            SizedBox(width: context.k(24)),
            Expanded(flex: 5, child: Center(child: SingleChildScrollView(child: text))),
          ],
        ),
      );
    }
    return LayoutBuilder(
      builder: (context, box) => SingleChildScrollView(
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: box.maxHeight),
          child: Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: context.k(560)),
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: context.k(24)),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    SizedBox(height: (box.maxHeight * 0.42).clamp(200.0, 620.0), child: scene),
                    SizedBox(height: context.k(8)),
                    text,
                    SizedBox(height: context.k(24)),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _textBlock() {
    final rules = (_data?['rules'] as List<dynamic>? ?? const []).cast<String>();
    final free = _data?['free'];
    final hasRooms = free is int && free > 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        EnterUp(
          delay: const Duration(milliseconds: 150),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Welcome to', style: TextStyle(color: HomiColors.muted, fontSize: context.k(18), fontWeight: FontWeight.w500)),
              SizedBox(height: context.k(4)),
              Text(
                _data?['hotel'] as String? ?? 'our hotel',
                style: TextStyle(
                  color: HomiColors.ink,
                  fontSize: context.k(42),
                  height: 1.04,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -1.6,
                ),
              ),
              SizedBox(height: context.k(14)),
              Row(
                children: [
                  if (hasRooms)
                    PulseDot(color: const Color(0xFF12B76A), size: context.k(9))
                  else
                    Padding(
                      padding: EdgeInsets.all(context.k(6)),
                      child: Icon(Icons.do_not_disturb_on_outlined, size: context.k(16), color: HomiColors.muted),
                    ),
                  SizedBox(width: context.k(4)),
                  Text(
                    hasRooms ? (free == 1 ? '1 room free now' : '$free rooms free now') : 'No rooms free right now',
                    style: TextStyle(
                      color: hasRooms ? HomiColors.ok : HomiColors.muted,
                      fontSize: context.k(16),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        if (rules.isNotEmpty) ...[
          SizedBox(height: context.k(20)),
          EnterUp(
            delay: const Duration(milliseconds: 400),
            child: KioskCard(
              padding: EdgeInsets.fromLTRB(context.k(20), context.k(18), context.k(20), context.k(12)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('House rules',
                      style: TextStyle(color: HomiColors.ink, fontWeight: FontWeight.w700, fontSize: context.k(16))),
                  SizedBox(height: context.k(6)),
                  for (final rule in rules) _rule(rule),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _rule(String text) => Padding(
        padding: EdgeInsets.symmetric(vertical: context.k(6)),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: context.k(24),
              height: context.k(24),
              decoration: BoxDecoration(color: HomiColors.primary50, borderRadius: BorderRadius.circular(context.k(8))),
              child: Icon(Icons.check_rounded, size: context.k(15), color: HomiColors.primary),
            ),
            SizedBox(width: context.k(12)),
            Expanded(
              child: Padding(
                padding: EdgeInsets.only(top: context.k(2)),
                child: Text(text, style: TextStyle(color: HomiColors.text, fontSize: context.k(15), height: 1.4)),
              ),
            ),
          ],
        ),
      );

  static const _days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  static const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

  String _clockLabel(DateTime t) {
    final h = t.hour % 12 == 0 ? 12 : t.hour % 12;
    final m = t.minute.toString().padLeft(2, '0');
    return '${_days[t.weekday - 1]} ${t.day} ${_months[t.month - 1]} · $h:$m ${t.hour < 12 ? 'AM' : 'PM'}';
  }
}

/// The kiosk is offline (31b): no input, just the message and a "trying to
/// reconnect" line; the welcome screen comes back by itself on the first answer.
class _OfflinePanel extends StatelessWidget {
  const _OfflinePanel();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: EdgeInsets.all(context.k(28)),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: context.k(460)),
          child: Semantics(
            liveRegion: true,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: context.k(96),
                  height: context.k(96),
                  decoration: BoxDecoration(color: HomiColors.bad50, borderRadius: BorderRadius.circular(context.k(30))),
                  child: Icon(Icons.wifi_off_rounded, size: context.k(46), color: HomiColors.bad),
                ),
                SizedBox(height: context.k(20)),
                Text('The kiosk is offline',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: HomiColors.ink, fontSize: context.k(28), fontWeight: FontWeight.w700, letterSpacing: -0.6)),
                SizedBox(height: context.k(8)),
                Text('Please check in at the front desk. We are sorry for the trouble.',
                    textAlign: TextAlign.center, style: TextStyle(color: HomiColors.muted, fontSize: context.k(16), height: 1.45)),
                SizedBox(height: context.k(22)),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    PulseDot(color: HomiColors.warn, size: context.k(8)),
                    Text('Trying to reconnect…',
                        style: TextStyle(color: HomiColors.warn, fontSize: context.k(15), fontWeight: FontWeight.w600)),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// No rooms free in any type (31): the hotel scene and the message. "Check
/// again" asks now, and the 20 s poll brings the welcome back by itself.
class _NoRoomsPanel extends StatelessWidget {
  const _NoRoomsPanel();

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) => SingleChildScrollView(
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: box.maxHeight),
          child: Center(
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: context.k(28)),
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: context.k(520)),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(height: (box.maxHeight * 0.34).clamp(180.0, 480.0), child: const HotelScene()),
                    SizedBox(height: context.k(12)),
                    Text('All rooms are taken right now',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            color: HomiColors.ink, fontSize: context.k(28), fontWeight: FontWeight.w700, letterSpacing: -0.6, height: 1.15)),
                    SizedBox(height: context.k(10)),
                    Text('Rooms open up as guests leave and cleaning finishes. Please ask the front desk for the next available room.',
                        textAlign: TextAlign.center, style: TextStyle(color: HomiColors.muted, fontSize: context.k(16), height: 1.45)),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
