import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../state.dart';
import '../theme.dart';
import 'common.dart';
import 'tricycle.dart';

class NavItem {
  final String label;
  final IconData icon;
  const NavItem(this.label, this.icon);
}

/// Top bar for logged-in screens. [center] (e.g. the passenger's "My place" chip) sits in the middle,
/// [actions] come before the role badge (bell), [trailing] after it (log out).
class AppHeader extends StatelessWidget {
  final String roleLabel;
  final Widget? center;
  final List<Widget> actions;
  final List<Widget> trailing;
  const AppHeader({
    super.key,
    required this.roleLabel,
    this.center,
    this.actions = const [],
    this.trailing = const [],
  });
  @override
  Widget build(BuildContext context) {
    final p = PK.of(context);
    final narrow = MediaQuery.sizeOf(context).width < 600;
    final dark = Theme.of(context).brightness == Brightness.dark;
    // liquid glass: blurred, see-through, bright rim and a soft highlight on top
    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 22, sigmaY: 22),
        child: Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Colors.white.withOpacity(dark ? .16 : .62),
                Colors.white.withOpacity(dark ? .06 : .26),
              ],
            ),
            border: Border(bottom: BorderSide(color: Colors.white.withOpacity(dark ? .30 : .85), width: 1.2)),
            boxShadow: [BoxShadow(color: p.shadow, blurRadius: 24, offset: const Offset(0, 8), spreadRadius: -10)],
          ),
          child: SafeArea(
            bottom: false,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1120),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                  child: Row(children: [
                    const Logo(34),
                    if (!(narrow && center != null)) ...[
                      const SizedBox(width: 9),
                      Text('Park Keys', style: TextStyle(fontWeight: FontWeight.w900, color: p.ink, fontSize: 17, letterSpacing: -.3)),
                    ],
                    if (center != null)
                      Expanded(
                        child: Align(
                          alignment: narrow ? Alignment.centerLeft : Alignment.center,
                          child: Padding(padding: const EdgeInsets.symmetric(horizontal: 10), child: center!),
                        ),
                      )
                    else
                      const Spacer(),
                    if (!(narrow && center != null)) _RolePill(roleLabel),
                    const SizedBox(width: 8),
                    const ThemeButton(),
                    for (final a in actions) ...[const SizedBox(width: 8), a],
                    for (final a in trailing) ...[const SizedBox(width: 8), a],
                  ]),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RolePill extends StatelessWidget {
  final String label;
  const _RolePill(this.label);
  @override
  Widget build(BuildContext context) {
    final p = PK.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
      decoration: BoxDecoration(
        color: p.sun,
        border: Border.all(color: Colors.white.withOpacity(.5)),
        borderRadius: BorderRadius.circular(99),
      ),
      child: Text(label.toUpperCase(),
          style: TextStyle(color: p.sunInk, fontSize: 11, fontWeight: FontWeight.w900, letterSpacing: 1.1)),
    );
  }
}

/// Floating frosted tab bar: the open tab becomes a green pill with its name.
class PKBottomNav extends StatelessWidget {
  final List<NavItem> items;
  final int index;
  final ValueChanged<int> onTap;
  final Map<int, int> badges;
  const PKBottomNav({super.key, required this.items, required this.index, required this.onTap, this.badges = const {}});
  @override
  Widget build(BuildContext context) {
    final p = PK.of(context);
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 4, 14, 12),
        child: Container(
          decoration: glassBox(context, radius: 24),
          child: Frosted(
            radius: 24,
            child: Padding(
              padding: const EdgeInsets.all(6),
              child: Row(children: [
            for (var i = 0; i < items.length; i++)
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onTap(i),
                  child: Stack(clipBehavior: Clip.none, alignment: Alignment.center, children: [
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 160),
                      height: 44,
                      decoration: BoxDecoration(
                        color: i == index ? p.sun : Colors.transparent,
                        borderRadius: BorderRadius.circular(18),
                        border: i == index ? Border.all(color: Colors.white.withOpacity(.45), width: 1) : null,
                      ),
                      alignment: Alignment.center,
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        Icon(items[i].icon, size: 20, color: i == index ? p.sunInk : p.mut),
                        if (i == index || items.length <= 3) ...[
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(items[i].label,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                    fontSize: 12.5, color: i == index ? p.sunInk : p.mut, fontWeight: FontWeight.w800)),
                          ),
                        ],
                      ]),
                    ),
                    if ((badges[i] ?? 0) > 0) Positioned(top: -6, right: 4, child: CountDot(badges[i]!)),
                  ]),
                ),
              ),
          ]),
            ),
          ),
        ),
      ),
    );
  }
}

class CountDot extends StatelessWidget {
  final int n;
  const CountDot(this.n, {super.key});
  @override
  Widget build(BuildContext context) => Container(
        constraints: const BoxConstraints(minWidth: 18, minHeight: 18),
        padding: const EdgeInsets.symmetric(horizontal: 5),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: const Color(0xFFE53935),
          border: Border.all(color: Colors.white, width: 1.5),
          borderRadius: BorderRadius.circular(99),
        ),
        child: Text('$n', style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w800)),
      );
}

/// Shared frame for passenger + driver: header, scrollable centred body, bottom tabs.
class UserShell extends StatelessWidget {
  final String roleLabel;
  final Widget? headerCenter;
  final List<NavItem> items;
  final int index;
  final ValueChanged<int> onTab;
  final Widget child;
  const UserShell({
    super.key,
    required this.roleLabel,
    this.headerCenter,
    required this.items,
    required this.index,
    required this.onTab,
    required this.child,
  });
  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top + 62;
    return Scaffold(
      body: Stack(children: [
        Positioned.fill(
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(16, top + 14, 16, 30),
            child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 820), child: child)),
          ),
        ),
        Positioned(top: 0, left: 0, right: 0, child: AppHeader(roleLabel: roleLabel, center: headerCenter)),
      ]),
      bottomNavigationBar: PKBottomNav(items: items, index: index, onTap: onTab),
    );
  }
}

class ProfileTab extends StatefulWidget {
  final AppUser user;
  const ProfileTab(this.user, {super.key});
  @override
  State<ProfileTab> createState() => _ProfileTabState();
}

class _ProfileTabState extends State<ProfileTab> {
  bool confirm = false;

  @override
  Widget build(BuildContext context) {
    final p = PK.of(context);
    final u = widget.user;
    final app = context.read<AppState>();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      GlassCard(
        child: Column(children: [
          Avatar(u.name, size: 64),
          const SizedBox(height: 10),
          Text(u.name, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: p.d)),
          Muted('@${u.username} · ${u.emailMasked}'),
          if (u.role == 'driver' && (u.plate ?? '').isNotEmpty) ...[const SizedBox(height: 8), PlateTag(u.plate)],
          const SizedBox(height: 10),
          Wrap(spacing: 6, children: [const PKBadge('Email verified'), statusBadge(u.status)]),
          const SizedBox(height: 14),
          const TrikeParade(width: 44),
        ]),
      ),
      if (u.role == 'driver') GlassCard(child: PKRow(title: const Text('Queue spot'), subtitle: '₱10 each time you get listed')),
      const GlassCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          H2('Privacy'),
          Muted('Queues show only a driver’s name. Your email is never shown to other people.'),
        ]),
      ),
      PKButton('Log out', kind: BtnKind.danger, full: true, onPressed: app.logout),
      const SizedBox(height: 16),
      if (confirm)
        GlassCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Muted('Delete your account and data? This cannot be undone.'),
            const SizedBox(height: 10),
            Wrap(spacing: 8, children: [
              PKButton('Yes, delete', kind: BtnKind.danger, small: true, onPressed: () => runAction(context, app.deleteAccount)),
              PKButton('Cancel', kind: BtnKind.outline, small: true, onPressed: () => setState(() => confirm = false)),
            ]),
          ]),
        )
      else
        Center(
          child: TextButton(
            onPressed: () => setState(() => confirm = true),
            child: Text('Delete my account', style: TextStyle(color: p.mut, fontSize: 13)),
          ),
        ),
    ]);
  }
}

/// Bar chart of the machine-learning wait prediction for each hour of the day.
class DemandChart extends StatelessWidget {
  final List<Map<String, dynamic>> curve;
  const DemandChart(this.curve, {super.key});

  String _hr(int h) => h == 12 ? '12p' : (h > 12 ? '${h - 12}p' : '${h}a');

  @override
  Widget build(BuildContext context) {
    final p = PK.of(context);
    if (curve.isEmpty) return const SizedBox.shrink();
    final maxW = curve.map((e) => (e['wait'] as num).toDouble()).reduce((a, b) => a > b ? a : b).clamp(1.0, 999.0);
    final nowH = DateTime.now().hour;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SizedBox(
        height: 96,
        child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          for (final e in curve)
            Expanded(
              child: Tooltip(
                message: '${_hr(e['hour'] as int)} · about ${e['wait']} min',
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 1.5),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 600),
                    curve: Curves.easeOut,
                    height: 10 + 86 * ((e['wait'] as num) / maxW),
                    decoration: BoxDecoration(
                      color: (e['hour'] as int) == nowH ? p.amb : p.g.withOpacity(.75),
                      borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
                    ),
                  ),
                ),
              ),
            ),
        ]),
      ),
      const SizedBox(height: 4),
      Row(children: [
        for (final e in curve)
          Expanded(
            child: Center(
              child: Text(
                (e['hour'] as int) % 3 == 0 ? _hr(e['hour'] as int) : '',
                style: TextStyle(fontSize: 10, color: p.mut),
              ),
            ),
          ),
      ]),
      const SizedBox(height: 6),
      const Muted('Predicted wait for the 4th driver in a queue. Short bars = busy hours, tricycles leave fast. Highlighted bar = now.'),
    ]);
  }
}
