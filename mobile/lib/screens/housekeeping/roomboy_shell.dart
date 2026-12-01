import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../state/auth_store.dart';
import '../../theme.dart';
import '../../widgets/kiosk_ui.dart';
import 'history_screen.dart';
import 'queue_screen.dart';
import 'roomboy_ui.dart';

/// The roomboy's two tabs — the queue and "My cleans" — matching the web
/// housekeeping shell (PhoneLayout), with a floating frosted pill for the tabs.
class RoomboyShell extends StatefulWidget {
  const RoomboyShell({super.key, required this.auth});

  final AuthStore auth;

  /// Room the screens leave at the bottom so nothing hides under the pill.
  static const double navClearance = 112;

  @override
  State<RoomboyShell> createState() => _RoomboyShellState();
}

class _RoomboyShellState extends State<RoomboyShell> {
  int _index = 0;
  final _history = GlobalKey<HistoryScreenState>();

  void _go(int i) {
    if (i == _index) return;
    setState(() => _index = i);
    // My cleans always opens fresh.
    if (i == 1) _history.currentState?.load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: HomiColors.bg,
      body: Stack(
        children: [
          Positioned.fill(
            child: RoomboyWidth(
              child: IndexedStack(
                index: _index,
                children: [
                  HousekeepingQueueScreen(auth: widget.auth),
                  HistoryScreen(key: _history, auth: widget.auth),
                ],
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(40, 0, 40, 16),
                child: _PillNav(index: _index, onTap: _go),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PillNav extends StatelessWidget {
  const _PillNav({required this.index, required this.onTap});

  final int index;
  final ValueChanged<int> onTap;

  static const _items = [
    (Icons.cleaning_services_outlined, Icons.cleaning_services_rounded, 'Queue'),
    (Icons.insights_outlined, Icons.insights_rounded, 'My cleans'),
  ];

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360),
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(40),
            boxShadow: const [
              BoxShadow(color: Color(0x1F0B3B66), blurRadius: 30, offset: Offset(0, 12)),
              BoxShadow(color: Color(0x0F101828), blurRadius: 4, offset: Offset(0, 1)),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(40),
            child: BackdropFilter(
              filter: ui.ImageFilter.blur(sigmaX: 20, sigmaY: 20),
              child: Container(
                height: 68,
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.86),
                  borderRadius: BorderRadius.circular(40),
                  border: Border.all(color: Colors.white),
                ),
                child: LayoutBuilder(builder: (context, box) {
                  final w = box.maxWidth / _items.length;
                  return Stack(
                    children: [
                      // The sliding blue highlight.
                      AnimatedPositioned(
                        duration: const Duration(milliseconds: 320),
                        curve: Curves.easeOutCubic,
                        left: w * index,
                        top: 0,
                        bottom: 0,
                        width: w,
                        child: Container(
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(colors: [Color(0xFF0A8BDB), HomiColors.primary]),
                            borderRadius: BorderRadius.circular(34),
                            boxShadow: [BoxShadow(color: HomiColors.primary.withValues(alpha: 0.3), blurRadius: 12, offset: const Offset(0, 4))],
                          ),
                        ),
                      ),
                      // Fills the pill so the whole of each half takes the tap.
                      Positioned.fill(
                        child: Row(
                        children: [
                          for (var i = 0; i < _items.length; i++)
                            Expanded(
                              child: Semantics(
                                button: true,
                                selected: i == index,
                                label: _items[i].$3,
                                child: PressScale(
                                  onTap: () => onTap(i),
                                  scale: 0.94,
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(i == index ? _items[i].$2 : _items[i].$1,
                                          size: 21, color: i == index ? Colors.white : HomiColors.muted),
                                      const SizedBox(width: 8),
                                      AnimatedDefaultTextStyle(
                                        duration: const Duration(milliseconds: 200),
                                        style: TextStyle(
                                          fontFamily: 'Geist',
                                          fontSize: 14.5,
                                          fontWeight: FontWeight.w600,
                                          color: i == index ? Colors.white : HomiColors.muted,
                                        ),
                                        child: Text(_items[i].$3),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                      ),
                    ],
                  );
                }),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
