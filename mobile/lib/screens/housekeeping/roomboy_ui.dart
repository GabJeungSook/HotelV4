import 'package:flutter/material.dart';

import '../../theme.dart';
import '../../widgets/homi.dart';
import '../../widgets/kiosk_ui.dart';

/// Shared pieces for the roomboy phone screens, on the same kit as the kiosk
/// (KioskCard, KioskButton, PressScale, EnterUp): the blue gradient header,
/// section titles, a secondary button and the sign-out sheet.

/// Keeps the roomboy screens phone-to-tablet wide: on a wide window they sit
/// centred at [max] px on the page grey instead of stretching edge to edge.
class RoomboyWidth extends StatelessWidget {
  const RoomboyWidth({super.key, required this.child, this.max = 640});

  final Widget child;
  final double max;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: HomiColors.bg,
      // Phone scale for the shared kit, however big the window.
      child: KioskScaleScope(
        scale: 1,
        child: Center(child: ConstrainedBox(constraints: BoxConstraints(maxWidth: max), child: child)),
      ),
    );
  }
}

/// "Good morning" / "Good afternoon" / "Good evening" for the local time.
String greeting([DateTime? now]) {
  final h = (now ?? DateTime.now()).hour;
  if (h < 12) return 'Good morning';
  if (h < 18) return 'Good afternoon';
  return 'Good evening';
}

/// The blue header at the top of a roomboy tab: rounded bottom corners, soft
/// light rings, and whatever [child] goes inside (title row, hero card).
class RoomboyHeader extends StatelessWidget {
  const RoomboyHeader({super.key, required this.child, this.cleaning = false});

  final Widget child;

  /// Orange marks a cleaning in progress.
  final bool cleaning;

  @override
  Widget build(BuildContext context) {
    final colors = cleaning
        ? const [Color(0xFFFB923C), Color(0xFFEA580C), HomiColors.cleanInk]
        : const [Color(0xFF1AA3F0), HomiColors.primary, Color(0xFF005A96)];
    return ClipRRect(
      borderRadius: const BorderRadius.vertical(bottom: Radius.circular(32)),
      child: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: colors),
        ),
        child: Stack(
          children: [
            Positioned(right: -70, top: -90, child: _ring(240)),
            Positioned(left: -60, bottom: -110, child: _ring(200)),
            SafeArea(
              bottom: false,
              child: Padding(padding: const EdgeInsets.fromLTRB(20, 12, 20, 24), child: child),
            ),
          ],
        ),
      ),
    );
  }

  Widget _ring(double d) => Container(
        width: d,
        height: d,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white.withValues(alpha: 0.10), width: 26),
        ),
      );
}

/// A round, frosted icon button for the blue header (refresh, menu).
class HeaderIconButton extends StatelessWidget {
  const HeaderIconButton({super.key, required this.icon, required this.label, required this.onTap});

  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      child: PressScale(
        onTap: onTap,
        scale: 0.9,
        child: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.18),
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
          ),
          child: Icon(icon, color: Colors.white.withValues(alpha: onTap == null ? 0.5 : 1), size: 21),
        ),
      ),
    );
  }
}

/// An avatar on the blue header: initials on white, with a soft ring.
class HeaderAvatar extends StatelessWidget {
  const HeaderAvatar({super.key, required this.name});

  final String name;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(2.5),
      decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.3), shape: BoxShape.circle),
      child: Container(
        decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
        child: InitialsAvatar(name: name, size: 42),
      ),
    );
  }
}

/// A section title with an optional count and trailing text.
class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key, this.count, this.trailing});

  final String text;
  final int? count;
  final String? trailing;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Text(text, style: const TextStyle(color: HomiColors.ink, fontSize: 18, fontWeight: FontWeight.w700, letterSpacing: -0.3)),
        if (count != null) ...[
          const SizedBox(width: 8),
          Text('$count', style: const TextStyle(color: HomiColors.faint, fontSize: 16, fontWeight: FontWeight.w600, fontFeatures: tabular)),
        ],
        const Spacer(),
        if (trailing != null) Text(trailing!, style: const TextStyle(color: HomiColors.muted, fontSize: 13)),
      ],
    );
  }
}

/// The second action on a screen: white, a hairline edge, text and icon in
/// [tone]. Same height and shape as KioskButton so the pair lines up.
class SoftButton extends StatelessWidget {
  const SoftButton({super.key, required this.label, required this.icon, required this.onPressed, this.tone = HomiColors.text});

  final String label;
  final IconData icon;
  final VoidCallback? onPressed;
  final Color tone;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      child: PressScale(
        onTap: onPressed,
        child: Container(
          height: 56,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: HomiColors.lineStrong),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 20, color: enabled ? tone : HomiColors.faint),
              const SizedBox(width: 8),
              Text(label, style: TextStyle(color: enabled ? tone : HomiColors.faint, fontSize: 16, fontWeight: FontWeight.w600)),
            ],
          ),
        ),
      ),
    );
  }
}

/// A rounded bottom sheet with a grab handle — the frame for the problem
/// report and the sign-out confirm.
Future<T?> showRoomboySheet<T>(BuildContext context, {required WidgetBuilder builder}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    barrierColor: HomiColors.ink.withValues(alpha: 0.35),
    // The sheet opens on its own route, outside RoomboyWidth: pin phone scale here too.
    builder: (context) => KioskScaleScope(
      scale: 1,
      child: Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        padding: EdgeInsets.fromLTRB(20, 10, 20, 20 + MediaQuery.paddingOf(context).bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 5,
                decoration: BoxDecoration(color: HomiColors.lineStrong, borderRadius: BorderRadius.circular(99)),
              ),
            ),
            const SizedBox(height: 18),
            builder(context),
          ],
        ),
      ),
    ),
    ),
  );
}

/// Asks before signing the phone out; signs out on yes.
Future<void> confirmSignOut(BuildContext context, {required String name, required VoidCallback onSignOut}) async {
  final yes = await showRoomboySheet<bool>(
    context,
    builder: (context) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Sign out, $name?', style: const TextStyle(color: HomiColors.ink, fontSize: 20, fontWeight: FontWeight.w700)),
        const SizedBox(height: 6),
        const Text('Your rooms stay as they are. Sign in again to keep cleaning.',
            style: TextStyle(color: HomiColors.muted, fontSize: 14.5, height: 1.4)),
        const SizedBox(height: 20),
        KioskButton(label: 'Sign out', icon: Icons.logout_rounded, onPressed: () => Navigator.pop(context, true)),
        const SizedBox(height: 10),
        SoftButton(label: 'Stay signed in', icon: Icons.close_rounded, onPressed: () => Navigator.pop(context, false)),
      ],
    ),
  );
  if (yes == true) onSignOut();
}
