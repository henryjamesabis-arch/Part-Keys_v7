import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../api.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/tricycle.dart';

class LandingScreen extends StatefulWidget {
  const LandingScreen({super.key});
  @override
  State<LandingScreen> createState() => _LandingScreenState();
}

class _LandingScreenState extends State<LandingScreen> {
  final _about = GlobalKey(), _drivers = GlobalKey(), _help = GlobalKey();
  final _scroll = ScrollController();

  void _go(GlobalKey k) {
    final c = k.currentContext;
    if (c != null) Scrollable.ensureVisible(c, duration: const Duration(milliseconds: 500), curve: Curves.easeInOut);
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = context.read<AppState>();
    final p = PK.of(context);
    final wide = MediaQuery.sizeOf(context).width >= 760;

    return Scaffold(
      body: Stack(children: [
        Column(children: [
          _nav(context, app, p, wide),
          Expanded(
            child: SingleChildScrollView(
              controller: _scroll,
              padding: EdgeInsets.fromLTRB(16, 0, 16, wide ? 60 : 110),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1100),
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: 1),
                    duration: const Duration(milliseconds: 150),
                    curve: Curves.easeOut,
                    builder: (context, t, child) =>
                        Opacity(opacity: t, child: Transform.translate(offset: Offset(0, 18 * (1 - t)), child: child)),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      _hero(context, app, p, wide),
                      SizedBox(key: _about, height: 36),
                      _audience(context, p, wide),
                      const SizedBox(height: 36),
                      _valueTiles(context, p),
                      SizedBox(key: _drivers, height: 44),
                      _driveSteps(context, app, p),
                      SizedBox(key: _help, height: 44),
                      _faq(context, p),
                      const SizedBox(height: 36),
                      Center(child: Muted('Park Keys · Fair. Simple. Organized.')),
                    ]),
                  ),
                ),
              ),
            ),
          ),
        ]),
        if (!wide)
          Positioned(
            left: 12,
            right: 12,
            bottom: 12,
            child: SafeArea(
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 24, offset: Offset(0, 10))],
                ),
                child: SizedBox(
                  height: 52,
                  child: PKButton('Log in or Register', full: true, onPressed: () => app.openAuth('login')),
                ),
              ),
            ),
          ),
      ]),
    );
  }

  // ───────────── nav ─────────────
  Widget _nav(BuildContext context, AppState app, PK p, bool wide) {
    Widget link(String t, VoidCallback f) => Padding(
          padding: const EdgeInsets.symmetric(horizontal: 13),
          child: InkWell(
            onTap: f,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(t, style: TextStyle(color: p.mut, fontWeight: FontWeight.w600, fontSize: 14)),
            ),
          ),
        );
    return Container(
      decoration: BoxDecoration(color: p.nav, border: Border(bottom: BorderSide(color: p.edge, width: 1))),
      child: SafeArea(
        bottom: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1100),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Row(children: [
                const Logo(32),
                const SizedBox(width: 9),
                Text('Park Keys', style: TextStyle(fontWeight: FontWeight.w800, color: p.d, fontSize: 16)),
                const Spacer(),
                if (wide) ...[
                  link('Home', () => _scroll.animateTo(0, duration: const Duration(milliseconds: 500), curve: Curves.easeInOut)),
                  link('About', () => _go(_about)),
                  link('Drivers', () => _go(_drivers)),
                  link('Help', () => _go(_help)),
                  const Spacer(),
                ],
                const ThemeButton(),
                const SizedBox(width: 8),
                PKButton('Log in', kind: BtnKind.outline, small: true, onPressed: () => app.openAuth('login')),
                if (wide) ...[
                  const SizedBox(width: 8),
                  PKButton('Register', small: true, onPressed: () => app.openAuth('user')),
                ],
              ]),
            ),
          ),
        ),
      ),
    );
  }

  // ───────────── hero ─────────────
  Widget _hero(BuildContext context, AppState app, PK p, bool wide) {
    return Poller<Json>(
      fetch: () async {
        try {
          return await app.api.publicLive();
        } catch (_) {
          // keep the landing page usable even if the backend is down
          return <String, dynamic>{'in_queue': 0, 'routes': <dynamic>[]};
        }
      },
      builder: (context, live, _) {
        final inQ = live['in_queue'] as int;
        final routes = (live['routes'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();

        final left = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            decoration: BoxDecoration(
              color: p.sunInk,
              border: Border.all(color: p.sunInk),
              borderRadius: BorderRadius.circular(99),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              const _LiveDot(),
              const SizedBox(width: 8),
              Flexible(
                child: Text('$inQ driver(s) in queue right now',
                    style: TextStyle(color: p.sun, fontSize: 12, fontWeight: FontWeight.w700)),
              ),
            ]),
          ),
          const SizedBox(height: 14),
          Text(
            'Fair, fast and organized rides for your community',
            style: TextStyle(
                color: p.sunInk, fontSize: wide ? 46 : 30, height: 1.05, fontWeight: FontWeight.w900, letterSpacing: -1.2),
          ),
          const SizedBox(height: 14),
          Text(
            'Park Keys gives passengers a live tricycle queue and gives drivers a clear, fair turn. Free for commuters, verified for drivers.',
            style: TextStyle(color: p.sunInk.withOpacity(.85), fontSize: 15, height: 1.5),
          ),
          const SizedBox(height: 18),
          Wrap(runSpacing: 8, spacing: 18, children: [
            for (final t in const [
              'Quick sign-up with email verification',
              'Live tricycle queue',
              'Admin-verified drivers',
              'Estimated waits powered by machine learning',
            ])
              SizedBox(
                width: wide ? 250 : double.infinity,
                child: Row(children: [
                  Container(
                    width: 20,
                    height: 20,
                    decoration: BoxDecoration(color: p.sunInk, shape: BoxShape.circle),
                    child: Icon(Icons.check, size: 13, color: p.sun),
                  ),
                  const SizedBox(width: 8),
                  Expanded(child: Text(t, style: TextStyle(color: p.sunInk, fontWeight: FontWeight.w700, fontSize: 14))),
                ]),
              ),
          ]),
          const SizedBox(height: 20),
          Wrap(spacing: 12, runSpacing: 12, children: [
            _Cta('Already registered', 'Log in', Icons.lock_outline, () => app.openAuth('login'), wide: wide),
            _Cta('Free account', 'Register as Passenger', Icons.groups_outlined, () => app.openAuth('user'), wide: wide),
            _Cta('Join the queue', 'Register as Driver', Icons.bar_chart, () => app.openAuth('driver'), amber: true, wide: wide),
          ]),
        ]);

        final right = _LiveCard(routes: routes, onLogin: () => app.openAuth('login'));

        return Container(
          margin: const EdgeInsets.only(top: 18),
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: p.sun.withOpacity(.88),
            border: Border.all(color: p.edge, width: 1),
            borderRadius: BorderRadius.circular(28),
            boxShadow: [BoxShadow(color: p.shadow, blurRadius: 26, offset: const Offset(0, 10), spreadRadius: -8)],
          ),
          child: Column(children: [
            Padding(
              padding: EdgeInsets.fromLTRB(wide ? 40 : 20, wide ? 44 : 28, wide ? 40 : 20, 16),
              child: wide
                  ? Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
                      Expanded(flex: 12, child: left),
                      const SizedBox(width: 32),
                      Expanded(flex: 10, child: right),
                    ])
                  : Column(children: [left, const SizedBox(height: 24), right]),
            ),
            const Padding(padding: EdgeInsets.only(top: 6), child: RoadScene(height: 150)),
          ]),
        );
      },
    );
  }

  // ───────────── audience ─────────────
  Widget _audience(BuildContext context, PK p, bool wide) {
    Widget card(String title, IconData icon, List<Color> grad, Color accent, List<List<dynamic>> items) {
      return GlassCard(
        margin: EdgeInsets.zero,
        radius: 20,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
            decoration: BoxDecoration(
              gradient: LinearGradient(colors: grad),
              border: Border.all(color: p.edge, width: 1),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(children: [
              Icon(icon, color: Colors.white, size: 18),
              const SizedBox(width: 8),
              Text(title, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, letterSpacing: .6)),
            ]),
          ),
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) Divider(height: 1, color: p.ln),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 4),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(items[i][0] as IconData, color: accent, size: 22),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(items[i][1] as String, style: const TextStyle(fontWeight: FontWeight.w700)),
                    Muted(items[i][2] as String),
                  ]),
                ),
              ]),
            ),
          ],
        ]),
      );
    }

    final pass = card('FOR PASSENGERS', Icons.groups_outlined, const [Color(0xFF2F5BBA), Color(0xFF2F5BBA)], const Color(0xFF2F5BBA), [
      [Icons.bolt, 'Live queue', 'See which tricycles are ready, updated as drivers join.'],
      [Icons.verified_user_outlined, 'Verified drivers', 'Every driver is approved by an admin before joining.'],
      [Icons.timer_outlined, 'Smart wait estimates', 'A machine-learning model predicts how long each turn will take.'],
      [Icons.lock_outline, 'Private', 'Only driver names are shown. Emails stay hidden.'],
    ]);
    final drv = card('FOR DRIVERS', Icons.bar_chart, const [Color(0xFFD32F2F), Color(0xFFD32F2F)], const Color(0xFFD32F2F), [
      [Icons.bar_chart, 'Fair turns', 'A clear queue number, so nobody cuts the line.'],
      [Icons.payments_outlined, 'Simple fee', 'Pay ₱10 for a queue spot. An admin confirms it.'],
      [Icons.schedule, 'Know your wait', 'See your position and an estimated wait time.'],
      [Icons.verified_user_outlined, 'Trusted status', 'Admin approval builds trust with passengers.'],
    ]);
    return wide
        ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(child: pass), const SizedBox(width: 20), Expanded(child: drv)])
        : Column(children: [pass, const SizedBox(height: 20), drv]);
  }

  Widget _valueTiles(BuildContext context, PK p) {
    const items = [
      [Icons.verified_user_outlined, 'Safe and organized', 'Verified drivers and orderly turns.'],
      [Icons.bolt, 'Easy to use', 'Works on any phone, installs nothing.'],
      [Icons.groups_outlined, 'For the community', 'Built to support local drivers and commuters.'],
      [Icons.favorite_border, 'Service with heart', 'Fair queuing means less stress for everyone.'],
    ];
    return LayoutBuilder(builder: (context, box) {
      final cols = box.maxWidth >= 760 ? 4 : 2;
      final w = (box.maxWidth - 14 * (cols - 1)) / cols;
      return Wrap(spacing: 14, runSpacing: 14, children: [
        for (final t in items)
          SizedBox(
            width: w,
            child: GlassCard(
              margin: EdgeInsets.zero,
              padding: const EdgeInsets.all(20),
              child: Column(children: [
                Icon(t[0] as IconData, color: p.g, size: 26),
                const SizedBox(height: 8),
                Text(t[1] as String, textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 6),
                Muted(t[2] as String, align: TextAlign.center),
              ]),
            ),
          ),
      ]);
    });
  }

  Widget _driveSteps(BuildContext context, AppState app, PK p) {
    const steps = [
      'Register with your name, username, password and Gmail.',
      'Enter the code sent to your email.',
      'Apply and wait for admin approval.',
      'Pick a route, pay ₱10 to the admin, and get listed in the queue.',
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Drive with Park Keys', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: p.d)),
      const SizedBox(height: 10),
      GlassCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (var i = 0; i < steps.length; i++)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(children: [
                Container(
                  width: 28,
                  height: 28,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: p.okbg, shape: BoxShape.circle),
                  child: Text('${i + 1}', style: TextStyle(color: p.g, fontWeight: FontWeight.w800, fontSize: 13)),
                ),
                const SizedBox(width: 12),
                Expanded(child: Text(steps[i])),
              ]),
            ),
          const SizedBox(height: 8),
          PKButton('Register as a driver', onPressed: () => app.openAuth('driver')),
        ]),
      ),
    ]);
  }

  Widget _faq(BuildContext context, PK p) {
    const qa = [
      ['Why do you verify my email?', 'To stop fake accounts. Your email is never shown to other people.'],
      ['Is it free for commuters?', 'Yes. Passenger accounts are free and active right after you finish sign-up.'],
      ['Why do drivers need approval?', 'An admin checks each request so fake or duplicate entries never reach the queue.'],
      ['How are wait times estimated?', 'A machine-learning model looks at your position, the queue length, the hour and the day, and learns from real waits.'],
      ['Who can see routes?', 'Only admins manage routes and assign drivers to them.'],
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Help', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: p.d)),
      const SizedBox(height: 10),
      GlassCard(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        child: Theme(
          data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
          child: Column(children: [
            for (final q in qa)
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                childrenPadding: const EdgeInsets.only(bottom: 12),
                shape: const Border(),
                collapsedShape: const Border(),
                title: Text(q[0], style: const TextStyle(fontWeight: FontWeight.w700)),
                expandedCrossAxisAlignment: CrossAxisAlignment.start,
                expandedAlignment: Alignment.centerLeft,
                children: [Muted(q[1])],
              ),
          ]),
        ),
      ),
    ]);
  }
}

// ───────────────────────── pieces ─────────────────────────

class _LiveDot extends StatefulWidget {
  const _LiveDot();
  @override
  State<_LiveDot> createState() => _LiveDotState();
}

class _LiveDotState extends State<_LiveDot> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(seconds: 2))..repeat();
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (_, __) => Container(
        width: 8,
        height: 8,
        decoration: BoxDecoration(
          color: const Color(0xFF7FD6B0),
          shape: BoxShape.circle,
          boxShadow: [BoxShadow(color: const Color(0xFF7FD6B0).withOpacity(.6 * (1 - _c.value)), spreadRadius: 8 * _c.value)],
        ),
      ),
    );
  }
}

class _Cta extends StatelessWidget {
  final String small, big;
  final IconData icon;
  final VoidCallback onTap;
  final bool amber, wide;
  const _Cta(this.small, this.big, this.icon, this.onTap, {this.amber = false, this.wide = true});
  @override
  Widget build(BuildContext context) {
    final p = PK.of(context);
    // "amber" = the driver button (solid green, white text). Others: frosted white glass button.
    final bg = amber ? p.sun : Colors.white.withOpacity(.72);
    final fg = amber ? Colors.white : const Color(0xFF1F2B2D);
    final child = Material(
      color: Colors.transparent,
      child: Ink(
        decoration: BoxDecoration(
          color: bg,
          border: Border.all(color: Colors.white.withOpacity(.55), width: 1),
          borderRadius: BorderRadius.circular(18),
          boxShadow: [BoxShadow(color: p.shadow, blurRadius: 22, offset: const Offset(0, 8), spreadRadius: -6)],
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 10, 16, 10),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(color: amber ? Colors.white.withOpacity(.16) : p.sun, shape: BoxShape.circle),
                child: Icon(icon, size: 18, color: amber ? Colors.white : p.sunInk),
              ),
              const SizedBox(width: 10),
              Flexible(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(small, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: fg.withOpacity(.75))),
                  Text(big, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: fg)),
                ]),
              ),
              const SizedBox(width: 10),
              Icon(Icons.arrow_forward, size: 18, color: fg),
            ]),
          ),
        ),
      ),
    );
    return wide ? child : SizedBox(width: double.infinity, child: child);
  }
}

/// Right-hand "Live queue" card: rotates through open routes every 4s.
class _LiveCard extends StatefulWidget {
  final List<Map<String, dynamic>> routes;
  final VoidCallback onLogin;
  const _LiveCard({required this.routes, required this.onLogin});
  @override
  State<_LiveCard> createState() => _LiveCardState();
}

class _LiveCardState extends State<_LiveCard> {
  int _i = 0;
  Timer? _t;

  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(const Duration(seconds: 4), (_) {
      if (!mounted || widget.routes.length < 2) return;
      setState(() => _i = (_i + 1) % widget.routes.length);
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = PK.of(context);
    final routes = widget.routes;
    final r = routes.isEmpty ? null : routes[_i % routes.length];
    final drivers = r == null ? <Map<String, dynamic>>[] : (r['drivers'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    final count = r == null ? 0 : r['count'] as int;

    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: p.card,
        border: Border.all(color: p.edge, width: 1),
        borderRadius: BorderRadius.circular(22),
        boxShadow: [BoxShadow(color: p.shadow, blurRadius: 26, offset: const Offset(0, 10), spreadRadius: -8)],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Live queue', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: p.ink)),
        const Muted('Routes change automatically.'),
        const SizedBox(height: 10),
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 350),
          child: Column(
            key: ValueKey(r == null ? '' : r['name']),
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (r == null)
                const Muted('No routes are open right now.')
              else ...[
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                    Text(r['name'] as String, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                    count > 0 ? PKBadge('$count in queue') : const PKBadge('Empty', kind: BadgeKind.warn),
                  ]),
                ),
                if (drivers.isEmpty) const Muted('No drivers in this queue yet.'),
                for (final d in drivers)
                  Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    decoration: BoxDecoration(
                      color: p.fill,
                      border: Border.all(color: p.ln),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('#${d['position']} ${d['name']}', style: const TextStyle(fontWeight: FontWeight.w700)),
                          Text(d['position'] == 1 ? 'Ready now' : 'Waiting', style: TextStyle(color: p.mut, fontSize: 11)),
                        ]),
                      ),
                      d['position'] == 1 ? const PKBadge('On deck') : const PKBadge('Waiting', kind: BadgeKind.warn),
                    ]),
                  ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 6),
        PKButton('Log in to see more', full: true, onPressed: widget.onLogin),
      ]),
    );
  }
}
