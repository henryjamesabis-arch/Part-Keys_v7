import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../api.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/shell.dart';
import '../widgets/tricycle.dart';

const _userTabs = [NavItem('Routes', Icons.place_outlined), NavItem('Profile', Icons.person_outline)];
const _pink = Color(0xFFE53935); // heart red

class PassengerHome extends StatefulWidget {
  const PassengerHome({super.key});
  @override
  State<PassengerHome> createState() => _PassengerHomeState();
}

class _PassengerHomeState extends State<PassengerHome> {
  int tab = 0;
  Map<String, dynamic>? route;

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final u = app.user!;
    Widget body;
    if (tab == 1) {
      body = ProfileTab(u);
    } else if (route != null) {
      body = _RouteDetail(route: route!, onBack: () => setState(() => route = null));
    } else {
      body = _RouteList(user: u, onOpen: (r) => setState(() => route = r));
    }
    return UserShell(
      roleLabel: 'Passenger',
      headerCenter: _PlaceChip(
        onTap: () {
          final id = u.favoriteRouteId;
          if (id != null) {
            setState(() {
              tab = 0;
              route = {'id': id, 'name': u.favoriteRoute};
            });
          } else {
            _pickPlace(context);
          }
        },
        onLongPress: () => _pickPlace(context),
      ),
      items: _userTabs,
      index: tab,
      onTab: (i) => setState(() {
        tab = i;
        route = null;
      }),
      child: body,
    );
  }
}

// ───────────────────────── "My place" (favorite route) ─────────────────────────

/// Liquid-glass chip in the header: the route where the passenger lives + how many drivers are queued there.
class _PlaceChip extends StatelessWidget {
  final VoidCallback onTap, onLongPress;
  const _PlaceChip({required this.onTap, required this.onLongPress});

  @override
  Widget build(BuildContext context) {
    final p = PK.of(context);
    final app = context.watch<AppState>();
    final u = app.user!;
    final fav = u.favoriteRoute;

    Widget chip(int? count) => GestureDetector(
          onLongPress: onLongPress,
          child: LiquidGlass(
            onTap: onTap,
            radius: 20,
            padding: const EdgeInsets.fromLTRB(10, 6, 12, 6),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: p.sun,
                  border: Border.all(color: p.edge, width: 1),
                ),
                child: Icon(fav == null ? Icons.add_location_alt_outlined : Icons.home_rounded, size: 15, color: p.sunInk),
              ),
              const SizedBox(width: 9),
              Flexible(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                  Text('MY PLACE', style: TextStyle(fontSize: 8.5, fontWeight: FontWeight.w800, letterSpacing: 1.3, color: p.mut)),
                  Text(fav ?? 'Set where you live',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: p.d, height: 1.15)),
                ]),
              ),
              if (fav != null && count != null) ...[
                const SizedBox(width: 10),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: count > 0 ? p.okbg : p.ambbg,
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: Text(
                    count > 0 ? '$count in queue' : 'No drivers yet',
                    style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: count > 0 ? p.g : p.amb),
                  ),
                ),
              ],
            ]),
          ),
        );

    if (fav == null) return chip(null);
    final api = app.api;
    return Poller<List<Json>>(
      every: const Duration(seconds: 6),
      fetch: api.routes,
      placeholder: chip(null),
      builder: (context, routes, _) {
        final r = routes.where((x) => x['id'] == u.favoriteRouteId).toList();
        return chip(r.isEmpty ? null : r.first['count'] as int);
      },
    );
  }
}

Future<void> _pickPlace(BuildContext context) {
  return showDialog<void>(
    context: context,
    barrierColor: Colors.black54,
    builder: (_) => const _PlacePicker(),
  );
}

class _PlacePicker extends StatelessWidget {
  const _PlacePicker();
  @override
  Widget build(BuildContext context) {
    final p = PK.of(context);
    final app = context.watch<AppState>();
    final cur = app.user?.favoriteRouteId;
    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.all(16),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 380, maxHeight: 520),
        child: LiquidGlass(
          radius: 26,
          padding: const EdgeInsets.all(18),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              const Expanded(child: H2('Where do you live?')),
              IconButton(onPressed: () => Navigator.of(context).pop(), icon: Icon(Icons.close, color: p.mut)),
            ]),
            const Muted('Pick your route. It stays in the header so you can see its queue at a glance.'),
            const SizedBox(height: 10),
            Flexible(
              child: FutureBuilder<List<Json>>(
                future: app.api.routes(),
                builder: (context, snap) {
                  if (snap.connectionState != ConnectionState.done) {
                    return const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()));
                  }
                  final routes = snap.data ?? const <Json>[];
                  return ListView(shrinkWrap: true, children: [
                    for (final r in routes)
                      ListTile(
                        dense: true,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 6),
                        leading: Icon(r['id'] == cur ? Icons.favorite : Icons.place_outlined, color: r['id'] == cur ? _pink : p.mut),
                        title: Text(r['name'] as String, style: const TextStyle(fontWeight: FontWeight.w800)),
                        trailing: r['id'] == cur ? Icon(Icons.check_circle, color: p.g, size: 20) : null,
                        onTap: () async {
                          final ok = await runAction(context, () => app.setFavorite(r['id'] as int));
                          if (ok && context.mounted) {
                            Navigator.of(context).pop();
                          }
                        },
                      ),
                    if (cur != null)
                      TextButton(
                        onPressed: () async {
                          await runAction(context, () => app.setFavorite(null));
                          if (context.mounted) Navigator.of(context).pop();
                        },
                        child: Text('Remove my place', style: TextStyle(color: p.red)),
                      ),
                  ]);
                },
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

// ───────────────────────── routes ─────────────────────────

class _RouteList extends StatelessWidget {
  final AppUser user;
  final void Function(Map<String, dynamic>) onOpen;
  const _RouteList({required this.user, required this.onOpen});

  @override
  Widget build(BuildContext context) {
    final p = PK.of(context);
    final app = context.watch<AppState>();
    final api = app.api;
    final narrow = MediaQuery.sizeOf(context).width < 520;
    final ti = trikeIndexFor(user.id);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      // hero
      Container(
        width: double.infinity,
        clipBehavior: Clip.antiAlias,
        padding: EdgeInsets.fromLTRB(20, 18, narrow ? 8 : 20, 16),
        decoration: BoxDecoration(
          color: p.sun,
          border: Border.all(color: p.edge, width: 1),
          borderRadius: BorderRadius.circular(26),
          boxShadow: [BoxShadow(color: p.shadow, blurRadius: 26, offset: const Offset(0, 10), spreadRadius: -8)],
        ),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('HI, ${user.firstName.toUpperCase()}',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900, letterSpacing: 1.6, color: p.sunInk.withOpacity(.7))),
              const SizedBox(height: 4),
              Text('Where to today?',
                  style: TextStyle(fontSize: narrow ? 26 : 34, fontWeight: FontWeight.w900, height: 1.05, letterSpacing: -.8, color: p.sunInk)),
              const SizedBox(height: 6),
              Text('Pick a route to see who is next in line. Updates live.',
                  style: TextStyle(fontSize: 13, color: p.sunInk.withOpacity(.8), height: 1.35)),
            ]),
          ),
          Float(child: TrikeImage(ti, width: narrow ? 100 : 150)),
        ]),
      ),
      const SizedBox(height: 20),
      Row(children: [
        const Expanded(child: H2('Routes')),
        Icon(Icons.favorite_border, size: 15, color: p.mut),
        const SizedBox(width: 5),
        Text('Tap the heart to save where you live', style: TextStyle(fontSize: 11.5, color: p.mut)),
      ]),
      const SizedBox(height: 6),
      Poller<List<Json>>(
        fetch: api.routes,
        builder: (context, routes, _) {
          if (routes.isEmpty) return const GlassCard(child: Muted('No routes yet. Check again soon.'));
          final sorted = [...routes]..sort((a, b) {
              final fa = a['id'] == user.favoriteRouteId ? 0 : 1, fb = b['id'] == user.favoriteRouteId ? 0 : 1;
              return fa.compareTo(fb);
            });
          return LayoutBuilder(builder: (context, box) {
            final cols = box.maxWidth >= 520 ? 2 : 1;
            final w = (box.maxWidth - 16 * (cols - 1)) / cols;
            return Wrap(spacing: 16, runSpacing: 16, children: [
              for (var k = 0; k < sorted.length; k++)
                SizedBox(
                  width: w,
                  child: Reveal(
                    delay: Duration(milliseconds: 70 * k),
                    child: _RouteTile(
                    route: sorted[k],
                    fav: sorted[k]['id'] == user.favoriteRouteId,
                    onOpen: () => onOpen(sorted[k]),
                    onFav: () => runAction(
                      context,
                      () => app.setFavorite(sorted[k]['id'] == user.favoriteRouteId ? null : sorted[k]['id'] as int),
                      ok: sorted[k]['id'] == user.favoriteRouteId ? 'Removed from My place' : '${sorted[k]['name']} saved as My place',
                    ),
                  ),
                  ),
                ),
            ]);
          });
        },
      ),
    ]);
  }
}

class _RouteTile extends StatelessWidget {
  final Json route;
  final bool fav;
  final VoidCallback onOpen, onFav;
  const _RouteTile({required this.route, required this.fav, required this.onOpen, required this.onFav});

  @override
  Widget build(BuildContext context) {
    final p = PK.of(context);
    final i = trikeIndexFor(route['id'] as int);
    final c = trikeColors[i];
    final fg = onTrike(c);
    final count = route['count'] as int;
    return GestureDetector(
      onTap: onOpen,
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: p.card,
          border: Border.all(color: p.edge, width: 1),
          borderRadius: BorderRadius.circular(22),
          boxShadow: [BoxShadow(color: p.shadow, blurRadius: 26, offset: const Offset(0, 10), spreadRadius: -8)],
        ),
        child: Column(children: [
          Container(
            height: 92,
            color: c,
            child: Stack(children: [
              Positioned(right: 10, bottom: 0, child: TrikeImage(i, width: 96)),
              Positioned(
                left: 16,
                top: 14,
                right: 120,
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(route['name'] as String,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontWeight: FontWeight.w900, fontSize: 20, color: fg, letterSpacing: -.4)),
                  if (fav)
                    Container(
                      margin: const EdgeInsets.only(top: 4),
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(color: fg.withOpacity(.18), borderRadius: BorderRadius.circular(99)),
                      child: Text('MY PLACE', style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w900, letterSpacing: 1, color: fg)),
                    ),
                ]),
              ),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 4, 10),
            child: Row(children: [
              count > 0 ? PKBadge('$count in queue') : const PKBadge('No drivers yet', kind: BadgeKind.warn),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  route['next_driver'] != null ? 'Next: ${route['next_driver']}' : 'Waiting for drivers',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: p.mut, fontSize: 12.5),
                ),
              ),
              IconButton(
                tooltip: fav ? 'Remove my place' : 'Save as my place',
                icon: Icon(fav ? Icons.favorite : Icons.favorite_border, color: fav ? _pink : p.mut, size: 22),
                onPressed: onFav,
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}

class _RouteDetail extends StatelessWidget {
  final Map<String, dynamic> route;
  final VoidCallback onBack;
  const _RouteDetail({required this.route, required this.onBack});

  @override
  Widget build(BuildContext context) {
    final p = PK.of(context);
    final app = context.watch<AppState>();
    final api = app.api;
    final id = route['id'] as int;
    final isFav = app.user?.favoriteRouteId == id;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        PKButton('Routes', icon: Icons.arrow_back, kind: BtnKind.outline, small: true, onPressed: onBack),
        const Spacer(),
        TextButton.icon(
          onPressed: () => runAction(
            context,
            () => app.setFavorite(isFav ? null : id),
            ok: isFav ? 'Removed from My place' : 'Saved as My place',
          ),
          icon: Icon(isFav ? Icons.favorite : Icons.favorite_border, size: 18, color: isFav ? _pink : p.mut),
          label: Text(isFav ? 'My place' : 'Save as my place', style: TextStyle(color: isFav ? _pink : p.mut, fontWeight: FontWeight.w800)),
        ),
      ]),
      const SizedBox(height: 12),
      Poller<Json>(
        key: ValueKey('rq$id'),
        fetch: () => api.routeQueue(id),
        builder: (context, data, _) => QueueCards(data: data),
      ),
      Poller<Json>(
        key: ValueKey('dm$id'),
        every: const Duration(seconds: 60),
        fetch: () => api.demand(id),
        builder: (context, d, _) => GlassCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const H2('Typical wait by hour'),
            const Muted('Estimated by a machine-learning model.'),
            const SizedBox(height: 12),
            DemandChart((d['curve'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList()),
          ]),
        ),
      ),
    ]);
  }
}

/// Route banner + the drivers in line, shown as numbered tickets. Used by passengers AND drivers.
class QueueCards extends StatelessWidget {
  final Json data;
  final int? highlightDriverId;
  const QueueCards({super.key, required this.data, this.highlightDriverId});

  @override
  Widget build(BuildContext context) {
    final p = PK.of(context);
    final entries = (data['entries'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    final route = Map<String, dynamic>.from(data['route'] as Map);
    final name = route['name'] as String;
    final i = trikeIndexFor((route['id'] as int?) ?? 0);
    final c = trikeColors[i];
    final fg = onTrike(c);
    return Column(children: [
      Container(
        width: double.infinity,
        clipBehavior: Clip.antiAlias,
        margin: const EdgeInsets.only(bottom: 16),
        padding: const EdgeInsets.fromLTRB(18, 16, 8, 14),
        decoration: BoxDecoration(
          color: c,
          border: Border.all(color: p.edge, width: 1),
          borderRadius: BorderRadius.circular(24),
          boxShadow: [BoxShadow(color: p.shadow, blurRadius: 26, offset: const Offset(0, 10), spreadRadius: -8)],
        ),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('ROUTE', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, letterSpacing: 1.6, color: fg.withOpacity(.75))),
              Text(name, style: TextStyle(fontSize: 30, fontWeight: FontWeight.w900, height: 1.05, letterSpacing: -.8, color: fg)),
              const SizedBox(height: 6),
              Text(
                entries.isEmpty ? 'Waiting for drivers to join.' : '${entries.length} driver(s) in line · #1 is next',
                style: TextStyle(fontSize: 13, color: fg.withOpacity(.9)),
              ),
            ]),
          ),
          Float(child: TrikeImage(i, width: 120)),
        ]),
      ),
      GlassCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const H2('Drivers in queue'),
          if (entries.isEmpty)
            emptyNote('No drivers in the queue yet. They will show up here the moment they join.')
          else
            for (var k = 0; k < entries.length; k++)
              Reveal(
                delay: Duration(milliseconds: 60 * k),
                child: _QueueRow(e: entries[k], mine: entries[k]['driver_id'] == highlightDriverId),
              ),
        ]),
      ),
    ]);
  }
}

class _QueueRow extends StatelessWidget {
  final Json e;
  final bool mine;
  const _QueueRow({required this.e, required this.mine});

  @override
  Widget build(BuildContext context) {
    final p = PK.of(context);
    final pos = e['position'] as int;
    final first = pos == 1;
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: mine ? p.sun.withOpacity(.35) : p.fill,
        border: Border.all(color: mine ? p.g : p.ln, width: mine ? 1.4 : 1),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(children: [
        Container(
          width: 40,
          height: 40,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: first ? p.sun : p.card,
            shape: BoxShape.circle,
            border: Border.all(color: p.edge, width: 1),
          ),
          child: Text('$pos', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16, color: first ? p.sunInk : p.ink)),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${e['driver_name']}${mine ? '  (you)' : ''}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
            const SizedBox(height: 3),
            Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
              PlateTag(e['plate_number'] as String?),
              Text(first ? 'Ready now' : 'About ${e['est_wait_min']} min', style: TextStyle(color: p.mut, fontSize: 12)),
            ]),
          ]),
        ),
        first ? const PKBadge('On deck') : const PKBadge('Waiting', kind: BadgeKind.warn),
      ]),
    );
  }
}
