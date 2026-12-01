import 'dart:async';

import 'package:flutter/material.dart';

import '../../api/api_client.dart';
import '../../api/housekeeping_api.dart';
import '../../state/auth_store.dart';
import '../../theme.dart';
import '../../util/fmt.dart';
import '../../widgets/homi.dart';
import '../../widgets/kiosk_art.dart';
import '../../widgets/kiosk_ui.dart';
import 'cleaning_screen.dart';
import 'roomboy_shell.dart';
import 'roomboy_ui.dart';

/// The roomboy's queue (web screen 32): a blue header with who's on and a hero
/// card — the room being cleaned now, or how many wait — then who else is
/// cleaning, then the rooms to clean, most urgent first. Tap Start to begin;
/// the room in progress opens the cleaning screen. Refreshes itself.
class HousekeepingQueueScreen extends StatefulWidget {
  const HousekeepingQueueScreen({super.key, required this.auth});

  final AuthStore auth;

  @override
  State<HousekeepingQueueScreen> createState() => _HousekeepingQueueScreenState();
}

class _HousekeepingQueueScreenState extends State<HousekeepingQueueScreen> {
  late final HousekeepingApi _api = HousekeepingApi(ApiClient(), widget.auth.token!);
  Map<String, dynamic>? _data;
  String? _error;
  bool _loading = true;
  String? _busyLabel;
  Timer? _poll;
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _load();
    // Every 20 s, like the web phone: each load is the heartbeat that keeps
    // this housekeeper counted as online (and lets the next room start).
    _poll = Timer.periodic(const Duration(seconds: 20), (_) {
      if (mounted && _busyLabel == null) _load(quiet: true);
    });
    // Keeps "12 min" on the hero card moving.
    _tick = Timer.periodic(const Duration(seconds: 20), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _poll?.cancel();
    _tick?.cancel();
    super.dispose();
  }

  Future<void> _load({bool quiet = false}) async {
    if (!quiet) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final data = await _api.queue();
      if (mounted) {
        setState(() {
          _data = data;
          _error = null;
        });
      }
    } on ApiException catch (e) {
      if (mounted && !quiet) setState(() => _error = e.message);
    } finally {
      if (mounted && !quiet) setState(() => _loading = false);
    }
  }

  Future<void> _open(int taskId, String room, {required bool alreadyStarted}) async {
    if (!alreadyStarted) {
      setState(() => _busyLabel = 'Starting Room $room…');
      try {
        await _api.start(taskId);
      } on ApiException catch (e) {
        if (mounted) {
          setState(() => _busyLabel = null);
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
          await _load(quiet: true);
        }
        return;
      }
      if (!mounted) return;
      setState(() => _busyLabel = null);
    }
    await Navigator.of(context).push(kioskRoute<void>(CleaningScreen(auth: widget.auth, taskId: taskId)));
    await _load(quiet: true);
  }

  String get _name => _data?['user_name'] as String? ?? widget.auth.user?.name ?? 'Housekeeping';

  @override
  Widget build(BuildContext context) {
    return BusyOverlay(
      busy: _busyLabel != null,
      label: _busyLabel ?? '',
      child: Scaffold(
        backgroundColor: HomiColors.bg,
        body: RefreshIndicator(
          onRefresh: _load,
          edgeOffset: 120,
          child: ListView(
            padding: const EdgeInsets.only(bottom: RoomboyShell.navClearance),
            children: [
              _header(),
              if (_loading && _data == null)
                const Padding(padding: EdgeInsets.only(top: 80), child: Center(child: KeyCardLoader(size: 110)))
              else if (_error != null)
                _ErrorState(message: _error!, onRetry: _load)
              else
                ..._body(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _header() {
    final floors = _data?['floors'] as String?;
    final online = _data?['online'] as int?;
    return RoomboyHeader(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              HeaderAvatar(name: _name),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${greeting()},', style: TextStyle(color: Colors.white.withValues(alpha: 0.8), fontSize: 13.5)),
                    Text(_name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w700, letterSpacing: -0.3)),
                  ],
                ),
              ),
              HeaderIconButton(icon: Icons.refresh_rounded, label: 'Refresh', onTap: _loading ? null : _load),
              const SizedBox(width: 8),
              HeaderIconButton(
                icon: Icons.logout_rounded,
                label: 'Sign out',
                onTap: () => confirmSignOut(context, name: _name.split(' ').first, onSignOut: widget.auth.logout),
              ),
            ],
          ),
          if (floors != null || online != null) ...[
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (floors != null) _chip(Icons.layers_outlined, floors),
                if (online != null) _chip(Icons.people_alt_outlined, '$online on duty'),
              ],
            ),
          ],
          const SizedBox(height: 16),
          EnterUp(child: _hero()),
        ],
      ),
    );
  }

  Widget _chip(IconData icon, String text) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(10)),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 15, color: Colors.white),
            const SizedBox(width: 6),
            Text(text, style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600)),
          ],
        ),
      );

  /// The white card inside the header: the clean in progress, or the day's count.
  Widget _hero() {
    final current = _data?['current'] as Map<String, dynamic>?;
    final tasks = (_data?['tasks'] as List<dynamic>? ?? const []).cast<Map<String, dynamic>>();
    final urgent = tasks.where((t) => t['urgent'] == true).length;

    if (current != null) {
      final started = current['started_at'] as String?;
      final mins = minutesSince(started);
      return KioskCard(
        onTap: () => _open(current['id'] as int, '${current['room']}', alreadyStarted: true),
        padding: const EdgeInsets.all(18),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      PulseDot(color: HomiColors.clean, size: 8),
                      SizedBox(width: 2),
                      Text('CLEANING NOW',
                          style: TextStyle(color: HomiColors.cleanInk, fontSize: 11.5, fontWeight: FontWeight.w700, letterSpacing: 1.1)),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text('Room ${current['room']}',
                      style: const TextStyle(color: HomiColors.ink, fontSize: 30, fontWeight: FontWeight.w700, letterSpacing: -1, height: 1.1)),
                  const SizedBox(height: 6),
                  Text(started == null ? 'Tap to finish' : '$mins min · started ${timeOf(started)}',
                      style: const TextStyle(color: HomiColors.muted, fontSize: 14, fontFeatures: tabular)),
                  const SizedBox(height: 2),
                  const Text('Finish it before starting another',
                      style: TextStyle(color: HomiColors.cleanInk, fontSize: 13, fontWeight: FontWeight.w600)),
                ],
              ),
            ),
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: HomiColors.clean,
                shape: BoxShape.circle,
                boxShadow: [BoxShadow(color: HomiColors.clean.withValues(alpha: 0.35), blurRadius: 16, offset: const Offset(0, 6))],
              ),
              child: const Icon(Icons.arrow_forward_rounded, color: Colors.white, size: 26),
            ),
          ],
        ),
      );
    }

    return KioskCard(
      padding: const EdgeInsets.fromLTRB(18, 14, 8, 14),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('TO CLEAN', style: TextStyle(color: HomiColors.muted, fontSize: 11.5, fontWeight: FontWeight.w700, letterSpacing: 1.1)),
                const SizedBox(height: 2),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Text('${tasks.length}',
                        style: const TextStyle(color: HomiColors.ink, fontSize: 40, fontWeight: FontWeight.w700, letterSpacing: -1.4, fontFeatures: tabular)),
                    const SizedBox(width: 6),
                    Text(tasks.length == 1 ? 'room' : 'rooms', style: const TextStyle(color: HomiColors.muted, fontSize: 15)),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  tasks.isEmpty ? 'Nothing waiting' : (urgent > 0 ? '$urgent urgent · start at the top' : 'Start at the top of the list'),
                  style: TextStyle(color: urgent > 0 ? HomiColors.bad : HomiColors.muted, fontSize: 13.5, fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ),
          const CleaningCartArt(size: 104),
        ],
      ),
    );
  }

  List<Widget> _body() {
    final tasks = (_data?['tasks'] as List<dynamic>? ?? const []).cast<Map<String, dynamic>>();
    final others = (_data?['others'] as List<dynamic>? ?? const []).cast<Map<String, dynamic>>();

    if (tasks.isEmpty && others.isEmpty && _data?['current'] == null) {
      return [const _EmptyState()];
    }

    return [
      if (others.isNotEmpty) ...[
        const Padding(padding: EdgeInsets.fromLTRB(20, 24, 20, 12), child: SectionTitle('Others cleaning')),
        SizedBox(
          height: 92,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 20),
            itemCount: others.length,
            separatorBuilder: (_, __) => const SizedBox(width: 10),
            itemBuilder: (_, i) => EnterUp(delay: Duration(milliseconds: 60 * i), child: _otherCard(others[i])),
          ),
        ),
      ],
      if (tasks.isNotEmpty) ...[
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 12),
          child: SectionTitle('To clean', count: tasks.length, trailing: 'Most urgent first'),
        ),
        for (var i = 0; i < tasks.length; i++)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
            child: EnterUp(delay: Duration(milliseconds: 40 * i), child: _taskCard(tasks[i])),
          ),
      ],
    ];
  }

  Widget _otherCard(Map<String, dynamic> o) {
    final by = o['by'] as String? ?? '';
    return Container(
      width: 180,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: HomiColors.line),
      ),
      child: Row(
        children: [
          InitialsAvatar(name: by, size: 40),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Room ${o['room']}', style: const TextStyle(color: HomiColors.ink, fontSize: 15.5, fontWeight: FontWeight.w700)),
                const SizedBox(height: 2),
                Text(
                  '${by.split(' ').first}${o['started_at'] != null ? ' · ${timeOf(o['started_at'] as String?)}' : ''}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: HomiColors.muted, fontSize: 12.5),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// "45 m", "2 h", "2 h 5 m".
  String _duration(int minutes) {
    final h = minutes ~/ 60;
    final m = minutes % 60;
    if (h == 0) return '$m m';
    return m == 0 ? '$h h' : '$h h $m m';
  }

  /// The task's detail line without the room type in front — the type is
  /// already the card's title ("Standard · checked out 3:03 PM" → "Checked out 3:03 PM").
  String _detail(Map<String, dynamic> t) {
    var d = t['detail'] as String? ?? '';
    final type = t['type'] as String?;
    if (type != null && d.startsWith('$type · ')) d = d.substring(type.length + 3);
    return d.isEmpty ? d : d[0].toUpperCase() + d.substring(1);
  }

  Widget _taskCard(Map<String, dynamic> t) {
    final urgent = t['urgent'] == true;
    final startable = t['startable'] == true;
    final nextInLine = t['next_in_line'] == true;
    final waiting = t['tone'] == 'warn';
    final waitMins = t['waiting_minutes'] as int?;
    final room = '${t['room']}';
    final (Color, Color, String)? status = urgent
        ? (HomiColors.bad, HomiColors.bad50, 'Urgent')
        : waiting
            ? (HomiColors.warn, HomiColors.warn50, 'Waiting')
            : null;

    return Opacity(
      opacity: startable ? 1 : 0.6,
      child: KioskCard(
        onTap: startable ? () => _open(t['id'] as int, room, alreadyStarted: false) : null,
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            // The room number, large, on a tinted tile.
            Container(
              width: 60,
              height: 60,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: status?.$2 ?? HomiColors.primary50,
                borderRadius: BorderRadius.circular(18),
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: Text(room,
                      style: TextStyle(
                        color: status?.$1 ?? HomiColors.primaryInk,
                        fontWeight: FontWeight.w800,
                        fontSize: 20,
                        letterSpacing: -0.5,
                        fontFeatures: tabular,
                      )),
                ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${t['type'] ?? 'Room $room'}',
                      style: const TextStyle(color: HomiColors.ink, fontWeight: FontWeight.w700, fontSize: 16.5)),
                  const SizedBox(height: 2),
                  Text(_detail(t),
                      maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: HomiColors.muted, fontSize: 13.5, height: 1.3)),
                  if (waitMins != null || status != null) ...[
                    const SizedBox(height: 4),
                    // How long it has waited, like the web card: "Urgent · 2 h 5 m" / "45 m waiting".
                    Row(
                      children: [
                        Icon(Icons.schedule_rounded, size: 14, color: status?.$1 ?? HomiColors.muted),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            waitMins == null
                                ? status!.$3
                                : urgent
                                    ? 'Urgent · ${_duration(waitMins)}'
                                    : '${_duration(waitMins)} waiting',
                            style: TextStyle(color: status?.$1 ?? HomiColors.muted, fontSize: 13, fontWeight: FontWeight.w600, fontFeatures: tabular),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 8),
            if (startable)
              Container(
                height: 40,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(colors: [Color(0xFF0A8BDB), HomiColors.primary]),
                  borderRadius: BorderRadius.circular(14),
                  boxShadow: [BoxShadow(color: HomiColors.primary.withValues(alpha: 0.25), blurRadius: 10, offset: const Offset(0, 4))],
                ),
                child: const Text('Start', style: TextStyle(color: Colors.white, fontSize: 14.5, fontWeight: FontWeight.w700)),
              )
            else if (nextInLine)
              // Only the first room that can't start yet says so; the rest are just dimmed.
              const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.lock_outline_rounded, size: 15, color: HomiColors.faint),
                  SizedBox(width: 4),
                  Text('Next in line', style: TextStyle(color: HomiColors.faint, fontSize: 13, fontWeight: FontWeight.w600)),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) => const Padding(
        padding: EdgeInsets.only(top: 32),
        child: Column(
          children: [
            AllClearArt(size: 180),
            SizedBox(height: 8),
            Text('All rooms are clean', style: TextStyle(color: HomiColors.ink, fontWeight: FontWeight.w700, fontSize: 20)),
            SizedBox(height: 4),
            Text('New rooms show up here as soon as\na guest checks out.',
                textAlign: TextAlign.center, style: TextStyle(color: HomiColors.muted, fontSize: 14.5, height: 1.4)),
          ],
        ),
      );
}

class _ErrorState extends StatelessWidget {
  const _ErrorState({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(24, 40, 24, 0),
        child: KioskCard(
          padding: const EdgeInsets.all(24),
          child: Column(
            children: [
              const Icon(Icons.wifi_off_rounded, size: 36, color: HomiColors.faint),
              const SizedBox(height: 10),
              const Text('Can’t load the queue', style: TextStyle(color: HomiColors.ink, fontWeight: FontWeight.w700, fontSize: 17)),
              const SizedBox(height: 4),
              Text(message, textAlign: TextAlign.center, style: const TextStyle(color: HomiColors.muted, fontSize: 14)),
              const SizedBox(height: 16),
              KioskButton(label: 'Try again', icon: Icons.refresh_rounded, onPressed: onRetry),
            ],
          ),
        ),
      );
}
