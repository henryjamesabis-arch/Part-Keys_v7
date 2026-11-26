import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../api.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/tricycle.dart';

final _emailRe = RegExp(r'^[A-Za-z0-9._%+\-]+@[A-Za-z0-9.\-]+\.[A-Za-z]{2,}$');
final _userRe = RegExp(r'^[A-Za-z0-9_]{3,20}$');
final _plateRe = RegExp(r'^[A-Za-z0-9][A-Za-z0-9 \-]{3,11}$');

/// Log in and Register. Register is ONE page now (no more step-by-step wizard):
/// pick Passenger or Driver, fill the form, verify the email code, done.
class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});
  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final fn = TextEditingController();
  final mn = TextEditingController();
  final fam = TextEditingController();
  final un = TextEditingController();
  final pw = TextEditingController();
  final em = TextEditingController();
  final cd = TextEditingController();
  final plate = TextEditingController();

  bool agree = false, busy = false, sending = false, showPw = false, remember = false;
  String msg = '';
  int shake = 0;
  String? demoCode;

  // login step 2 (email code)
  String? challenge;
  String emailMasked = '';

  int cooldown = 0;
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    final n = context.read<AppState>().takeNotice();
    if (n != null) msg = n;
  }

  @override
  void dispose() {
    _tick?.cancel();
    for (final c in [fn, mn, fam, un, pw, em, cd, plate]) {
      c.dispose();
    }
    super.dispose();
  }

  void _err(String m) => setState(() {
        msg = m;
        shake++;
      });

  void _startCooldown([int s = 30]) {
    _tick?.cancel();
    setState(() => cooldown = s);
    _tick = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return t.cancel();
      setState(() => cooldown = cooldown - 1);
      if (cooldown <= 0) t.cancel();
    });
  }

  Future<void> _run(Future<void> Function() fn) async {
    if (busy) return;
    setState(() {
      busy = true;
      msg = '';
    });
    try {
      await fn();
    } on ApiException catch (e) {
      if (mounted) _err(e.message);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  // ───────────── register ─────────────
  Future<void> _sendCode() async {
    final app = context.read<AppState>();
    final email = em.text.trim();
    if (!_emailRe.hasMatch(email)) return _err('Enter a valid email address.');
    setState(() {
      sending = true;
      msg = '';
    });
    try {
      final r = await app.api.sendCode(email);
      if (!mounted) return;
      setState(() => demoCode = r['demo_code'] as String?);
      _startCooldown();
      toast(context, 'Code sent. Check your Gmail (and Spam).');
    } on ApiException catch (e) {
      if (mounted) _err(e.message);
    } finally {
      if (mounted) setState(() => sending = false);
    }
  }

  /// Checks the whole register form; returns the first problem or null.
  String? _validate(String mode) {
    if (fn.text.trim().length < 2 || fam.text.trim().length < 2) return 'Please enter your first and family name.';
    if (mode == 'driver' && !_plateRe.hasMatch(plate.text.trim())) {
      return 'Enter your tricycle plate number (4-12 letters or numbers).';
    }
    if (!_userRe.hasMatch(un.text.trim())) return 'Username: 3-20 letters, numbers or underscore.';
    final p = pw.text;
    if (p.length < 8 || !RegExp(r'[A-Za-z]').hasMatch(p) || !RegExp(r'\d').hasMatch(p)) {
      return 'Password needs 8+ characters with letters and numbers.';
    }
    if (!_emailRe.hasMatch(em.text.trim())) return 'Enter a valid email address.';
    if (cd.text.trim().length != 6) return 'Tap Send code, then enter the 6-digit code from your email.';
    if (!agree) return 'Please accept the privacy notice.';
    return null;
  }

  Future<void> _register(String mode) {
    final e = _validate(mode);
    if (e != null) {
      _err(e);
      return Future.value();
    }
    return _run(() async {
      final app = context.read<AppState>();
      await app.register({
        'first_name': fn.text.trim(),
        'middle_name': mn.text.trim(),
        'family_name': fam.text.trim(),
        'username': un.text.trim(),
        'password': pw.text,
        'email': em.text.trim(),
        'code': cd.text.trim(),
        'role': mode,
        'plate_number': mode == 'driver' ? plate.text.trim() : '',
        'accepted_privacy': agree,
      });
      if (mounted) {
        toast(context, mode == 'driver' ? 'Application sent. Waiting for admin approval.' : 'Welcome to Park Keys!');
      }
    });
  }

  // ───────────── login ─────────────
  Future<void> _login() => _run(() async {
        final app = context.read<AppState>();
        if (un.text.trim().isEmpty || pw.text.isEmpty) return _err('Enter your username and password.');
        final r = await app.loginStart(un.text.trim(), pw.text, remember);
        if (!mounted) return;
        if (r['requires_code'] == true) {
          setState(() {
            challenge = r['challenge'] as String;
            emailMasked = (r['email_masked'] ?? '') as String;
            demoCode = r['demo_code'] as String?;
            cd.clear();
          });
          _startCooldown();
        }
      });

  Future<void> _verify() => _run(() async {
        final app = context.read<AppState>();
        final code = cd.text.trim();
        if (code.length != 6) return _err('Enter the 6-digit code from your email.');
        await app.loginVerify(challenge!, code, remember);
      });

  Future<void> _resend() async {
    if (cooldown > 0 || challenge == null) return;
    try {
      final r = await context.read<AppState>().loginResend(challenge!);
      if (!mounted) return;
      setState(() {
        demoCode = r['demo_code'] as String?;
        msg = '';
      });
      _startCooldown();
      toast(context, 'New code sent.');
    } on ApiException catch (e) {
      if (mounted) _err(e.message);
    }
  }

  void _backToPassword() {
    _tick?.cancel();
    setState(() {
      challenge = null;
      cooldown = 0;
      demoCode = null;
      msg = '';
      cd.clear();
    });
  }

  void _switchTo(AppState app, String mode) {
    _tick?.cancel();
    setState(() {
      msg = '';
      challenge = null;
      cooldown = 0;
      demoCode = null;
      cd.clear();
    });
    app.setAuthMode(mode);
  }

  // ───────────── build ─────────────
  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final p = PK.of(context);
    final wide = MediaQuery.sizeOf(context).width >= 880;
    final mode = app.authMode == 'driver' ? 'driver' : (app.authMode == 'login' ? 'login' : 'user');
    final reg = mode != 'login';

    final form = Column(mainAxisSize: MainAxisSize.min, children: [
      GlassCard(
        margin: EdgeInsets.zero,
        padding: EdgeInsets.fromLTRB(wide ? 30 : 20, wide ? 28 : 22, wide ? 30 : 20, 22),
        radius: 24,
        child: reg ? _registerForm(context, app, p, mode) : _loginCard(p),
      ),
      const SizedBox(height: 14),
      _switchRow(p, app, reg),
    ]);

    return Scaffold(
      body: SafeArea(
        child: Stack(children: [
          if (wide)
            Row(children: [
              Expanded(flex: 5, child: Padding(padding: const EdgeInsets.fromLTRB(20, 20, 8, 20), child: _showcase(p, reg, mode))),
              Expanded(
                flex: 6,
                child: Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(20, 64, 28, 28),
                    child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 540), child: form),
                  ),
                ),
              ),
            ])
          else
            Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 56, 16, 28),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 520),
                  child: Column(children: [
                    _miniBanner(p, reg),
                    const SizedBox(height: 18),
                    form,
                  ]),
                ),
              ),
            ),
          Positioned(
            top: 10,
            left: 10,
            child: _backButton(p, app, onYellow: wide),
          ),
          const Positioned(top: 10, right: 14, child: ThemeButton()),
        ]),
      ),
    );
  }

  Widget _backButton(PK p, AppState app, {required bool onYellow}) => InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: app.backToLanding,
        child: Container(
          height: 38,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: p.card,
            border: Border.all(color: p.edge, width: 1),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.arrow_back, size: 16, color: p.ink),
            const SizedBox(width: 6),
            Text('Home', style: TextStyle(color: p.ink, fontWeight: FontWeight.w800)),
          ]),
        ),
      );

  /// Big green glass panel on the left (desktop): moving tricycles + a short pitch.
  Widget _showcase(PK p, bool reg, String mode) {
    final bullets = reg
        ? (mode == 'driver'
            ? const ['Register with your plate number', 'An admin approves your application', 'Pick a route, pay ₱10, get your turn']
            : const ['Free and active right away', 'See the live queue of every route', 'Save the route where you live'])
        : const ['Live queue, no refresh needed', 'See your position and estimated wait', 'Email code keeps your account safe'];
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: p.sun.withOpacity(.88),
        border: Border.all(color: p.edge, width: 1),
        borderRadius: BorderRadius.circular(32),
        boxShadow: [BoxShadow(color: p.shadow, blurRadius: 26, offset: const Offset(0, 10), spreadRadius: -8)],
      ),
      padding: const EdgeInsets.fromLTRB(32, 72, 32, 0),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Logo(40),
          const SizedBox(width: 10),
          Text('Park Keys', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 20, color: p.sunInk)),
        ]),
        const SizedBox(height: 26),
        Text(
          reg ? 'Join the line,\nnot the chaos.' : 'Welcome back.\nYour turn is waiting.',
          style: TextStyle(fontSize: 42, height: 1.05, fontWeight: FontWeight.w900, letterSpacing: -1.2, color: p.sunInk),
        ),
        const SizedBox(height: 18),
        for (final b in bullets)
          Padding(
            padding: const EdgeInsets.only(bottom: 9),
            child: Row(children: [
              Container(
                width: 22,
                height: 22,
                decoration: BoxDecoration(color: p.sunInk, shape: BoxShape.circle),
                child: Icon(Icons.check, size: 14, color: p.sun),
              ),
              const SizedBox(width: 10),
              Expanded(child: Text(b, style: TextStyle(fontWeight: FontWeight.w700, color: p.sunInk, fontSize: 15))),
            ]),
          ),
        const Spacer(),
        const RoadScene(height: 150),
      ]),
    );
  }

  /// Phone layout: a short yellow banner on top instead of the big panel.
  Widget _miniBanner(PK p, bool reg) {
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: p.sun.withOpacity(.88),
        border: Border.all(color: p.edge, width: 1),
        borderRadius: BorderRadius.circular(24),
        boxShadow: [BoxShadow(color: p.shadow, blurRadius: 26, offset: const Offset(0, 10), spreadRadius: -8)],
      ),
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 0),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Logo(30),
          const SizedBox(width: 8),
          Text('Park Keys', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16, color: p.sunInk)),
        ]),
        const SizedBox(height: 10),
        Text(reg ? 'Join the line, not the chaos.' : 'Welcome back.',
            style: TextStyle(fontSize: 26, height: 1.08, fontWeight: FontWeight.w900, letterSpacing: -.6, color: p.sunInk)),
        const SizedBox(height: 4),
        const RoadScene(height: 90),
      ]),
    );
  }

  Widget _switchRow(PK p, AppState app, bool reg) {
    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(reg ? 'Already have an account?' : 'New to Park Keys?', style: TextStyle(color: p.mut, fontSize: 13.5)),
        TextButton(
          onPressed: () => _switchTo(app, reg ? 'login' : 'user'),
          child: Text(reg ? 'Log in' : 'Create one', style: TextStyle(color: p.ink, fontWeight: FontWeight.w900, decoration: TextDecoration.underline)),
        ),
      ],
    );
  }

  // ───────────── login ─────────────
  Widget _loginCard(PK p) {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 120),
      layoutBuilder: (current, previous) => Stack(
        alignment: Alignment.topCenter,
        children: [...previous, if (current != null) current],
      ),
      transitionBuilder: (w, a) => FadeTransition(opacity: a, child: w),
      child: KeyedSubtree(
        key: ValueKey('login-${challenge != null}'),
        child: SizedBox(width: double.infinity, child: challenge != null ? _codeStep(p) : _loginForm(p)),
      ),
    );
  }

  Widget _loginForm(PK p) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _title(p, 'Log in', 'Use your username and password.'),
      _banner(p),
      _field('USERNAME', p, TextField(
        controller: un,
        autofillHints: const [AutofillHints.username],
        inputFormatters: [FilteringTextInputFormatter.deny(RegExp(r'\s'))],
        decoration: const InputDecoration(hintText: 'Your username', prefixIcon: Icon(Icons.person_outline, size: 20)),
      )),
      _field('PASSWORD', p, _pwField(p, reg: false)),
      _rememberRow(p),
      const SizedBox(height: 8),
      PKButton('Log in', full: true, busy: busy, icon: Icons.arrow_forward, onPressed: _login),
      const SizedBox(height: 14),
      const Muted('We email you a code each time you log in. Tick “Remember me” and this device skips the code for 3 days.'),
    ]);
  }

  Widget _codeStep(PK p) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Center(
        child: Container(
          width: 60,
          height: 60,
          decoration: BoxDecoration(
            color: p.sun,
            shape: BoxShape.circle,
            border: Border.all(color: p.edge, width: 1),
          ),
          child: Icon(Icons.mark_email_unread_outlined, color: p.sunInk, size: 28),
        ),
      ),
      const SizedBox(height: 14),
      const Center(child: H2('Check your email')),
      Center(child: Muted('We sent a 6-digit code to $emailMasked.', align: TextAlign.center)),
      const SizedBox(height: 16),
      _banner(p),
      _codeField(p, autofocus: true, onChanged: (v) {
        if (v.length == 6) _verify();
      }),
      _demoBox(p),
      const SizedBox(height: 4),
      _rememberRow(p),
      const SizedBox(height: 6),
      PKButton('Verify & log in', full: true, busy: busy, onPressed: _verify),
      const SizedBox(height: 6),
      Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        TextButton(
          onPressed: cooldown > 0 ? null : _resend,
          child: Text(cooldown > 0 ? 'Resend in ${cooldown}s' : 'Resend code', style: TextStyle(color: cooldown > 0 ? p.mut : p.ink, fontWeight: FontWeight.w800)),
        ),
        TextButton(onPressed: _backToPassword, child: Text('Use another account', style: TextStyle(color: p.mut))),
      ]),
    ]);
  }

  // ───────────── register (one page) ─────────────
  Widget _registerForm(BuildContext context, AppState app, PK p, String mode) {
    final wide = MediaQuery.sizeOf(context).width >= 560;
    Widget two(Widget a, Widget b) => wide
        ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(child: a), const SizedBox(width: 12), Expanded(child: b)])
        : Column(children: [a, b]);
    Widget tf(TextEditingController c, String hint, {String? auto}) => TextField(
          controller: c,
          autofillHints: auto == null ? null : [auto],
          decoration: InputDecoration(hintText: hint),
        );

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _title(p, 'Create your account', mode == 'driver' ? 'Drivers are checked by an admin before joining a queue.' : 'Passengers are active right away.'),
      _banner(p),
      _field('I AM A', p, _roleCards(p, app, mode)),
      two(
        _field('FIRST NAME', p, tf(fn, 'First name', auto: AutofillHints.givenName)),
        _field('MIDDLE NAME', p, tf(mn, 'Middle name', auto: AutofillHints.middleName), optional: true),
      ),
      _field('FAMILY NAME', p, tf(fam, 'Family name', auto: AutofillHints.familyName)),
      if (mode == 'driver')
        _field('TRICYCLE PLATE NUMBER', p, TextField(
          controller: plate,
          textCapitalization: TextCapitalization.characters,
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9 \-]')),
            LengthLimitingTextInputFormatter(12),
          ],
          decoration: const InputDecoration(hintText: 'e.g. ABC 1234', prefixIcon: Icon(Icons.pin_outlined, size: 20)),
        )),
      two(
        _field('USERNAME', p, TextField(
          controller: un,
          autofillHints: const [AutofillHints.newUsername],
          inputFormatters: [FilteringTextInputFormatter.deny(RegExp(r'\s'))],
          decoration: const InputDecoration(hintText: '3-20 letters, numbers, _'),
        )),
        _field('PASSWORD', p, _pwField(p, reg: true)),
      ),
      _field('GMAIL / EMAIL', p, Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(
          child: TextField(
            controller: em,
            keyboardType: TextInputType.emailAddress,
            autofillHints: const [AutofillHints.email],
            inputFormatters: [FilteringTextInputFormatter.deny(RegExp(r'\s'))],
            decoration: const InputDecoration(hintText: 'you@gmail.com'),
          ),
        ),
        const SizedBox(width: 8),
        SizedBox(
          height: 50,
          child: PKButton(cooldown > 0 ? '${cooldown}s' : 'Send code',
              kind: BtnKind.outline, busy: sending, onPressed: cooldown > 0 ? null : _sendCode),
        ),
      ])),
      _demoBox(p),
      _field('6-DIGIT CODE FROM YOUR EMAIL', p, _codeField(p)),
      InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => setState(() => agree = !agree),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Checkbox(value: agree, onChanged: (v) => setState(() => agree = v ?? false), activeColor: p.sun, checkColor: p.sunInk),
          const Expanded(
            child: Padding(
              padding: EdgeInsets.only(top: 12),
              child: Muted('I agree to the privacy notice (Data Privacy Act, RA 10173). Only your name, username and email are kept.'),
            ),
          ),
        ]),
      ),
      const SizedBox(height: 12),
      PKButton(mode == 'driver' ? 'Send application' : 'Create account',
          full: true, busy: busy, icon: Icons.check, onPressed: () => _register(mode)),
    ]);
  }

  Widget _roleCards(PK p, AppState app, String mode) {
    Widget tile(String id, String label, String sub, int trike) {
      final on = mode == id;
      return Expanded(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            if (mode != id) {
              setState(() => msg = '');
              app.setAuthMode(id);
            }
          },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            padding: const EdgeInsets.fromLTRB(10, 12, 10, 12),
            decoration: BoxDecoration(
              color: on ? p.sun : p.card,
              border: Border.all(color: p.edge, width: on ? 1.5 : 1),
              borderRadius: BorderRadius.circular(16),
              boxShadow: on ? [BoxShadow(color: p.shadow, blurRadius: 26, offset: const Offset(0, 10), spreadRadius: -8)] : null,
            ),
            child: Column(children: [
              TrikeImage(trike, width: 78),
              const SizedBox(height: 8),
              Text(label, style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15, color: on ? p.sunInk : p.ink)),
              Text(sub, textAlign: TextAlign.center, style: TextStyle(fontSize: 11.5, color: on ? p.sunInk.withOpacity(.75) : p.mut)),
            ]),
          ),
        ),
      );
    }

    return Row(children: [
      tile('user', 'Passenger', 'Active right away', 1),
      const SizedBox(width: 12),
      tile('driver', 'Driver', 'Needs admin approval', 3),
    ]);
  }

  // ───────────── shared pieces ─────────────
  Widget _title(PK p, String t, String sub) => Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(t, style: TextStyle(fontSize: 28, fontWeight: FontWeight.w900, color: p.d, height: 1.1, letterSpacing: -.6)),
          const SizedBox(height: 6),
          Muted(sub),
        ]),
      );

  Widget _field(String label, PK p, Widget input, {bool optional = false}) => Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(children: [
              Text(label, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: p.ink, letterSpacing: .8)),
              if (optional) ...[
                const SizedBox(width: 6),
                Text('OPTIONAL', style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w700, color: p.mut, letterSpacing: .8)),
              ],
            ]),
          ),
          input,
        ]),
      );

  Widget _pwField(PK p, {required bool reg}) => TextField(
        controller: pw,
        obscureText: !showPw,
        autofillHints: [reg ? AutofillHints.newPassword : AutofillHints.password],
        onSubmitted: (_) => reg ? null : _login(),
        decoration: InputDecoration(
          hintText: reg ? '8+ chars, letters & numbers' : 'Your password',
          prefixIcon: reg ? null : const Icon(Icons.lock_outline, size: 20),
          suffixIcon: IconButton(
            icon: Icon(showPw ? Icons.visibility_off : Icons.visibility, size: 20, color: p.mut),
            onPressed: () => setState(() => showPw = !showPw),
          ),
        ),
      );

  Widget _banner(PK p) {
    if (msg.isEmpty) return const SizedBox.shrink();
    return TweenAnimationBuilder<double>(
      key: ValueKey(shake),
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 380),
      builder: (_, t, child) =>
          Transform.translate(offset: Offset(math.sin(t * math.pi * 5) * 7 * (1 - t), 0), child: child),
      child: Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.all(11),
        decoration: BoxDecoration(
          color: p.red.withOpacity(.12),
          border: Border.all(color: p.red, width: 1.4),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(msg, style: TextStyle(color: p.red, fontSize: 13, fontWeight: FontWeight.w700)),
      ),
    );
  }

  Widget _demoBox(PK p) => demoCode == null
      ? const SizedBox.shrink()
      : Container(
          width: double.infinity,
          margin: const EdgeInsets.only(bottom: 14),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(color: p.ambbg, borderRadius: BorderRadius.circular(12)),
          child: Text.rich(TextSpan(style: TextStyle(color: p.amb, fontSize: 12), children: [
            const TextSpan(text: 'Test mode: your code is '),
            TextSpan(text: demoCode, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
          ])),
        );

  Widget _codeField(PK p, {void Function(String)? onChanged, bool autofocus = false}) => TextField(
        controller: cd,
        autofocus: autofocus,
        keyboardType: TextInputType.number,
        textAlign: TextAlign.center,
        maxLength: 6,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        autofillHints: const [AutofillHints.oneTimeCode],
        onChanged: onChanged,
        style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800, letterSpacing: 12),
        decoration: const InputDecoration(hintText: '••••••', counterText: ''),
      );

  Widget _rememberRow(PK p) => InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: () => setState(() => remember = !remember),
        child: Row(children: [
          Checkbox(value: remember, onChanged: (v) => setState(() => remember = v ?? false), activeColor: p.sun, checkColor: p.sunInk),
          Expanded(child: Text('Remember me for 3 days', style: TextStyle(color: p.ink, fontWeight: FontWeight.w600))),
        ]),
      );
}
