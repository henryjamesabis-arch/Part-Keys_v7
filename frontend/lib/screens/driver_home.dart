import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../api.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/shell.dart';
import '../widgets/tricycle.dart';
import 'passenger_home.dart' show QueueCards;

const _driverTabs = [NavItem('Queue', Icons.bolt), NavItem('Profile', Icons.person_outline)];

class DriverHome extends StatefulWidget {
  const DriverHome({super.key});
  @override
  State<DriverHome> createState() => _DriverHomeState();
}

class _DriverHomeState extends State<DriverHome> {
  int tab = 0;

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final u = app.user!;
    return UserShell(
      roleLabel: 'Driver',
      items: _driverTabs,
      index: tab,
      onTab: (i) => setState(() => tab = i),
      child: tab == 1 ? ProfileTab(u) : _QueueTab(user: u),
    );
  }
}

class _QueueTab extends StatelessWidget {
  final AppUser user;
  const _QueueTab({required this.user});

  @override
  Widget build(BuildContext context) {
    final p = PK.of(context);
    final api = context.read<AppState>().api;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('DRIVER', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, letterSpacing: 1.6, color: p.mut)),
            Text('Hi, ${user.firstName}', style: TextStyle(fontSize: 30, fontWeight: FontWeight.w900, letterSpacing: -.7, color: p.d, height: 1.1)),
          ]),
        ),
        PlateTag(user.plate),
      ]),
      const SizedBox(height: 16),
      Poller<Json>(
        fetch: api.driverStatus,
        builder: (context, st, reload) {
          final status = st['status'] as String;
          final queue = st['queue'] == null ? null : Map<String, dynamic>.from(st['queue'] as Map);
          final pending = st['pending_request'] == null ? null : Map<String, dynamic>.from(st['pending_request'] as Map);
          final routeId = queue != null ? queue['route_id'] as int : (pending != null ? pending['route_id'] as int : null);

          Widget card;
          if (status == 'pending') {
            card = const _StatusCard(
              icon: Icons.hourglass_top_rounded,
              title: 'Waiting for admin approval',
              body: 'An admin is checking your application and plate number. This page updates by itself the moment you are approved.',
              badge: PKBadge('Pending', kind: BadgeKind.warn),
            );
          } else if (status != 'active') {
            card = _StatusCard(
              icon: Icons.block,
              title: 'Account $status',
              body: 'Please contact an admin.',
              danger: true,
            );
          } else if (queue != null) {
            card = _InQueue(queue: queue, reload: reload);
          } else if (pending != null) {
            card = _StatusCard(
              icon: Icons.payments_outlined,
              title: 'Request sent',
              body: 'Route ${pending['route_name']}. Pay ₱10 to the admin. You will be listed the moment they confirm.',
              badge: const PKBadge('Waiting for admin', kind: BadgeKind.warn),
              action: PKButton('Cancel request', kind: BtnKind.danger, small: true, onPressed: () async {
                await runAction(context, api.cancelRequest, ok: 'Request cancelled');
                reload();
              }),
            );
          } else {
            card = _RoutePicker(reload: reload);
          }

          return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            card,
            if (routeId != null)
              Poller<Json>(
                key: ValueKey('drq$routeId'),
                fetch: () => api.routeQueue(routeId),
                builder: (context, data, _) => QueueCards(data: data, highlightDriverId: user.id),
              ),
          ]);
        },
      ),
    ]);
  }
}

/// Plain message card (pending approval, request sent, suspended...).
class _StatusCard extends StatelessWidget {
  final IconData icon;
  final String title, body;
  final Widget? badge, action;
  final bool danger;
  const _StatusCard({required this.icon, required this.title, required this.body, this.badge, this.action, this.danger = false});

  @override
  Widget build(BuildContext context) {
    final p = PK.of(context);
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: danger ? p.red.withOpacity(.12) : p.sun,
        border: Border.all(color: p.edge, width: 1),
        borderRadius: BorderRadius.circular(24),
        boxShadow: [BoxShadow(color: p.shadow, blurRadius: 26, offset: const Offset(0, 10), spreadRadius: -8)],
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
          width: 52,
          height: 52,
          decoration: BoxDecoration(color: p.card, shape: BoxShape.circle, border: Border.all(color: p.edge, width: 1)),
          child: Icon(icon, size: 26, color: danger ? p.red : p.ink),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title,
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, height: 1.15, color: danger ? p.red : p.sunInk)),
            const SizedBox(height: 6),
            Text(body, style: TextStyle(fontSize: 13.5, height: 1.4, color: danger ? p.ink : p.sunInk.withOpacity(.85))),
            if (badge != null) ...[const SizedBox(height: 10), badge!],
            if (action != null) ...[const SizedBox(height: 12), action!],
          ]),
        ),
      ]),
    );
  }
}

/// The big "ticket": your number in line, the route, the estimated wait and a progress bar.
class _InQueue extends StatelessWidget {
  final Map<String, dynamic> queue;
  final Future<void> Function() reload;
  const _InQueue({required this.queue, required this.reload});

  @override
  Widget build(BuildContext context) {
    final p = PK.of(context);
    final api = context.read<AppState>().api;
    final pos = queue['position'] as int;
    final total = queue['total'] as int;
    final wait = queue['est_wait_min'] as int;
    final i = trikeIndexFor(queue['route_id'] as int);
    final c = trikeColors[i];
    final fg = onTrike(c);
    final progress = total <= 1 ? 1.0 : (total - pos) / (total - 1);
    return Container(
      width: double.infinity,
      clipBehavior: Clip.antiAlias,
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: p.card,
        border: Border.all(color: p.edge, width: 1),
        borderRadius: BorderRadius.circular(26),
        boxShadow: [BoxShadow(color: p.shadow, blurRadius: 26, offset: const Offset(0, 10), spreadRadius: -8)],
      ),
      child: Column(children: [
        Container(
          color: c,
          padding: const EdgeInsets.fromLTRB(20, 14, 12, 0),
          child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('YOU ARE LISTED ON', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w900, letterSpacing: 1.5, color: fg.withOpacity(.75))),
                  Text('${queue['route_name']}', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w900, letterSpacing: -.6, color: fg)),
                ]),
              ),
            ),
            Float(child: TrikeImage(i, width: 110)),
          ]),
        ),
        Container(height: 1, color: p.ln),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 18),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              TweenAnimationBuilder<double>(
                key: ValueKey(pos),
                tween: Tween(begin: 0.75, end: 1),
                duration: const Duration(milliseconds: 450),
                curve: Curves.elasticOut,
                builder: (context, s, child) => Transform.scale(scale: s, alignment: Alignment.bottomLeft, child: child),
                child: Text('#$pos', style: TextStyle(fontSize: 76, fontWeight: FontWeight.w900, height: 1, letterSpacing: -3, color: p.d)),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: pos == 1
                      ? const PKBadge('You are on deck!')
                      : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('about $wait min', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 18, color: p.ink)),
                          Muted('${pos - 1} ahead of you · $total in line'),
                        ]),
                ),
              ),
            ]),
            const SizedBox(height: 14),
            ClipRRect(
              borderRadius: BorderRadius.circular(99),
              child: Container(
                height: 14,
                decoration: BoxDecoration(color: p.fill, border: Border.all(color: p.edge, width: 1), borderRadius: BorderRadius.circular(99)),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: AnimatedFractionallySizedBox(
                    duration: const Duration(milliseconds: 500),
                    curve: Curves.easeOut,
                    widthFactor: progress.clamp(0.04, 1.0),
                    child: Container(decoration: BoxDecoration(color: p.sun, borderRadius: BorderRadius.circular(99))),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            PKButton('Leave queue', kind: BtnKind.danger, onPressed: () async {
              await runAction(context, api.leaveQueue, ok: 'You left the queue');
              reload();
            }),
          ]),
        ),
      ]),
    );
  }
}

class _RoutePicker extends StatefulWidget {
  final Future<void> Function() reload;
  const _RoutePicker({required this.reload});
  @override
  State<_RoutePicker> createState() => _RoutePickerState();
}

class _RoutePickerState extends State<_RoutePicker> {
  int? selected;
  bool busy = false;

  @override
  Widget build(BuildContext context) {
    final p = PK.of(context);
    final api = context.read<AppState>().api;
    // live: new/removed routes show up here without a refresh
    return Poller<List<Json>>(
      fetch: api.routes,
      builder: (context, open, _) {
        if (open.isEmpty) {
          return const GlassCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              H2('No routes yet'),
              Muted('Please check again later.'),
            ]),
          );
        }
        final value = open.any((r) => r['id'] == selected) ? selected : open.first['id'] as int;
        return GlassCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const H2('Pick your route'),
            const Muted('Choose where you want to queue. The admin confirms your ₱10 payment, then you are listed.'),
            const SizedBox(height: 14),
            Wrap(spacing: 10, runSpacing: 10, children: [
              for (final r in open)
                () {
                  final i = trikeIndexFor(r['id'] as int);
                  final on = r['id'] == value;
                  final c = trikeColors[i];
                  return GestureDetector(
                    onTap: () => setState(() => selected = r['id'] as int),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 140),
                      padding: const EdgeInsets.fromLTRB(10, 8, 14, 8),
                      decoration: BoxDecoration(
                        color: on ? c : p.card,
                        border: Border.all(color: p.edge, width: on ? 1.5 : 1),
                        borderRadius: BorderRadius.circular(16),
                        boxShadow: on ? [BoxShadow(color: p.shadow, blurRadius: 26, offset: const Offset(0, 10), spreadRadius: -8)] : null,
                      ),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        TrikeImage(i, width: 52),
                        const SizedBox(width: 8),
                        Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                          Text(r['name'] as String, style: TextStyle(fontWeight: FontWeight.w900, color: on ? onTrike(c) : p.ink)),
                          Text('${r['count']} in line', style: TextStyle(fontSize: 11.5, color: on ? onTrike(c).withOpacity(.85) : p.mut)),
                        ]),
                      ]),
                    ),
                  );
                }(),
            ]),
            const SizedBox(height: 16),
            PKButton('Request a spot (₱10)', full: true, busy: busy, icon: Icons.arrow_forward, onPressed: () async {
              setState(() => busy = true);
              await runAction(context, () => api.requestSpot(value!), ok: 'Request sent to the admin');
              if (mounted) setState(() => busy = false);
              widget.reload();
            }),
          ]),
        );
      },
    );
  }
}
