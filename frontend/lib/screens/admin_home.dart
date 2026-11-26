import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../api.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/shell.dart';

class _Tab {
  final String id, label;
  final IconData icon;
  const _Tab(this.id, this.label, this.icon);
}

const _tabs = [
  _Tab('dash', 'Home', Icons.home_outlined),
  _Tab('req', 'Requests', Icons.notifications_none),
  _Tab('rts', 'Routes', Icons.place_outlined),
  _Tab('drv', 'Drivers', Icons.local_taxi_outlined),
  _Tab('pax', 'Passengers', Icons.groups_outlined),
  _Tab('log', 'History', Icons.schedule),
];

typedef Reload = Future<void> Function();

List<Map<String, dynamic>> _maps(dynamic l) =>
    (l as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();

List<Widget> _appButtons(BuildContext c, Api api, Json d, Reload reload) => [
      PKButton('Approve', small: true, onPressed: () async {
        await runAction(c, () => api.driverAction(d['id'] as int, 'approve'), ok: 'Driver approved');
        await reload();
      }),
      PKButton('Reject', small: true, kind: BtnKind.danger, onPressed: () async {
        await runAction(c, () => api.driverAction(d['id'] as int, 'reject'), ok: 'Application rejected');
        await reload();
      }),
    ];

List<Widget> _spotButtons(BuildContext c, Api api, Json s, Reload reload) => [
      PKButton('Confirm ₱10 & list', small: true, onPressed: () async {
        await runAction(c, () => api.spotAction(s['id'] as int, 'confirm'), ok: 'Driver listed in the queue');
        await reload();
      }),
      PKButton('Decline', small: true, kind: BtnKind.danger, onPressed: () async {
        await runAction(c, () => api.spotAction(s['id'] as int, 'decline'), ok: 'Request declined');
        await reload();
      }),
    ];

/// "Are you sure?" pop-up used before every delete.
Future<bool> _confirm(BuildContext c, {required String title, required String body, String yes = 'Delete'}) async {
  final p = PK.of(c);
  final r = await showDialog<bool>(
    context: c,
    builder: (ctx) => AlertDialog(
      backgroundColor: p.page,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22), side: BorderSide(color: p.edge, width: 1)),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w900)),
      content: Text(body, style: TextStyle(color: p.mut, height: 1.4)),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('Cancel', style: TextStyle(color: p.ink, fontWeight: FontWeight.w800))),
        TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text(yes, style: TextStyle(color: p.red, fontWeight: FontWeight.w900))),
      ],
    ),
  );
  return r == true;
}

String _fmtTime(String iso) {
  final d = DateTime.tryParse(iso)?.toLocal();
  if (d == null) return '';
  const m = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  return '${m[d.month - 1]} ${d.day}, ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
}

class AdminHome extends StatefulWidget {
  const AdminHome({super.key});
  @override
  State<AdminHome> createState() => _AdminHomeState();
}

class _AdminHomeState extends State<AdminHome> {
  String tab = 'dash';

  @override
  Widget build(BuildContext context) {
    final app = context.read<AppState>();
    final wide = MediaQuery.sizeOf(context).width >= 900;

    return Poller<Json>(
      fetch: app.api.adminOverview,
      builder: (context, ov, reload) {
        final n = (ov['pending_applications'] as int) + (ov['pending_spots'] as int);
        final idx = _tabs.indexWhere((t) => t.id == tab);

        final bell = _Bell(
          count: n,
          onTap: () => showGeneralDialog<void>(
            context: context,
            barrierDismissible: true,
            barrierLabel: 'Close notifications',
            barrierColor: Colors.black38,
            transitionDuration: const Duration(milliseconds: 120),
            transitionBuilder: (_, anim, __, child) => FadeTransition(opacity: anim, child: child),
            pageBuilder: (ctx, _, __) => _NotifPanel(
              onOpenRequests: () => setState(() => tab = 'req'),
              onChanged: reload,
            ),
          ),
        );

        final content = Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 30),
          child: _body(context, ov, reload),
        );

        return Scaffold(
          body: Column(children: [
            AppHeader(
              roleLabel: 'Admin',
              actions: [bell],
              trailing: [PKButton('Log out', kind: BtnKind.outline, small: true, onPressed: app.logout)],
            ),
            Expanded(
              child: wide
                  ? Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 1120),
                        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          _Sidebar(tab: tab, badge: n, onTab: (t) => setState(() => tab = t)),
                          Expanded(child: SingleChildScrollView(child: content)),
                        ]),
                      ),
                    )
                  : SingleChildScrollView(child: content),
            ),
          ]),
          bottomNavigationBar: wide
              ? null
              : PKBottomNav(
                  items: [for (final t in _tabs) NavItem(t.label, t.icon)],
                  index: idx < 0 ? 0 : idx,
                  badges: {1: n},
                  onTap: (i) => setState(() => tab = _tabs[i].id),
                ),
        );
      },
    );
  }

  Widget _body(BuildContext context, Json ov, Reload reload) {
    switch (tab) {
      case 'req':
        return const _RequestsTab();
      case 'rts':
        return const _RoutesTab();
      case 'drv':
        return const _DriversTab();
      case 'pax':
        return const _PassengersTab();
      case 'log':
        return const _LogTab();
      default:
        return _DashTab(ov: ov, go: (t) => setState(() => tab = t));
    }
  }
}

class _Sidebar extends StatelessWidget {
  final String tab;
  final int badge;
  final ValueChanged<String> onTab;
  const _Sidebar({required this.tab, required this.badge, required this.onTab});
  @override
  Widget build(BuildContext context) {
    final p = PK.of(context);
    return SizedBox(
      width: 210,
      child: Padding(
        padding: const EdgeInsets.only(top: 18, left: 16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (final t in _tabs)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => onTab(t.id),
                child: Container(
                  height: 44,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                    color: tab == t.id ? p.sun : Colors.transparent,
                    border: tab == t.id ? Border.all(color: p.edge, width: 1) : null,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(children: [
                    Icon(t.icon, size: 18, color: tab == t.id ? p.sunInk : p.mut),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(t.label, style: TextStyle(fontWeight: FontWeight.w800, color: tab == t.id ? p.sunInk : p.mut)),
                    ),
                    if (t.id == 'req' && badge > 0) CountDot(badge),
                  ]),
                ),
              ),
            ),
          const Padding(
            padding: EdgeInsets.fromLTRB(12, 14, 8, 0),
            child: Muted('Tip: the bell next to the theme button shows new requests. Tap it to approve fast.'),
          ),
        ]),
      ),
    );
  }
}

// ───────────────────────── notifications ─────────────────────────

/// Bell button with the red count, sits right next to the theme button in the header.
class _Bell extends StatelessWidget {
  final int count;
  final VoidCallback onTap;
  const _Bell({required this.count, required this.onTap});
  @override
  Widget build(BuildContext context) {
    final p = PK.of(context);
    return Tooltip(
      message: 'Notifications',
      child: Stack(clipBehavior: Clip.none, children: [
        InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: p.card,
              border: Border.all(color: p.edge, width: 1),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(count > 0 ? Icons.notifications_active_outlined : Icons.notifications_none, size: 20, color: p.ink),
          ),
        ),
        if (count > 0) Positioned(top: -6, right: -6, child: CountDot(count)),
      ]),
    );
  }
}

/// Dropdown panel anchored under the header (top right), instead of a centred pop-up.
class _NotifPanel extends StatelessWidget {
  final VoidCallback onOpenRequests;
  final Reload onChanged;
  const _NotifPanel({required this.onOpenRequests, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final api = context.read<AppState>().api;
    final p = PK.of(context);
    final top = MediaQuery.paddingOf(context).top + 62;
    final w = MediaQuery.sizeOf(context).width;
    return Align(
      alignment: Alignment.topRight,
      child: Padding(
        padding: EdgeInsets.only(top: top, right: w < 600 ? 12 : math.max(12, (w - 1120) / 2 + 16), left: 12),
        child: Material(
          color: Colors.transparent,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: 390, maxHeight: MediaQuery.sizeOf(context).height - top - 20),
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: p.card,
                border: Border.all(color: p.edge, width: 1),
                borderRadius: BorderRadius.circular(20),
                boxShadow: [BoxShadow(color: p.shadow, blurRadius: 26, offset: const Offset(0, 10), spreadRadius: -8)],
              ),
              child: Poller<Json>(
                fetch: api.adminRequests,
                every: const Duration(seconds: 3),
                builder: (ctx, data, reload) {
                  final apps = _maps(data['applications']);
                  final spots = _maps(data['spots']);
                  final total = apps.length + spots.length;
                  Future<void> both() async {
                    await reload();
                    await onChanged();
                  }

                  return SingleChildScrollView(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                      Row(children: [
                        const Expanded(child: H2('Notifications')),
                        if (total > 0) PKBadge('$total new', kind: BadgeKind.warn),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          onPressed: () => Navigator.of(ctx).pop(),
                          icon: Icon(Icons.close, size: 20, color: p.mut),
                        ),
                      ]),
                      if (total == 0) emptyNote('No new notifications. You’re all caught up.'),
                      for (final d in apps) ...[
                        Divider(height: 24, color: p.ln),
                        const Text('New driver application', style: TextStyle(fontWeight: FontWeight.w700)),
                        const SizedBox(height: 4),
                        Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                          Text('${d['name']}', style: TextStyle(color: p.ink, fontSize: 13.5)),
                          PlateTag(d['plate_number'] as String?),
                        ]),
                        const SizedBox(height: 8),
                        Wrap(spacing: 8, runSpacing: 8, children: _appButtons(ctx, api, d, both)),
                      ],
                      for (final s in spots) ...[
                        Divider(height: 24, color: p.ln),
                        const Text('Queue spot request', style: TextStyle(fontWeight: FontWeight.w700)),
                        const SizedBox(height: 4),
                        Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                          Text('${s['driver_name']} → ${s['route']} (₱10)', style: TextStyle(color: p.ink, fontSize: 13.5)),
                          PlateTag(s['plate_number'] as String?),
                        ]),
                        const SizedBox(height: 8),
                        Wrap(spacing: 8, runSpacing: 8, children: _spotButtons(ctx, api, s, both)),
                      ],
                      if (total > 0) ...[
                        const SizedBox(height: 14),
                        PKButton('Open Requests page', kind: BtnKind.outline, small: true, onPressed: () {
                          Navigator.of(ctx).pop();
                          onOpenRequests();
                        }),
                      ],
                    ]),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ───────────────────────── dashboard ─────────────────────────

class _DashTab extends StatelessWidget {
  final Json ov;
  final void Function(String) go;
  const _DashTab({required this.ov, required this.go});

  @override
  Widget build(BuildContext context) {
    final apps = ov['pending_applications'] as int;
    final spots = ov['pending_spots'] as int;
    final n = apps + spots;

    Widget stat(String label, Object v, String to, IconData icon) => InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => go(to),
          child: GlassCard(
            margin: EdgeInsets.zero,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(child: Muted(label)),
                Icon(icon, size: 18, color: PK.of(context).g),
              ]),
              Text('$v', style: TextStyle(fontSize: 30, fontWeight: FontWeight.w800, color: PK.of(context).d, height: 1.2)),
            ]),
          ),
        );

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const H1('Welcome, admin'),
      const Muted('Here is what needs your attention.'),
      const SizedBox(height: 14),
      GlassCard(
        child: n > 0
            ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                H2('$n thing(s) need your action'),
                if (apps > 0)
                  PKRow(
                    title: Text('$apps driver application(s)'),
                    subtitle: 'Check the details, then approve or reject.',
                    trailing: [PKButton('Review', small: true, onPressed: () => go('req'))],
                  ),
                if (spots > 0)
                  PKRow(
                    title: Text('$spots queue spot request(s)'),
                    subtitle: 'Collect ₱10, then confirm to list the driver.',
                    trailing: [PKButton('Review', small: true, onPressed: () => go('req'))],
                  ),
              ])
            : const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                H2('You’re all caught up'),
                Muted('New requests appear here and on the bell at the top.'),
              ]),
      ),
      LayoutBuilder(builder: (context, box) {
        final cols = box.maxWidth >= 640 ? 4 : 2;
        final w = (box.maxWidth - 12 * (cols - 1)) / cols;
        return Wrap(spacing: 12, runSpacing: 12, children: [
          SizedBox(width: w, child: stat('Drivers', ov['approved_drivers'] as Object, 'drv', Icons.local_taxi_outlined)),
          SizedBox(width: w, child: stat('Passengers', ov['passengers'] as Object, 'pax', Icons.groups_outlined)),
          SizedBox(width: w, child: stat('In queues now', ov['drivers_in_queues'] as Object, 'rts', Icons.bolt)),
          SizedBox(width: w, child: stat('Routes', ov['open_routes'] as Object, 'rts', Icons.place_outlined)),
        ]);
      }),
      const SizedBox(height: 14),
      const _MlCard(),
      const GlassCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          H2('Quick guide for admins'),
          Muted('1. Requests: approve new drivers (check the plate number).\n2. Requests: when a driver asks for a spot, collect ₱10, then tap Confirm.\n3. Routes: always open. Drivers appear when they get listed. Call the next driver when #1 leaves.\n4. Drivers / Passengers: see everyone who signed up.'),
        ]),
      ),
    ]);
  }
}

/// Machine-learning panel: model quality, retrain button and the hourly prediction chart.
class _MlCard extends StatelessWidget {
  const _MlCard();
  @override
  Widget build(BuildContext context) {
    final api = context.read<AppState>().api;
    final p = PK.of(context);
    return Poller<Json>(
      every: const Duration(seconds: 30),
      fetch: () async {
        final rs = await api.routes();
        final first = rs.isEmpty ? null : rs.first;
        final d = await api.demand(first == null ? 1 : first['id'] as int);
        return <String, dynamic>{'route': first == null ? '' : first['name'], 'model': d['model'], 'curve': d['curve']};
      },
      builder: (context, d, reload) {
        final m = Map<String, dynamic>.from(d['model'] as Map);
        final trained = m['trained'] == true;
        return GlassCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Icon(Icons.auto_awesome, color: p.g, size: 20),
              const SizedBox(width: 8),
              const Expanded(child: H2('Wait-time model')),
            ]),
            Muted(trained
                ? 'Average error about ${m['mae_minutes']} min · trained on ${m['samples']} samples (${m['real_samples']} real).'
                : 'The model is not trained yet.'),
            const SizedBox(height: 12),
            DemandChart(_maps(d['curve'])),
            if ((d['route'] as String).isNotEmpty) Muted('Chart shows the ${d['route']} route.'),
            const SizedBox(height: 12),
            PKButton('Retrain with real data', kind: BtnKind.outline, small: true, icon: Icons.refresh, onPressed: () async {
              final ok = await runAction(context, api.retrain);
              if (ok && context.mounted) toast(context, 'Model retrained');
              await reload();
            }),
          ]),
        );
      },
    );
  }
}

// ───────────────────────── requests ─────────────────────────

class _RequestsTab extends StatelessWidget {
  const _RequestsTab();
  @override
  Widget build(BuildContext context) {
    final api = context.read<AppState>().api;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const H1('Requests'),
      const Muted('Approve new drivers and confirm queue spots here.'),
      const SizedBox(height: 14),
      Poller<Json>(
        fetch: api.adminRequests,
        builder: (context, data, reload) {
          final apps = _maps(data['applications']);
          final spots = _maps(data['spots']);
          final a = GlassCard(
            margin: EdgeInsets.zero,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const H2('1. Driver applications'),
              const Muted('New drivers need your approval before they can ask for a queue spot.'),
              if (apps.isEmpty) emptyNote('No applications waiting.'),
              for (final d in apps)
                Padding(
                  padding: const EdgeInsets.only(top: 14),
                  child: Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
                    SizedBox(
                      width: 190,
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(d['name'] as String, style: const TextStyle(fontWeight: FontWeight.w700)),
                        Muted('@${d['username']} · ${d['email']}'),
                        const SizedBox(height: 4),
                        PlateTag(d['plate_number'] as String?),
                      ]),
                    ),
                    ..._appButtons(context, api, d, reload),
                  ]),
                ),
            ]),
          );
          final s = GlassCard(
            margin: EdgeInsets.zero,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const H2('2. Queue spot requests'),
              const Muted('Collect ₱10 from the driver first, then tap Confirm to list them in the queue.'),
              if (spots.isEmpty) emptyNote('No spot requests waiting.'),
              for (final r in spots)
                Padding(
                  padding: const EdgeInsets.only(top: 14),
                  child: Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
                    SizedBox(
                      width: 190,
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(r['driver_name'] as String, style: const TextStyle(fontWeight: FontWeight.w700)),
                        Muted('Wants a spot on ${r['route']} · ₱10'),
                        const SizedBox(height: 4),
                        PlateTag(r['plate_number'] as String?),
                      ]),
                    ),
                    ..._spotButtons(context, api, r, reload),
                  ]),
                ),
            ]),
          );
          return LayoutBuilder(builder: (context, box) {
            if (box.maxWidth >= 760) {
              return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(child: a),
                const SizedBox(width: 14),
                Expanded(child: s),
              ]);
            }
            return Column(children: [a, const SizedBox(height: 14), s]);
          });
        },
      ),
    ]);
  }
}

// ───────────────────────── routes ─────────────────────────

class _RoutesTab extends StatefulWidget {
  const _RoutesTab();
  @override
  State<_RoutesTab> createState() => _RoutesTabState();
}

class _RoutesTabState extends State<_RoutesTab> {
  final name = TextEditingController();

  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final api = context.read<AppState>().api;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const H1('Routes & queues'),
      const Muted('Routes are always open. Drivers show up here as soon as you confirm their spot. #1 is next.'),
      const SizedBox(height: 14),
      Poller<List<Json>>(
        fetch: api.adminRoutes,
        builder: (context, routes, reload) {
          Widget card(Json r) {
            final entries = _maps(r['entries']);
            return GlassCard(
              margin: EdgeInsets.zero,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Expanded(child: Text(r['name'] as String, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16))),
                  entries.isEmpty ? const PKBadge('No drivers yet', kind: BadgeKind.warn) : PKBadge('${entries.length} in queue'),
                ]),
                const SizedBox(height: 6),
                if (entries.isEmpty)
                  const Muted('Waiting for drivers to join this queue.')
                else
                  divided(context, [
                    for (final e in entries)
                      PKRow(
                        title: Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                          Text('#${e['position']} ${e['driver_name']}'),
                          PlateTag(e['plate_number'] as String?),
                        ]),
                        subtitle: e['position'] == 1 ? 'Next up' : 'Waiting · about ${e['est_wait_min']} min',
                        trailing: [
                          PKButton('Remove', small: true, kind: BtnKind.danger, onPressed: () async {
                            await runAction(context, () => api.removeEntry(e['entry_id'] as int), ok: 'Removed from the queue');
                            await reload();
                          }),
                        ],
                      ),
                  ]),
                const SizedBox(height: 10),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  if (entries.isNotEmpty)
                    PKButton('#1 has left (call next)', small: true, kind: BtnKind.outline, onPressed: () async {
                      await runAction(context, () => api.callNext(r['id'] as int), ok: 'Next driver called');
                      await reload();
                    }),
                  PKButton('Delete route', small: true, kind: BtnKind.danger, icon: Icons.delete_outline, onPressed: () async {
                    final yes = await _confirm(context,
                        title: 'Delete route ${r['name']}?',
                        body: 'The route and its queue are removed from the database. Drivers waiting on it are taken out of the queue and any passenger\'s "My place" on it is cleared.');
                    if (!yes || !context.mounted) return;
                    await runAction(context, () => api.deleteRoute(r['id'] as int), ok: 'Route deleted');
                    await reload();
                  }),
                ]),
              ]),
            );
          }

          return LayoutBuilder(builder: (context, box) {
            final cols = box.maxWidth >= 640 ? 2 : 1;
            final w = (box.maxWidth - 14 * (cols - 1)) / cols;
            return Wrap(spacing: 14, runSpacing: 14, children: [
              for (final r in routes) SizedBox(width: w, child: card(r)),
            ]);
          });
        },
      ),
      const SizedBox(height: 14),
      Builder(builder: (context) {
        final p = PK.of(context);
        return GlassCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const H2('Add a new route'),
            Text('ROUTE NAME', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: p.mut, letterSpacing: .5)),
            const SizedBox(height: 4),
            TextField(controller: name, decoration: const InputDecoration(hintText: 'e.g. Poblacion')),
            const SizedBox(height: 12),
            PKButton('Add route', full: true, onPressed: () async {
              final n = name.text.trim();
              if (n.isEmpty) return;
              final ok = await runAction(context, () => api.addRoute(n), ok: 'Route added');
              if (ok) name.clear();
            }),
          ]),
        );
      }),
    ]);
  }
}

// ───────────────────────── shared list helpers (search + "show more") ─────────────────────────

class _Search extends StatelessWidget {
  final String hint;
  final ValueChanged<String> onChanged;
  const _Search({required this.hint, required this.onChanged});
  @override
  Widget build(BuildContext context) => TextField(
        onChanged: onChanged,
        decoration: InputDecoration(
          hintText: hint,
          isDense: true,
          prefixIcon: Icon(Icons.search, size: 20, color: PK.of(context).mut),
        ),
      );
}

class _FilterChips extends StatelessWidget {
  final List<List<String>> options; // [id, label]
  final String value;
  final ValueChanged<String> onPick;
  const _FilterChips({required this.options, required this.value, required this.onPick});
  @override
  Widget build(BuildContext context) {
    final p = PK.of(context);
    return Wrap(spacing: 8, runSpacing: 8, children: [
      for (final o in options)
        InkWell(
          borderRadius: BorderRadius.circular(99),
          onTap: () => onPick(o[0]),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
            decoration: BoxDecoration(
              color: value == o[0] ? p.okbg : Colors.transparent,
              border: Border.all(color: value == o[0] ? p.g : p.ln),
              borderRadius: BorderRadius.circular(99),
            ),
            child: Text(o[1], style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: value == o[0] ? p.g : p.mut)),
          ),
        ),
    ]);
  }
}

const _pageSize = 20;

// ───────────────────────── drivers ─────────────────────────

class _DriversTab extends StatefulWidget {
  const _DriversTab();
  @override
  State<_DriversTab> createState() => _DriversTabState();
}

class _DriversTabState extends State<_DriversTab> {
  String q = '', filter = 'all';
  int shown = _pageSize;

  @override
  Widget build(BuildContext context) {
    final api = context.read<AppState>().api;
    final p = PK.of(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const H1('Drivers'),
      const Muted('Everyone who signed up as a driver, with their plate number. New drivers wait here for your approval. Delete removes them from the database.'),
      const SizedBox(height: 14),
      _Search(hint: 'Search name, username, plate…', onChanged: (v) => setState(() {
            q = v.trim().toLowerCase();
            shown = _pageSize;
          })),
      const SizedBox(height: 10),
      _FilterChips(
        options: const [['all', 'All'], ['pending', 'Pending'], ['active', 'Active'], ['suspended', 'Suspended']],
        value: filter,
        onPick: (v) => setState(() {
          filter = v;
          shown = _pageSize;
        }),
      ),
      const SizedBox(height: 14),
      Poller<Json>(
        every: const Duration(seconds: 6),
        fetch: () async {
          final drivers = await api.adminDrivers();
          final routes = await api.adminRoutes();
          return <String, dynamic>{
            'drivers': drivers,
            'routes': [for (final r in routes) {'id': r['id'], 'name': r['name']}],
          };
        },
        builder: (context, data, reload) {
          final all = _maps(data['drivers']);
          final routes = _maps(data['routes']);
          final list = all.where((d) {
            if (filter != 'all' && d['status'] != filter) return false;
            if (q.isEmpty) return true;
            final hay = '${d['name']} ${d['username']} ${d['email']} ${d['plate_number'] ?? ''}'.toLowerCase();
            return hay.contains(q);
          }).toList();
          if (all.isEmpty) return emptyNote('No drivers yet.');
          if (list.isEmpty) return emptyNote('No drivers match your search.');
          final page = list.take(shown).toList();

          Widget card(Json d) {
            final status = d['status'] as String;
            final rid = d['route_id'] as int?;
            return GlassCard(
              margin: EdgeInsets.zero,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Avatar(d['name'] as String, size: 38),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                        Text(d['name'] as String, style: const TextStyle(fontWeight: FontWeight.w700)),
                        statusBadge(status),
                      ]),
                      Muted('@${d['username']} · ${d['email']}'),
                      const SizedBox(height: 6),
                      (d['plate_number'] as String?)?.isNotEmpty == true ? PlateTag(d['plate_number'] as String?) : const Muted('No plate number on file'),
                    ]),
                  ),
                ]),
                const SizedBox(height: 10),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  if (status == 'pending') ..._appButtons(context, api, d, reload),
                  if (status == 'active')
                    PKButton('Suspend', small: true, kind: BtnKind.danger, onPressed: () async {
                      await runAction(context, () => api.driverAction(d['id'] as int, 'suspend'), ok: 'Driver suspended');
                      await reload();
                    }),
                  if (status == 'suspended')
                    PKButton('Restore', small: true, kind: BtnKind.outline, onPressed: () async {
                      await runAction(context, () => api.driverAction(d['id'] as int, 'restore'), ok: 'Driver restored');
                      await reload();
                    }),
                  PKButton('Delete', small: true, kind: BtnKind.danger, icon: Icons.delete_outline, onPressed: () async {
                    final yes = await _confirm(context,
                        title: 'Delete ${d['name']}?',
                        body: 'This driver is removed from the database for good: the account, queue spot and requests. They cannot log in again.');
                    if (!yes || !context.mounted) return;
                    await runAction(context, () => api.deleteDriver(d['id'] as int), ok: 'Driver deleted');
                    await reload();
                  }),
                ]),
                if (status == 'active') ...[
                  const SizedBox(height: 10),
                  Text('ROUTE', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: p.mut, letterSpacing: .5)),
                  const SizedBox(height: 4),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    decoration: BoxDecoration(color: p.fill, border: Border.all(color: p.ln), borderRadius: BorderRadius.circular(12)),
                    child: DropdownButton<int>(
                      value: routes.any((r) => r['id'] == rid) ? rid : null,
                      hint: const Text('Pick a route'),
                      isExpanded: true,
                      underline: const SizedBox.shrink(),
                      items: [
                        for (final r in routes) DropdownMenuItem<int>(value: r['id'] as int, child: Text(r['name'] as String)),
                      ],
                      onChanged: (v) async {
                        if (v == null) return;
                        await runAction(context, () => api.setDriverRoute(d['id'] as int, v), ok: 'Route changed');
                        await reload();
                      },
                    ),
                  ),
                ],
              ]),
            );
          }

          return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Padding(padding: const EdgeInsets.only(bottom: 10), child: Muted('${list.length} driver(s)')),
            LayoutBuilder(builder: (context, box) {
              final cols = box.maxWidth >= 640 ? 2 : 1;
              final w = (box.maxWidth - 14 * (cols - 1)) / cols;
              return Wrap(spacing: 14, runSpacing: 14, children: [
                for (final d in page) SizedBox(width: w, child: card(d)),
              ]);
            }),
            if (list.length > shown)
              Padding(
                padding: const EdgeInsets.only(top: 14),
                child: Center(child: PKButton('Show more (${list.length - shown})', kind: BtnKind.outline, small: true, onPressed: () => setState(() => shown += _pageSize))),
              ),
          ]);
        },
      ),
    ]);
  }
}

// ───────────────────────── passengers ─────────────────────────

class _PassengersTab extends StatefulWidget {
  const _PassengersTab();
  @override
  State<_PassengersTab> createState() => _PassengersTabState();
}

class _PassengersTabState extends State<_PassengersTab> {
  String q = '';
  int shown = _pageSize;

  @override
  Widget build(BuildContext context) {
    final api = context.read<AppState>().api;
    final p = PK.of(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const H1('Passengers'),
      const Muted('Everyone who signed up as a passenger. They are active right away. Delete removes them from the database.'),
      const SizedBox(height: 14),
      _Search(hint: 'Search name, username, email…', onChanged: (v) => setState(() {
            q = v.trim().toLowerCase();
            shown = _pageSize;
          })),
      const SizedBox(height: 14),
      Poller<List<Json>>(
        every: const Duration(seconds: 8),
        fetch: api.adminPassengers,
        builder: (context, all, reload) {
          if (all.isEmpty) return emptyNote('No passengers yet.');
          final list = all.where((u) {
            if (q.isEmpty) return true;
            return '${u['name']} ${u['username']} ${u['email']}'.toLowerCase().contains(q);
          }).toList();
          if (list.isEmpty) return emptyNote('No passengers match your search.');
          final page = list.take(shown).toList();
          return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Padding(padding: const EdgeInsets.only(bottom: 10), child: Muted('${list.length} passenger(s)')),
            GlassCard(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: divided(context, [
                for (final u in page)
                  PKRow(
                    leading: Avatar(u['name'] as String, size: 38),
                    title: Text(u['name'] as String),
                    subtitle: '@${u['username']} · ${u['email']}',
                    trailing: [
                      if ((u['favorite_route'] as String?) != null)
                        Row(mainAxisSize: MainAxisSize.min, children: [
                          Icon(Icons.home_rounded, size: 14, color: p.g),
                          const SizedBox(width: 4),
                          Text(u['favorite_route'] as String, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: p.g)),
                        ])
                      else
                        statusBadge('active'),
                      IconButton(
                        tooltip: 'Delete passenger',
                        visualDensity: VisualDensity.compact,
                        icon: Icon(Icons.delete_outline, color: p.red, size: 22),
                        onPressed: () async {
                          final yes = await _confirm(context,
                              title: 'Delete ${u['name']}?',
                              body: 'This passenger is removed from the database for good. They cannot log in again.');
                          if (!yes || !context.mounted) return;
                          await runAction(context, () => api.deletePassenger(u['id'] as int), ok: 'Passenger deleted');
                          await reload();
                        },
                      ),
                    ],
                  ),
              ]),
            ),
            if (list.length > shown)
              Center(child: PKButton('Show more (${list.length - shown})', kind: BtnKind.outline, small: true, onPressed: () => setState(() => shown += _pageSize))),
          ]);
        },
      ),
    ]);
  }
}

// ───────────────────────── history ─────────────────────────

class _LogTab extends StatelessWidget {
  const _LogTab();
  @override
  Widget build(BuildContext context) {
    final api = context.read<AppState>().api;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const H1('History'),
      const Muted('Everything that happened, newest first.'),
      const SizedBox(height: 14),
      Poller<List<Json>>(
        fetch: api.adminLog,
        builder: (context, list, _) => GlassCard(
          child: list.isEmpty
              ? emptyNote('Nothing yet.')
              : divided(context, [
                  for (final l in list) PKRow(title: Text(l['text'] as String), subtitle: _fmtTime(l['at'] as String)),
                ]),
        ),
      ),
    ]);
  }
}
