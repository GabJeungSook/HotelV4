import 'dart:async';

import 'package:flutter/material.dart';

import '../../api/api_client.dart';
import '../../api/housekeeping_api.dart';
import '../../state/auth_store.dart';
import '../../theme.dart';
import '../../util/fmt.dart';
import '../../widgets/kiosk_art.dart';
import '../../widgets/kiosk_ui.dart';
import 'roomboy_ui.dart';

/// Cleaning in progress (web screen 33): an orange header — orange marks a
/// cleaning in progress in the app — with a live timer ring against the
/// target, the checklist, and the two outcomes: ready, or a problem with a note.
class CleaningScreen extends StatefulWidget {
  const CleaningScreen({super.key, required this.auth, required this.taskId});

  final AuthStore auth;
  final int taskId;

  @override
  State<CleaningScreen> createState() => _CleaningScreenState();
}

class _CleaningScreenState extends State<CleaningScreen> {
  late final HousekeepingApi _api = HousekeepingApi(ApiClient(), widget.auth.token!);
  Map<String, dynamic>? _data;
  final Set<int> _ticked = {};
  bool _loading = true;
  bool _busy = false;
  String? _done; // the success message, once finished as ready
  String? _error;
  Timer? _ticker;

  Map<String, dynamic>? get _task => _data?['task'] as Map<String, dynamic>?;

  @override
  void initState() {
    super.initState();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
    _load();
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final data = await _api.task(widget.taskId);
      if (mounted) setState(() => _data = data);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _finish({required bool ready, String? note}) async {
    setState(() => _busy = true);
    try {
      final res = await _api.finish(widget.taskId, ready: ready, problemNote: note);
      if (!mounted) return;
      final message = res['message'] as String? ?? 'Saved.';
      if (ready) {
        // A moment to enjoy it, then back to the queue.
        setState(() {
          _busy = false;
          _done = message;
        });
        await Future<void>.delayed(const Duration(milliseconds: 1700));
        if (mounted) Navigator.of(context).pop();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
        Navigator.of(context).pop();
      }
    } on ApiException catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
      }
    }
  }

  Future<void> _reportProblem() async {
    final controller = TextEditingController();
    final note = await showRoomboySheet<String>(
      context,
      builder: (context) => StatefulBuilder(
        builder: (context, setSheet) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(color: HomiColors.warn50, borderRadius: BorderRadius.circular(14)),
                  child: const Icon(Icons.build_outlined, color: HomiColors.warn, size: 22),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Text('Report a problem', style: TextStyle(color: HomiColors.ink, fontSize: 20, fontWeight: FontWeight.w700)),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text('Room ${_task?['room']} goes to Maintenance instead of Available. An admin returns it when it is fixed.',
                style: const TextStyle(color: HomiColors.muted, fontSize: 14.5, height: 1.4)),
            const SizedBox(height: 16),
            TextField(
              controller: controller,
              autofocus: true,
              maxLength: 255,
              maxLines: 3,
              onChanged: (_) => setSheet(() {}),
              style: const TextStyle(color: HomiColors.ink, fontSize: 16),
              decoration: InputDecoration(
                hintText: 'What is wrong? e.g. aircon not cooling',
                filled: true,
                fillColor: HomiColors.bg,
                enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
                focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16), borderSide: const BorderSide(color: HomiColors.warn, width: 1.5)),
              ),
            ),
            const SizedBox(height: 8),
            KioskButton(
              label: 'Send to maintenance',
              icon: Icons.send_rounded,
              onPressed: controller.text.trim().isEmpty ? null : () => Navigator.pop(context, controller.text.trim()),
            ),
            const SizedBox(height: 10),
            SoftButton(label: 'Cancel', icon: Icons.close_rounded, onPressed: () => Navigator.pop(context)),
          ],
        ),
      ),
    );
    if (note != null && note.isNotEmpty) await _finish(ready: false, note: note);
  }

  @override
  Widget build(BuildContext context) {
    final body = Scaffold(
      backgroundColor: HomiColors.bg,
      body: _loading
          ? const Center(child: KeyCardLoader(size: 110))
          : _error != null
              ? _errorView()
              : _content(),
      bottomNavigationBar: _loading || _error != null
          ? null
          : KioskBottomBar(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  KioskButton(label: 'Room is ready', icon: Icons.check_rounded, onPressed: _busy || _done != null ? null : () => _finish(ready: true)),
                  const SizedBox(height: 10),
                  SoftButton(
                    label: 'Report a problem',
                    icon: Icons.report_problem_outlined,
                    tone: HomiColors.warn,
                    onPressed: _busy || _done != null ? null : _reportProblem,
                  ),
                ],
              ),
            ),
    );

    return Stack(
      children: [
        RoomboyWidth(child: BusyOverlay(busy: _busy, label: 'Saving…', child: body)),
        if (_done != null) Positioned.fill(child: _DoneOverlay(room: '${_task?['room']}', message: _done!)),
      ],
    );
  }

  Widget _errorView() => Column(
        children: [
          RoomboyHeader(
            cleaning: true,
            child: Row(children: [
              HeaderIconButton(icon: Icons.arrow_back_rounded, label: 'Back', onTap: () => Navigator.of(context).maybePop()),
            ]),
          ),
          Expanded(child: Center(child: Text(_error!, style: const TextStyle(color: HomiColors.muted)))),
        ],
      );

  Widget _content() {
    final checklist = (_data?['checklist'] as List<dynamic>? ?? const []).cast<String>();
    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        _header(checklist.length),
        if (checklist.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 24, 20, 12),
            child: SectionTitle('Before you finish', trailing: '${_ticked.length} of ${checklist.length} done'),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: KioskCard(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Column(
                children: [
                  for (var i = 0; i < checklist.length; i++) ...[
                    if (i > 0) const Divider(height: 1, indent: 64, color: HomiColors.row),
                    _checkRow(i, checklist[i]),
                  ],
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _header(int items) {
    final room = _task?['room'];
    final type = _task?['type'] as String?;
    final startedAt = _task?['started_at'] as String?;
    final target = _data?['target_minutes'] as int?;
    final started = startedAt == null ? null : DateTime.tryParse(startedAt)?.toLocal();
    final elapsed = started == null ? Duration.zero : DateTime.now().difference(started);
    final secs = elapsed.isNegative ? 0 : elapsed.inSeconds;
    final over = target != null && secs > target * 60;
    final progress = target == null || target == 0 ? 0.0 : (secs / (target * 60)).clamp(0.0, 1.0);

    return RoomboyHeader(
      cleaning: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              HeaderIconButton(icon: Icons.arrow_back_rounded, label: 'Back to the queue', onTap: () => Navigator.of(context).maybePop()),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(12)),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const PulseDot(color: Colors.white, size: 7),
                    Text('Cleaning', style: TextStyle(color: Colors.white.withValues(alpha: 0.95), fontSize: 13, fontWeight: FontWeight.w600)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Room ${room ?? ''}',
                        style: const TextStyle(color: Colors.white, fontSize: 36, fontWeight: FontWeight.w700, letterSpacing: -1.2, height: 1.05)),
                    if (type != null) ...[
                      const SizedBox(height: 4),
                      Text(type, style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontSize: 16, fontWeight: FontWeight.w500)),
                    ],
                    const SizedBox(height: 12),
                    if (startedAt != null)
                      Text('Started ${timeOf(startedAt)}', style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w500)),
                    if (target != null)
                      Text(over ? 'Over the $target min target' : 'Target $target min',
                          style: TextStyle(
                              color: over ? const Color(0xFFFFF1C2) : Colors.white,
                              fontSize: 14,
                              fontWeight: over ? FontWeight.w700 : FontWeight.w400)),
                  ],
                ),
              ),
              // The timer ring.
              SizedBox.square(
                dimension: 124,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    SizedBox.expand(
                      child: CircularProgressIndicator(
                        value: target == null ? null : (over ? 1 : progress),
                        strokeWidth: 9,
                        strokeCap: StrokeCap.round,
                        color: over ? const Color(0xFFFFF1C2) : Colors.white,
                        backgroundColor: Colors.white.withValues(alpha: 0.18),
                      ),
                    ),
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '${(secs ~/ 60).toString().padLeft(2, '0')}:${(secs % 60).toString().padLeft(2, '0')}',
                          style: const TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w700, fontFeatures: tabular, letterSpacing: -0.5),
                        ),
                        Text('elapsed', style: TextStyle(color: Colors.white.withValues(alpha: 0.75), fontSize: 12)),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (items > 0) ...[
            const SizedBox(height: 18),
            ClipRRect(
              borderRadius: BorderRadius.circular(99),
              child: TweenAnimationBuilder<double>(
                tween: Tween(end: _ticked.length / items),
                duration: const Duration(milliseconds: 350),
                curve: Curves.easeOutCubic,
                builder: (_, v, __) => LinearProgressIndicator(
                  value: v,
                  minHeight: 8,
                  color: Colors.white,
                  backgroundColor: Colors.white.withValues(alpha: 0.18),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _checkRow(int i, String text) {
    final on = _ticked.contains(i);
    return Semantics(
      checked: on,
      label: text,
      child: PressScale(
        scale: 0.98,
        onTap: () => setState(() => on ? _ticked.remove(i) : _ticked.add(i)),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOutBack,
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: on ? HomiColors.clean : Colors.white,
                  border: Border.all(color: on ? HomiColors.clean : HomiColors.lineStrong, width: 2),
                ),
                child: AnimatedScale(
                  scale: on ? 1 : 0,
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutBack,
                  child: const Icon(Icons.check_rounded, color: Colors.white, size: 19),
                ),
              ),
              const SizedBox(width: 18),
              Expanded(
                child: AnimatedDefaultTextStyle(
                  duration: const Duration(milliseconds: 200),
                  style: TextStyle(
                    fontFamily: 'Geist',
                    color: on ? HomiColors.faint : HomiColors.ink,
                    fontSize: 16,
                    fontWeight: FontWeight.w500,
                    decoration: on ? TextDecoration.lineThrough : TextDecoration.none,
                    decorationColor: HomiColors.faint,
                  ),
                  child: Text(text),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The finish moment: the success burst over a frosted white screen.
class _DoneOverlay extends StatelessWidget {
  const _DoneOverlay({required this.room, required this.message});

  final String room;
  final String message;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white.withValues(alpha: 0.94),
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SuccessBurst(size: 150),
              const SizedBox(height: 8),
              EnterUp(
                delay: const Duration(milliseconds: 350),
                child: Column(
                  children: [
                    Text('Room $room is ready', style: const TextStyle(color: HomiColors.ink, fontSize: 24, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 6),
                    Text(message, textAlign: TextAlign.center, style: const TextStyle(color: HomiColors.muted, fontSize: 15, height: 1.4)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
