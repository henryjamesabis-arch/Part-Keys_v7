import 'dart:async';
import 'dart:convert';
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../api.dart';
import '../state.dart';
import '../theme.dart';

// ───────────────────────── background + glass ─────────────────────────

/// Blur strength of frosted panels. Set to 0 to turn the blur off (fastest on weak devices).
const double kGlassBlur = 14;

/// Terminal photo with a soft neutral wash, so frosted glass panels stay readable. Painted once.
class NeonBackground extends StatelessWidget {
  final Widget child;
  const NeonBackground({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final p = PK.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Stack(fit: StackFit.expand, children: [
      Positioned.fill(
        child: IgnorePointer(
          child: RepaintBoundary(
            child: Stack(fit: StackFit.expand, children: [
              ColoredBox(color: p.page),
              Image.asset(
                'assets/bg.jpg',
                fit: BoxFit.cover,
                alignment: const Alignment(-.1, .1),
                filterQuality: FilterQuality.low,
                gaplessPlayback: true,
                errorBuilder: (_, __, ___) => const SizedBox.shrink(),
              ),
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: dark
                        ? const [Color(0x990F1517), Color(0xCC0F1517)]
                        : const [Color(0x40FFFFFF), Color(0x80E9EEED)],
                  ),
                ),
              ),
            ]),
          ),
        ),
      ),
      child,
    ]);
  }
}

/// Frosted-glass clip: blurs whatever is behind [child] (a no-op when [kGlassBlur] is 0).
class Frosted extends StatelessWidget {
  final Widget child;
  final double radius;
  final double? sigma;
  const Frosted({super.key, required this.child, this.radius = 18, this.sigma});
  @override
  Widget build(BuildContext context) {
    final s = sigma ?? kGlassBlur;
    final r = BorderRadius.circular(radius);
    if (s <= 0) return ClipRRect(borderRadius: r, child: child);
    return ClipRRect(
      borderRadius: r,
      child: BackdropFilter(filter: ImageFilter.blur(sigmaX: s, sigmaY: s), child: child),
    );
  }
}

/// Decoration of a liquid-glass panel: soft white gradient, light rim, gentle shadow.
BoxDecoration glassBox(BuildContext context, {double radius = 18}) {
  final p = PK.of(context);
  final dark = Theme.of(context).brightness == Brightness.dark;
  return BoxDecoration(
    gradient: LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [
        Colors.white.withOpacity(dark ? .16 : .66),
        Colors.white.withOpacity(dark ? .07 : .42),
      ],
    ),
    border: Border.all(color: p.edge, width: 1),
    borderRadius: BorderRadius.circular(radius),
    boxShadow: [BoxShadow(color: p.shadow, blurRadius: 28, offset: const Offset(0, 10), spreadRadius: -8)],
  );
}

// ───────────────────────── animations ─────────────────────────

/// Fades + slides + pops a widget in the first time it appears (optionally after a [delay], for staggered lists).
class Reveal extends StatefulWidget {
  final Widget child;
  final Duration delay;
  const Reveal({super.key, required this.child, this.delay = Duration.zero});
  @override
  State<Reveal> createState() => _RevealState();
}

class _RevealState extends State<Reveal> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 520));
  late final Animation<double> _a = CurvedAnimation(parent: _c, curve: Curves.easeOutBack);

  @override
  void initState() {
    super.initState();
    if (widget.delay == Duration.zero) {
      _c.forward();
    } else {
      Future<void>.delayed(widget.delay, () {
        if (mounted) _c.forward();
      });
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _a,
        child: widget.child,
        builder: (_, child) {
          final t = _a.value;
          return Opacity(
            opacity: t.clamp(0.0, 1.0),
            child: Transform.translate(
              offset: Offset(0, 26 * (1 - t)),
              child: Transform.scale(scale: .96 + .04 * t, child: child),
            ),
          );
        },
      );
}

/// Gentle up-and-down floating, used for the tricycle pictures.
class Float extends StatefulWidget {
  final Widget child;
  final double distance;
  const Float({super.key, required this.child, this.distance = 5});
  @override
  State<Float> createState() => _FloatState();
}

class _FloatState extends State<Float> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1800))..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        child: widget.child,
        builder: (_, child) => Transform.translate(
          offset: Offset(0, -widget.distance * Curves.easeInOut.transform(_c.value)),
          child: child,
        ),
      );
}

/// Shrinks a little while pressed (works around any tappable child without stealing its taps).
class PressScale extends StatefulWidget {
  final Widget child;
  const PressScale({super.key, required this.child});
  @override
  State<PressScale> createState() => _PressScaleState();
}

class _PressScaleState extends State<PressScale> {
  bool _down = false;
  @override
  Widget build(BuildContext context) => Listener(
        onPointerDown: (_) => setState(() => _down = true),
        onPointerUp: (_) => setState(() => _down = false),
        onPointerCancel: (_) => setState(() => _down = false),
        child: AnimatedScale(
          scale: _down ? .95 : 1,
          duration: const Duration(milliseconds: 110),
          curve: Curves.easeOut,
          child: widget.child,
        ),
      );
}

// ───────────────────────── small building blocks ─────────────────────────

class Logo extends StatelessWidget {
  final double size;
  const Logo(this.size, {super.key});
  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        boxShadow: [BoxShadow(color: Colors.black45, blurRadius: size * .3, offset: Offset(0, size * .1))],
      ),
      child: ClipOval(child: Image.asset('assets/logo.webp', width: size, height: size, fit: BoxFit.cover)),
    );
  }
}

class GlassCard extends StatelessWidget {
  final Widget child;
  final EdgeInsets padding;
  final EdgeInsets margin;
  final double radius;
  const GlassCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(18),
    this.margin = const EdgeInsets.only(bottom: 14),
    this.radius = 16,
  });
  @override
  Widget build(BuildContext context) {
    return Reveal(
      child: Container(
        width: double.infinity,
        margin: margin,
        decoration: glassBox(context, radius: radius),
        child: Frosted(
          radius: radius,
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

enum BadgeKind { ok, warn, bad }

class PKBadge extends StatelessWidget {
  final String text;
  final BadgeKind kind;
  const PKBadge(this.text, {super.key, this.kind = BadgeKind.ok});
  @override
  Widget build(BuildContext context) {
    final p = PK.of(context);
    final bg = kind == BadgeKind.ok ? p.okbg : p.ambbg;
    final fg = kind == BadgeKind.ok ? p.g : (kind == BadgeKind.warn ? p.amb : p.red);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(99)),
      child: Text(text, style: TextStyle(color: fg, fontSize: 12, fontWeight: FontWeight.w700)),
    );
  }
}

Widget statusBadge(String status) {
  switch (status) {
    case 'active':
      return const PKBadge('Active');
    case 'pending':
      return const PKBadge('Pending', kind: BadgeKind.warn);
    default:
      final s = status.isEmpty ? '' : status[0].toUpperCase() + status.substring(1);
      return PKBadge(s, kind: BadgeKind.bad);
  }
}

class Avatar extends StatelessWidget {
  final String name;
  final double size;
  const Avatar(this.name, {super.key, this.size = 40});
  @override
  Widget build(BuildContext context) {
    final hue = name.codeUnits.fold<int>(0, (a, c) => a + c) % 360;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: HSLColor.fromAHSL(1, hue.toDouble(), .5, .38).toColor(),
      ),
      child: Text(
        name.isEmpty ? '?' : name[0].toUpperCase(),
        style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: size * .42),
      ),
    );
  }
}

enum BtnKind { solid, outline, danger }

class PKButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final BtnKind kind;
  final bool small;
  final bool full;
  final bool busy;
  final IconData? icon;
  final Color? bg;
  final Color? fg;
  const PKButton(
    this.label, {
    super.key,
    this.onPressed,
    this.kind = BtnKind.solid,
    this.small = false,
    this.full = false,
    this.busy = false,
    this.icon,
    this.bg,
    this.fg,
  });

  @override
  Widget build(BuildContext context) {
    final p = PK.of(context);
    final h = small ? 36.0 : 46.0;
    final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(12));
    final text = TextStyle(fontWeight: FontWeight.w700, fontSize: small ? 13 : 15);
    final child = busy
        ? SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(strokeWidth: 2.4, color: kind == BtnKind.solid ? p.sunInk : p.ink))
        : Row(mainAxisSize: MainAxisSize.min, children: [
            if (icon != null) ...[Icon(icon, size: small ? 16 : 18), const SizedBox(width: 8)],
            Flexible(child: Text(label, overflow: TextOverflow.ellipsis)),
          ]);
    final cb = busy ? null : onPressed;
    Widget b;
    if (kind == BtnKind.solid) {
      final on = cb != null;
      final fill = (bg ?? p.sun).withOpacity(on ? 1 : .5);
      b = Container(
        decoration: BoxDecoration(
          color: fill,
          border: Border.all(color: Colors.white.withOpacity(.45), width: 1),
          borderRadius: BorderRadius.circular(14),
          boxShadow: on ? [BoxShadow(color: p.shadow, blurRadius: 18, offset: const Offset(0, 6), spreadRadius: -4)] : null,
        ),
        child: FilledButton(
          onPressed: cb,
          style: FilledButton.styleFrom(
            backgroundColor: Colors.transparent,
            disabledBackgroundColor: Colors.transparent,
            shadowColor: Colors.transparent,
            foregroundColor: fg ?? p.sunInk,
            disabledForegroundColor: (fg ?? p.sunInk).withOpacity(.6),
            minimumSize: Size(small ? 0 : 64, h),
            padding: EdgeInsets.symmetric(horizontal: small ? 13 : 18),
            shape: shape,
            textStyle: text,
          ),
          child: child,
        ),
      );
    } else {
      final c = kind == BtnKind.danger ? p.red : p.ink;
      b = OutlinedButton(
        onPressed: cb,
        style: OutlinedButton.styleFrom(
          foregroundColor: c,
          backgroundColor: p.card,
          side: BorderSide(color: kind == BtnKind.danger ? p.red : p.edge, width: 1.2),
          minimumSize: Size(small ? 0 : 64, h),
          padding: EdgeInsets.symmetric(horizontal: small ? 13 : 18),
          shape: shape,
          textStyle: text,
        ),
        child: child,
      );
    }
    b = PressScale(child: b);
    return full ? SizedBox(width: double.infinity, child: b) : b;
  }
}

class PKRow extends StatelessWidget {
  final Widget title;
  final String? subtitle;
  final List<Widget> trailing;
  final Widget? leading;
  const PKRow({super.key, required this.title, this.subtitle, this.trailing = const [], this.leading});
  @override
  Widget build(BuildContext context) {
    final p = PK.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(children: [
        if (leading != null) ...[leading!, const SizedBox(width: 12)],
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            DefaultTextStyle.merge(style: const TextStyle(fontWeight: FontWeight.w700), child: title),
            if (subtitle != null) Text(subtitle!, style: TextStyle(color: p.mut, fontSize: 13)),
          ]),
        ),
        if (trailing.isNotEmpty) ...[
          const SizedBox(width: 8),
          Flexible(
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              alignment: WrapAlignment.end,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: trailing,
            ),
          ),
        ],
      ]),
    );
  }
}

/// Puts a thin divider between children.
Widget divided(BuildContext context, List<Widget> kids) {
  final p = PK.of(context);
  final out = <Widget>[];
  for (var i = 0; i < kids.length; i++) {
    if (i > 0) out.add(Divider(height: 1, thickness: 1, color: p.ln));
    out.add(kids[i]);
  }
  return Column(crossAxisAlignment: CrossAxisAlignment.start, children: out);
}

class Muted extends StatelessWidget {
  final String text;
  final TextAlign? align;
  const Muted(this.text, {super.key, this.align});
  @override
  Widget build(BuildContext context) =>
      Text(text, textAlign: align, style: TextStyle(color: PK.of(context).mut, fontSize: 13, height: 1.45));
}

class H1 extends StatelessWidget {
  final String text;
  const H1(this.text, {super.key});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(text, style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: PK.of(context).d)),
      );
}

class H2 extends StatelessWidget {
  final String text;
  const H2(this.text, {super.key});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(text, style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: PK.of(context).d)),
      );
}

Widget emptyNote(String t) => Padding(padding: const EdgeInsets.symmetric(vertical: 10), child: Muted(t));

void toast(BuildContext context, String msg) {
  final m = ScaffoldMessenger.maybeOf(context);
  if (m == null) return;
  m.hideCurrentSnackBar();
  m.showSnackBar(SnackBar(
    content: Text(msg, textAlign: TextAlign.center),
    duration: const Duration(milliseconds: 2400),
    margin: const EdgeInsets.fromLTRB(24, 0, 24, 90),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
  ));
}

/// Runs an API action, shows a toast on success or the error message on failure.
Future<bool> runAction(BuildContext context, Future<dynamic> Function() fn, {String? ok}) async {
  try {
    await fn();
    if (context.mounted && ok != null) toast(context, ok);
    return true;
  } on ApiException catch (e) {
    if (e.status == 401 && context.mounted) {
      context.read<AppState>().logout();
    } else if (context.mounted) {
      toast(context, e.message);
    }
    return false;
  }
}

class ThemeButton extends StatelessWidget {
  const ThemeButton({super.key});
  @override
  Widget build(BuildContext context) {
    final p = PK.of(context);
    return Tooltip(
      message: 'Switch light or dark mode',
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => context.read<AppState>().toggleTheme(),
        child: Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            color: p.card,
            border: Border.all(color: p.edge, width: 1),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(Theme.of(context).brightness == Brightness.dark ? Icons.light_mode : Icons.dark_mode, size: 18, color: p.ink),
        ),
      ),
    );
  }
}

// ───────────────────────── liquid glass + plate tag ─────────────────────────

/// Frosted-glass tappable panel.
class LiquidGlass extends StatelessWidget {
  final Widget child;
  final VoidCallback? onTap;
  final double radius;
  final EdgeInsets padding;
  const LiquidGlass({
    super.key,
    required this.child,
    this.onTap,
    this.radius = 18,
    this.padding = const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
  });

  @override
  Widget build(BuildContext context) {
    final r = BorderRadius.circular(radius);
    return Container(
      decoration: glassBox(context, radius: radius),
      child: Frosted(
        radius: radius,
        child: Material(
          color: Colors.transparent,
          child: InkWell(borderRadius: r, onTap: onTap, child: Padding(padding: padding, child: child)),
        ),
      ),
    );
  }
}

/// Small licence-plate style tag for a tricycle plate number.
class PlateTag extends StatelessWidget {
  final String? plate;
  const PlateTag(this.plate, {super.key});
  @override
  Widget build(BuildContext context) {
    final p = PK.of(context);
    final t = (plate ?? '').trim();
    if (t.isEmpty) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: p.sun,
        border: Border.all(color: Colors.white.withOpacity(.45), width: 1),
        borderRadius: BorderRadius.circular(7),
      ),
      child: Text(t.toUpperCase(), style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w900, letterSpacing: 1.2, color: p.sunInk)),
    );
  }
}

// ───────────────────────── polling data loader ─────────────────────────

/// Loads data, refreshes it every few seconds (the "live" queue) and hands
/// the builder a `reload` function to call after an action.
class Poller<T> extends StatefulWidget {
  final Future<T> Function() fetch;
  final Widget Function(BuildContext context, T data, Future<void> Function() reload) builder;
  final Duration every;

  /// Shown instead of the big spinner / error box (use a small one inside headers).
  final Widget? placeholder;
  const Poller({
    super.key,
    required this.fetch,
    required this.builder,
    this.every = const Duration(seconds: 15),
    this.placeholder,
  });
  @override
  State<Poller<T>> createState() => _PollerState<T>();
}

class _PollerState<T> extends State<Poller<T>> {
  T? _data;
  bool _has = false;
  Object? _error;
  Timer? _timer;
  bool _busy = false, _again = false;
  ValueNotifier<int>? _tick;

  @override
  void initState() {
    super.initState();
    _load();
    // slow safety net; the real "live" feeling comes from the server tick below
    _timer = Timer.periodic(widget.every, (_) => _load());
    _tick = context.read<AppState>().tick..addListener(_load);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _tick?.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    if (_busy) {
      _again = true; // something changed while loading: load once more right after
      return;
    }
    _busy = true;
    try {
      final d = await widget.fetch();
      if (!mounted) return;
      // same answer as last time -> do not rebuild (keeps the screen smooth)
      if (_has && _error == null && _sameData(_data, d)) return;
      setState(() {
        _data = d;
        _has = true;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      if (e is ApiException && e.status == 401) {
        context.read<AppState>().logout();
        return;
      }
      setState(() => _error = e);
    } finally {
      _busy = false;
      if (_again && mounted) {
        _again = false;
        _load();
      }
    }
  }

  bool _sameData(Object? a, Object? b) {
    try {
      return jsonEncode(a) == jsonEncode(b);
    } catch (_) {
      return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_has) return widget.builder(context, _data as T, _load);
    if (widget.placeholder != null) return widget.placeholder!;
    if (_error != null) {
      return Padding(
        padding: const EdgeInsets.all(24),
        child: Column(children: [
          Muted(_error is ApiException ? (_error as ApiException).message : 'Could not load data.'),
          const SizedBox(height: 12),
          PKButton('Try again', kind: BtnKind.outline, small: true, onPressed: _load),
        ]),
      );
    }
    return const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator()));
  }
}
