import 'package:flutter/material.dart';

import '../../api/api_client.dart';
import '../../api/housekeeping_api.dart';
import '../../state/auth_store.dart';
import '../../theme.dart';
import '../../util/fmt.dart';
import '../../widgets/kiosk_art.dart';
import '../../widgets/kiosk_ui.dart';
import 'roomboy_shell.dart';
import 'roomboy_ui.dart';

/// "My cleans today" (web screen 34): the roomboy's own record for the day —
/// rooms done, the average time and how many were late on three stat cards in
/// the header, then each finished clean on a timeline.
class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key, required this.auth});

  final AuthStore auth;

  @override
  State<HistoryScreen> createState() => HistoryScreenState();
}

class HistoryScreenState extends State<HistoryScreen> {
  late final HousekeepingApi _api = HousekeepingApi(ApiClient(), widget.auth.token!);
  Map<String, dynamic>? _data;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await _api.history();
      if (mounted) setState(() => _data = data);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  static const _days = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
  static const _months = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];

  @override
  Widget build(BuildContext context) {
    final cleans = (_data?['cleans'] as List<dynamic>? ?? const []).cast<Map<String, dynamic>>();
    final lateNote = _data?['late_note'] as String?;

    return Scaffold(
      backgroundColor: HomiColors.bg,
      body: RefreshIndicator(
        onRefresh: load,
        edgeOffset: 120,
        child: ListView(
          padding: const EdgeInsets.only(bottom: RoomboyShell.navClearance),
          children: [
            _header(),
            if (_loading && _data == null)
              const Padding(padding: EdgeInsets.only(top: 60), child: Center(child: KeyCardLoader(size: 100)))
            else if (_error != null)
              Padding(
                padding: const EdgeInsets.all(32),
                child: Text(_error!, textAlign: TextAlign.center, style: const TextStyle(color: HomiColors.muted)),
              )
            else if (cleans.isEmpty)
              const _Empty()
            else ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 24, 20, 14),
                child: SectionTitle('Today', count: cleans.length, trailing: 'Latest first'),
              ),
              for (var i = 0; i < cleans.length; i++)
                EnterUp(
                  delay: Duration(milliseconds: 40 * i),
                  child: _timelineRow(cleans[i], first: i == 0, last: i == cleans.length - 1),
                ),
              if (lateNote != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(Icons.info_outline_rounded, size: 17, color: HomiColors.faint),
                      const SizedBox(width: 8),
                      Expanded(child: Text(lateNote, style: const TextStyle(color: HomiColors.muted, fontSize: 13.5, height: 1.4))),
                    ],
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _header() {
    // The server's business date (Asia/Manila), not the phone's clock.
    final now = DateTime.tryParse('${_data?['date'] ?? ''}') ?? DateTime.now();
    final count = _data?['count'] as int? ?? 0;
    final late = _data?['late'] as int? ?? 0;
    final avg = _data?['average_minutes'] as int?;
    return RoomboyHeader(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('My cleans', style: TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w700, letterSpacing: -0.8)),
                    Text('${_days[now.weekday - 1]}, ${now.day} ${_months[now.month - 1]}',
                        style: TextStyle(color: Colors.white.withValues(alpha: 0.8), fontSize: 14)),
                  ],
                ),
              ),
              HeaderIconButton(icon: Icons.refresh_rounded, label: 'Refresh', onTap: _loading ? null : load),
            ],
          ),
          const SizedBox(height: 18),
          EnterUp(
            child: Row(
              children: [
                Expanded(child: _stat(Icons.bed_outlined, HomiColors.primary, HomiColors.primary50, '$count', null, 'Rooms done')),
                const SizedBox(width: 10),
                Expanded(child: _stat(Icons.timer_outlined, HomiColors.cleanInk, HomiColors.clean50, avg == null ? '—' : '$avg', avg == null ? null : 'min', 'Average')),
                const SizedBox(width: 10),
                Expanded(
                  child: _stat(Icons.schedule_rounded, late > 0 ? HomiColors.bad : HomiColors.ok, late > 0 ? HomiColors.bad50 : HomiColors.ok50,
                      '$late', null, 'Late'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _stat(IconData icon, Color tone, Color soft, String value, String? unit, String label) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: const [BoxShadow(color: Color(0x1A0B3B66), blurRadius: 18, offset: Offset(0, 8))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(color: soft, borderRadius: BorderRadius.circular(11)),
            child: Icon(icon, color: tone, size: 19),
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(value,
                  style: TextStyle(
                      color: label == 'Late' && value != '0' ? HomiColors.bad : HomiColors.ink,
                      fontSize: 26,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.8,
                      fontFeatures: tabular)),
              if (unit != null) ...[
                const SizedBox(width: 3),
                Text(unit, style: const TextStyle(color: HomiColors.muted, fontSize: 13)),
              ],
            ],
          ),
          Text(label, style: const TextStyle(color: HomiColors.muted, fontSize: 12.5, fontWeight: FontWeight.w500)),
        ],
      ),
    );
  }

  /// One finished clean: the time on the left, a dot on the line, the card.
  Widget _timelineRow(Map<String, dynamic> c, {required bool first, required bool last}) {
    final took = c['took_minutes'] as int?;
    final late = c['late'] == true;
    final problem = c['problem'] == true;
    final tone = late ? HomiColors.bad : (problem ? HomiColors.warn : HomiColors.ok);
    final (String, IconData) badge = late
        ? ('Late', Icons.schedule_rounded)
        : problem
            ? ('Problem', Icons.build_outlined)
            : ('Ready', Icons.check_rounded);

    return IntrinsicHeight(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              width: 62,
              child: Padding(
                padding: const EdgeInsets.only(top: 22),
                child: Text(timeOf(c['finished_at'] as String?),
                    style: const TextStyle(color: HomiColors.muted, fontSize: 12.5, fontWeight: FontWeight.w600, fontFeatures: tabular)),
              ),
            ),
            // The line and its dot.
            SizedBox(
              width: 22,
              child: Stack(
                alignment: Alignment.topCenter,
                children: [
                  Positioned(
                    top: first ? 26 : 0,
                    bottom: last ? null : 0,
                    height: last ? 26 : null,
                    child: Container(width: 2, color: HomiColors.line),
                  ),
                  Positioned(
                    top: 20,
                    child: Container(
                      width: 13,
                      height: 13,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        shape: BoxShape.circle,
                        border: Border.all(color: tone, width: 3),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: KioskCard(
                  padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Room ${c['room']}',
                                style: const TextStyle(color: HomiColors.ink, fontWeight: FontWeight.w700, fontSize: 16, fontFeatures: tabular)),
                            const SizedBox(height: 2),
                            Text(took == null ? 'Time not recorded' : 'Took $took min',
                                style: const TextStyle(color: HomiColors.muted, fontSize: 13.5, fontFeatures: tabular)),
                          ],
                        ),
                      ),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(badge.$2, size: 16, color: tone),
                          const SizedBox(width: 4),
                          Text(badge.$1, style: TextStyle(color: tone, fontSize: 13.5, fontWeight: FontWeight.w700)),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty();

  @override
  Widget build(BuildContext context) => const Padding(
        padding: EdgeInsets.only(top: 36),
        child: Column(
          children: [
            CleaningCartArt(size: 150),
            SizedBox(height: 8),
            Text('No rooms cleaned yet today', style: TextStyle(color: HomiColors.ink, fontWeight: FontWeight.w700, fontSize: 18)),
            SizedBox(height: 4),
            Text('Finished rooms show up here.', style: TextStyle(color: HomiColors.muted, fontSize: 14.5)),
          ],
        ),
      );
}
