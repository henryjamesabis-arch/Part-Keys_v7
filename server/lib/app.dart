import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:shelf/shelf.dart';
import 'package:shelf_cors_headers/shelf_cors_headers.dart';
import 'package:shelf_router/shelf_router.dart';

import 'db.dart';
import 'mailer.dart';
import 'ml.dart';
import 'util.dart';

const defaultRoutes = ['Del Pilar', 'Mabini', 'Tolosa', 'Soriano', 'Sanghan', 'Calibrean'];

/// Creates only the default routes (once). There are NO demo accounts: register your own.
void seedRoutes(Db db) {
  if (db.t['routes']!.isNotEmpty) return;
  for (final n in defaultRoutes) {
    db.add('routes', {'name': n, 'is_open': true});
  }
  db.save();
}

/// Routes are always open now (no open/close switch): make sure old saved data agrees.
void openAllRoutes(Db db) {
  for (final r in db.t['routes']!) {
    r['is_open'] = true;
  }
}

/// Admins can no longer sign up in the app. The first admin is created from .env
/// (ADMIN_USERNAME / ADMIN_PASSWORD / ADMIN_EMAIL) when the server starts and no admin exists yet.
Future<void> seedAdmin(Db db) async {
  if (db.t['users']!.any((u) => u['role'] == 'admin')) return;
  final un = Config.s('ADMIN_USERNAME', 'admin'), pw = Config.s('ADMIN_PASSWORD', '');
  if (pw.length < 8) {
    stdout.writeln('No admin account yet. Set ADMIN_USERNAME / ADMIN_PASSWORD / ADMIN_EMAIL in .env and restart.');
    return;
  }
  final email = Config.s('ADMIN_EMAIL', 'admin@parkkeys.local').toLowerCase();
  db.add('users', {
    'first_name': 'Park', 'middle_name': '', 'family_name': 'Admin',
    'username': un, 'password_hash': await hashPassword(pw), 'email': email, 'role': 'admin',
    'status': 'active', 'route_id': null, 'created_at': nowIso(),
  });
  db.save();
  stdout.writeln('Admin account created: username "$un".');
}

Response _json(Object? data, [int status = 200]) => Response(
      status,
      body: jsonEncode(data),
      headers: {'content-type': 'application/json; charset=utf-8'},
    );

Handler buildApp(Db db) {
  final failedLogins = <String, List<num>>{}; // username -> [count, lockedUntilSeconds]

  // ───────────── helpers ─────────────
  Future<Row> body(Request r) async {
    try {
      final s = await r.readAsString();
      if (s.trim().isEmpty) return {};
      final d = jsonDecode(s);
      return d is Map ? Row.from(d) : {};
    } catch (_) {
      throw ApiError(400, 'Invalid request.');
    }
  }

  String str(Row m, String k) => (m[k] ?? '').toString();

  String nameOf(Row u) =>
      [u['first_name'], u['middle_name'], u['family_name']].where((p) => p != null && '$p'.isNotEmpty).join(' ');

  Row? routeOf(int? id) => db.byId('routes', id);

  Row userOut(Row u) => {
        'id': u['id'],
        'name': nameOf(u),
        'first_name': u['first_name'],
        'username': u['username'],
        'email_masked': maskEmail(u['email'] as String?),
        'role': u['role'],
        'status': u['status'],
        'route': routeOf(u['route_id'] as int?)?['name'],
        'plate_number': u['plate_number'],
        'favorite_route_id': u['favorite_route_id'],
        'favorite_route': routeOf(u['favorite_route_id'] as int?)?['name'],
      };

  void log(String text) => db.add('log', {'text': text, 'created_at': nowIso()});

  /// Deletes a user and EVERYTHING that points at them (queue rows, spot requests, e-mail codes).
  /// The row is really gone from data/parkkeys.json, not just hidden.
  void purgeUser(Row u) {
    final id = u['id'];
    db.remove('queue', (e) => e['driver_id'] == id);
    db.remove('spots', (s) => s['driver_id'] == id);
    db.remove('otp', (o) => o['email'] == u['email']);
    db.remove('users', (x) => x['id'] == id);
  }

  /// Deletes a route and everything that belongs to it.
  void purgeRoute(Row rt) {
    final id = rt['id'];
    db.remove('queue', (e) => e['route_id'] == id);
    db.remove('spots', (s) => s['route_id'] == id);
    db.remove('samples', (s) => s['route_id'] == id);
    for (final u in db.t['users']!) {
      if (u['route_id'] == id) u['route_id'] = null;
      if (u['favorite_route_id'] == id) u['favorite_route_id'] = null;
    }
    db.remove('routes', (x) => x['id'] == id);
  }

  List<Row> waiting(int routeId) {
    final l = db.where('queue', (e) => e['route_id'] == routeId && e['status'] == 'waiting');
    l.sort((a, b) => (a['id'] as int).compareTo(b['id'] as int)); // ids grow in join order
    return l;
  }

  Row? activeEntry(int driverId) => db.find('queue', (e) => e['driver_id'] == driverId && e['status'] == 'waiting');

  int estimate(int routeId, int pos0, int qlen) {
    final t = manila();
    return Ml.predict(pos0, qlen, t.hour, t.weekday - 1, routeId); // Dart Monday=1 -> 0
  }

  List<Map<String, dynamic>> queueRows(Row route) {
    final entries = waiting(route['id'] as int);
    final n = entries.length;
    return [
      for (var i = 0; i < n; i++)
        {
          'entry_id': entries[i]['id'],
          'driver_id': entries[i]['driver_id'],
          'driver_name': nameOf(db.byId('users', entries[i]['driver_id'] as int)!),
          'plate_number': db.byId('users', entries[i]['driver_id'] as int)!['plate_number'],
          'position': i + 1,
          'est_wait_min': estimate(route['id'] as int, i, n),
        }
    ];
  }

  void addToQueue(Row driver, Row route) {
    final n = waiting(route['id'] as int).length;
    db.add('queue', {
      'route_id': route['id'],
      'driver_id': driver['id'],
      'joined_at': nowIso(),
      'ended_at': null,
      'status': 'waiting',
      'position_at_join': n,
      'queue_len_at_join': n + 1,
    });
    driver['route_id'] = route['id'];
  }

  void endEntry(Row e, String status) {
    e['status'] = status;
    e['ended_at'] = nowIso();
    if (status == 'served') {
      final joined = DateTime.parse(e['joined_at'] as String);
      final minutes = DateTime.now().toUtc().difference(joined).inSeconds / 60;
      final local = manila(joined);
      db.add('samples', {
        'route_id': e['route_id'],
        'hour': local.hour,
        'dow': local.weekday - 1,
        'position': e['position_at_join'],
        'queue_len': e['queue_len_at_join'],
        'wait_minutes': minutes < 0 ? 0.0 : minutes,
        'created_at': nowIso(),
      });
    }
  }

  // ───────────── auth guards ─────────────
  Row currentUser(Request req) {
    final h = req.headers['authorization'] ?? '';
    if (!h.toLowerCase().startsWith('bearer ')) throw ApiError(401, 'Please log in.');
    final u = db.byId('users', readToken(h.substring(7).trim(), 'access'));
    if (u == null) throw ApiError(401, 'Session expired. Please log in again.');
    return u;
  }

  Row requireAdmin(Request req) {
    final u = currentUser(req);
    if (u['role'] != 'admin') throw ApiError(403, 'Admins only.');
    return u;
  }

  Row requireDriver(Request req) {
    final u = currentUser(req);
    if (u['role'] != 'driver') throw ApiError(403, 'Drivers only.');
    return u;
  }

  int intParam(String s) => int.tryParse(s) ?? (throw ApiError(404, 'Not found.'));

  // ───────────── e-mail codes ─────────────
  const codeMinutes = 10, resendSeconds = 30, maxAttempts = 5;

  String issueCode(String email, String purpose, {int cooldown = resendSeconds}) {
    final since = DateTime.now().toUtc().subtract(const Duration(minutes: codeMinutes));
    final recent = db.where('otp', (o) =>
        o['email'] == email && o['purpose'] == purpose && DateTime.parse(o['created_at'] as String).isAfter(since));
    if (recent.length >= 8) throw ApiError(429, 'Too many codes requested. Try again in a few minutes.');
    if (recent.isNotEmpty && cooldown > 0) {
      final last = DateTime.parse(recent.last['created_at'] as String);
      final wait = cooldown - DateTime.now().toUtc().difference(last).inSeconds;
      if (wait > 0) throw ApiError(429, 'Please wait ${wait + 1}s before requesting another code.');
    }
    final code = newCode();
    db.add('otp', {
      'email': email, 'purpose': purpose, 'code_hash': hashCode6(email, code),
      'attempts': 0, 'used': false, 'created_at': nowIso(),
    });
    unawaited(sendCodeEmail(email, code, purpose)); // sent after the answer, no waiting for Gmail
    return code;
  }

  void checkCode(String email, String purpose, String code) {
    final l = db.where('otp', (o) => o['email'] == email && o['purpose'] == purpose && o['used'] == false);
    if (l.isEmpty) throw ApiError(400, 'Tap Send Code first.');
    final otp = l.last;
    if (DateTime.now().toUtc().difference(DateTime.parse(otp['created_at'] as String)).inMinutes >= codeMinutes) {
      throw ApiError(400, 'Code expired. Send a new one.');
    }
    if ((otp['attempts'] as int) >= maxAttempts) throw ApiError(400, 'Too many wrong codes. Send a new code.');
    if (otp['code_hash'] != hashCode6(email, code.trim())) {
      otp['attempts'] = (otp['attempts'] as int) + 1;
      throw ApiError(400, 'Wrong code (${otp['attempts']}/$maxAttempts).');
    }
    otp['used'] = true;
  }

  Map<String, dynamic> tokenOut(Row user, bool remember) {
    final id = user['id'] as int;
    final life = Duration(minutes: remember ? Config.rememberDays * 24 * 60 : Config.tokenMinutes);
    final access = makeToken(id, 'access', life);
    return {
      'access_token': access.token,
      'expires_at': access.exp,
      'user': userOut(user),
      'trusted_token': remember ? makeToken(id, 'trust', Duration(days: Config.rememberDays)).token : null,
    };
  }

  final r = Router();

  // ───────────── public ─────────────
  r.get('/health', (Request req) => _json({'status': 'ok', 'model': Ml.info()}));

  /// Long-poll: answers as soon as anything changed (or after 15 s). The app calls it in a loop,
  /// so queues, requests and lists update live without a refresh.
  r.get('/live/wait', (Request req) async {
    final since = int.tryParse(req.url.queryParameters['since'] ?? '') ?? -1;
    if (db.version == since) {
      try {
        await db.changes.first.timeout(const Duration(seconds: 15));
      } on TimeoutException {
        // nothing changed: answer anyway so the connection never hangs forever
      }
    }
    return _json({'v': db.version});
  });

  r.get('/public/live', (Request req) {
    var total = 0;
    final routes = <Map<String, dynamic>>[];
    for (final rt in db.where('routes', (x) => x['is_open'] == true)) {
      final w = waiting(rt['id'] as int);
      total += w.length;
      routes.add({
        'name': rt['name'],
        'count': w.length,
        'drivers': [
          for (var i = 0; i < w.length && i < 3; i++)
            {'position': i + 1, 'name': nameOf(db.byId('users', w[i]['driver_id'] as int)!)}
        ],
      });
    }
    return _json({'in_queue': total, 'routes': routes});
  });

  // ───────────── register ─────────────
  r.post('/auth/send-code', (Request req) async {
    final b = await body(req);
    final email = str(b, 'email').trim().toLowerCase();
    if (!emailRe.hasMatch(email)) throw ApiError(400, 'Enter a valid email address.');
    if (db.find('users', (u) => u['email'] == email) != null) throw ApiError(400, 'That email is already registered.');
    final code = issueCode(email, 'register');
    return _json({'sent': true, 'demo_code': Config.demoMode ? code : null});
  });

  r.post('/auth/register', (Request req) async {
    final b = await body(req);
    final fn = str(b, 'first_name').trim(), fam = str(b, 'family_name').trim();
    final un = str(b, 'username').trim(), em = str(b, 'email').trim().toLowerCase();
    final pw = str(b, 'password');
    final role = str(b, 'role').isEmpty ? 'user' : str(b, 'role');
    if (!['user', 'driver'].contains(role)) throw ApiError(400, 'Role must be passenger or driver.');
    final plate = str(b, 'plate_number').trim().toUpperCase();
    if (role == 'driver' && !RegExp(r'^[A-Z0-9][A-Z0-9 \-]{3,11}$').hasMatch(plate)) {
      throw ApiError(400, 'Enter your tricycle plate number (4-12 letters or numbers).');
    }
    if (fn.length < 2 || fam.length < 2) throw ApiError(400, 'Please enter your first and family name.');
    if (!usernameRe.hasMatch(un)) throw ApiError(400, 'Username: 3-20 letters, numbers or underscore.');
    if (db.find('users', (u) => (u['username'] as String).toLowerCase() == un.toLowerCase()) != null) {
      throw ApiError(400, 'That username is taken.');
    }
    if (pw.length < 8 || !RegExp(r'[A-Za-z]').hasMatch(pw) || !RegExp(r'\d').hasMatch(pw)) {
      throw ApiError(400, 'Password needs 8+ characters with letters and numbers.');
    }
    if (!emailRe.hasMatch(em)) throw ApiError(400, 'Enter a valid email address.');
    if (db.find('users', (u) => u['email'] == em) != null) throw ApiError(400, 'That email is already registered.');
    if (b['accepted_privacy'] != true) throw ApiError(400, 'Please accept the privacy notice.');
    checkCode(em, 'register', str(b, 'code'));

    final hash = await hashPassword(pw); // runs in its own isolate
    if (db.find('users', (u) => u['email'] == em || (u['username'] as String).toLowerCase() == un.toLowerCase()) != null) {
      throw ApiError(400, 'That account already exists.');
    }
    final user = db.add('users', {
      'first_name': fn, 'middle_name': str(b, 'middle_name').trim(), 'family_name': fam,
      'username': un, 'password_hash': hash, 'email': em, 'role': role,
      'plate_number': role == 'driver' ? plate : null, 'favorite_route_id': null,
      'status': role == 'driver' ? 'pending' : 'active', 'route_id': null, 'created_at': nowIso(),
    });
    log('New $role signed up: ${nameOf(user)}');
    return _json(tokenOut(user, false));
  });

  // ───────────── login: password -> email code (unless this device is remembered) ─────────────
  r.post('/auth/login', (Request req) async {
    final b = await body(req);
    final key = str(b, 'username').trim().toLowerCase();
    final pw = str(b, 'password');
    final state = failedLogins[key] ?? [0, 0];
    if (nowSec() < state[1]) throw ApiError(429, 'Too many attempts. Try again in ${state[1].toInt() - nowSec() + 1}s.');

    final user = db.find('users', (u) => (u['username'] as String).toLowerCase() == key);
    final ok = user != null && await verifyPassword(pw, user['password_hash'] as String);
    if (user == null) await burnTime(pw);
    if (!ok) {
      var count = state[0].toInt() + 1;
      var until = 0;
      if (count >= 5) {
        count = 0;
        until = nowSec() + 30;
      }
      failedLogins[key] = [count, until];
      throw ApiError(401, 'Wrong username or password.');
    }
    failedLogins.remove(key);
    final u = user!; // password was correct, so the user exists

    // remembered device (ticked "Remember me" earlier, still inside the 3 days) -> straight in, no code
    if (b['remember_me'] == true && readToken(b['trusted_token'] as String?, 'trust') == u['id']) {
      return _json({'requires_code': false, 'token': tokenOut(u, true)});
    }
    final code = issueCode(u['email'] as String, 'login', cooldown: 0);
    return _json({
      'requires_code': true,
      'challenge': makeToken(u['id'] as int, 'chal', const Duration(minutes: 10)).token,
      'email_masked': maskEmail(u['email'] as String),
      'demo_code': Config.demoMode ? code : null,
    });
  });

  r.post('/auth/login/verify', (Request req) async {
    final b = await body(req);
    final user = db.byId('users', readToken(str(b, 'challenge'), 'chal'));
    if (user == null) throw ApiError(401, 'Login expired. Please log in again.');
    checkCode(user['email'] as String, 'login', str(b, 'code'));
    return _json(tokenOut(user, b['remember_me'] == true));
  });

  r.post('/auth/login/resend', (Request req) async {
    final b = await body(req);
    final user = db.byId('users', readToken(str(b, 'challenge'), 'chal'));
    if (user == null) throw ApiError(401, 'Login expired. Please log in again.');
    final code = issueCode(user['email'] as String, 'login');
    return _json({'sent': true, 'demo_code': Config.demoMode ? code : null});
  });

  r.get('/me', (Request req) => _json(userOut(currentUser(req))));

  r.put('/me/favorite', (Request req) async {
    final u = currentUser(req);
    final b = await body(req);
    final raw = b['route_id'];
    if (raw == null) {
      u['favorite_route_id'] = null;
    } else {
      final rt = routeOf(raw is int ? raw : int.tryParse(raw.toString()));
      if (rt == null) throw ApiError(404, 'Route not found.');
      u['favorite_route_id'] = rt['id'];
    }
    return _json(userOut(u));
  });

  r.delete('/me', (Request req) async {
    final u = currentUser(req);
    if (u['role'] == 'admin') throw ApiError(400, 'The admin account cannot be deleted.');
    log('Account deleted: ${nameOf(u)}');
    purgeUser(u);
    await db.flush();
    return _json({'deleted': true});
  });

  // ───────────── passenger + driver ─────────────
  r.get('/routes', (Request req) {
    currentUser(req);
    return _json([
      for (final rt in db.t['routes']!)
        () {
          final w = waiting(rt['id'] as int);
          return {
            'id': rt['id'], 'name': rt['name'], 'is_open': rt['is_open'], 'count': w.length,
            'next_driver': w.isEmpty ? null : nameOf(db.byId('users', w.first['driver_id'] as int)!),
          };
        }()
    ]);
  });

  r.get('/routes/<id>/queue', (Request req, String id) {
    currentUser(req);
    final rt = routeOf(intParam(id));
    if (rt == null) throw ApiError(404, 'Route not found.');
    return _json({
      'route': {'id': rt['id'], 'name': rt['name'], 'is_open': rt['is_open']},
      'entries': queueRows(rt),
    });
  });

  r.get('/ml/demand/<id>', (Request req, String id) {
    currentUser(req);
    return _json({'model': Ml.info(), 'curve': Ml.demandCurve(intParam(id), manila().weekday - 1)});
  });

  r.get('/driver/status', (Request req) {
    final u = requireDriver(req);
    final entry = activeEntry(u['id'] as int);
    final pending = db.find('spots', (s) => s['driver_id'] == u['id'] && s['status'] == 'pending');
    Map<String, dynamic>? queue, pendingOut;
    if (entry != null) {
      final rows = waiting(entry['route_id'] as int);
      final pos0 = rows.indexWhere((e) => e['id'] == entry['id']);
      queue = {
        'route_id': entry['route_id'],
        'route_name': routeOf(entry['route_id'] as int)!['name'],
        'position': pos0 + 1,
        'est_wait_min': estimate(entry['route_id'] as int, pos0, rows.length),
        'total': rows.length,
      };
    }
    if (pending != null) {
      pendingOut = {
        'id': pending['id'], 'route_id': pending['route_id'],
        'route_name': routeOf(pending['route_id'] as int)!['name'],
      };
    }
    return _json({'status': u['status'], 'queue': queue, 'pending_request': pendingOut});
  });

  r.post('/driver/request-spot', (Request req) async {
    final u = requireDriver(req);
    final b = await body(req);
    if (u['status'] != 'active') throw ApiError(403, 'Your account is not approved yet.');
    final rt = routeOf(b['route_id'] is int ? b['route_id'] as int : int.tryParse(str(b, 'route_id')));
    if (rt == null) throw ApiError(400, 'Pick a route first.');
    if (activeEntry(u['id'] as int) != null) throw ApiError(400, 'You are already in a queue.');
    if (db.find('spots', (s) => s['driver_id'] == u['id'] && s['status'] == 'pending') != null) {
      throw ApiError(400, 'You already have a pending request.');
    }
    db.add('spots', {'driver_id': u['id'], 'route_id': rt['id'], 'status': 'pending', 'created_at': nowIso()});
    log('${nameOf(u)} requested a spot on ${rt['name']}');
    return _json({'ok': true});
  });

  r.delete('/driver/request-spot', (Request req) {
    final u = requireDriver(req);
    for (final s in db.where('spots', (s) => s['driver_id'] == u['id'] && s['status'] == 'pending')) {
      s['status'] = 'cancelled';
    }
    return _json({'ok': true});
  });

  r.post('/driver/leave', (Request req) {
    final u = requireDriver(req);
    final e = activeEntry(u['id'] as int);
    if (e != null) {
      endEntry(e, 'left');
      log('${nameOf(u)} left the queue');
    }
    return _json({'ok': true});
  });

  // ───────────── admin ─────────────
  Row driverOf(int id) {
    final d = db.byId('users', id);
    if (d == null || d['role'] != 'driver') throw ApiError(404, 'Driver not found.');
    return d;
  }

  Map<String, dynamic> drvOut(Row d) => {
        'id': d['id'], 'name': nameOf(d), 'username': d['username'], 'email': d['email'], 'status': d['status'],
        'route_id': d['route_id'], 'route': routeOf(d['route_id'] as int?)?['name'],
        'plate_number': d['plate_number'],
      };

  r.get('/admin/overview', (Request req) {
    requireAdmin(req);
    final users = db.t['users']!;
    return _json({
      'pending_applications': users.where((u) => u['role'] == 'driver' && u['status'] == 'pending').length,
      'pending_spots': db.t['spots']!.where((s) => s['status'] == 'pending').length,
      'approved_drivers': users.where((u) => u['role'] == 'driver' && u['status'] == 'active').length,
      'drivers_in_queues': db.t['queue']!.where((e) => e['status'] == 'waiting').length,
      'open_routes': db.t['routes']!.length,
      'passengers': users.where((u) => u['role'] == 'user').length,
      'model': Ml.info(),
    });
  });

  r.get('/admin/requests', (Request req) {
    requireAdmin(req);
    return _json({
      'applications': [
        for (final d in db.where('users', (u) => u['role'] == 'driver' && u['status'] == 'pending')) drvOut(d)
      ],
      'spots': [
        for (final s in db.where('spots', (s) => s['status'] == 'pending'))
          {
            'id': s['id'], 'driver_id': s['driver_id'],
            'driver_name': nameOf(db.byId('users', s['driver_id'] as int)!),
            'plate_number': db.byId('users', s['driver_id'] as int)!['plate_number'],
            'route_id': s['route_id'], 'route': routeOf(s['route_id'] as int)!['name'],
          }
      ],
    });
  });

  r.get('/admin/drivers', (Request req) {
    requireAdmin(req);
    return _json([for (final d in db.where('users', (u) => u['role'] == 'driver')) drvOut(d)]);
  });

  r.get('/admin/passengers', (Request req) {
    requireAdmin(req);
    return _json([
      for (final u in db.where('users', (u) => u['role'] == 'user'))
        {
          'id': u['id'], 'name': nameOf(u), 'username': u['username'], 'email': u['email'],
          'favorite_route': routeOf(u['favorite_route_id'] as int?)?['name'], 'joined': u['created_at'],
        }
    ]);
  });

  void driverStatusChange(Request req, String id, String status, String Function(String) message,
      {bool leaveQueue = false}) {
    requireAdmin(req);
    final d = driverOf(intParam(id));
    d['status'] = status;
    if (leaveQueue) {
      final e = activeEntry(d['id'] as int);
      if (e != null) endEntry(e, 'removed');
      for (final s in db.where('spots', (s) => s['driver_id'] == d['id'] && s['status'] == 'pending')) {
        s['status'] = 'declined';
      }
    }
    log(message(nameOf(d)));
  }

  r.post('/admin/drivers/<id>/approve', (Request req, String id) {
    driverStatusChange(req, id, 'active', (n) => 'Approved driver $n');
    return _json({'ok': true});
  });
  r.post('/admin/drivers/<id>/reject', (Request req, String id) {
    driverStatusChange(req, id, 'rejected', (n) => 'Rejected driver application: $n');
    return _json({'ok': true});
  });
  r.post('/admin/drivers/<id>/suspend', (Request req, String id) {
    driverStatusChange(req, id, 'suspended', (n) => 'Suspended driver $n', leaveQueue: true);
    return _json({'ok': true});
  });
  r.post('/admin/drivers/<id>/restore', (Request req, String id) {
    driverStatusChange(req, id, 'active', (n) => 'Restored driver $n');
    return _json({'ok': true});
  });

  r.put('/admin/drivers/<id>/route', (Request req, String id) async {
    requireAdmin(req);
    final b = await body(req);
    final d = driverOf(intParam(id));
    final rt = routeOf(b['route_id'] is int ? b['route_id'] as int : int.tryParse(str(b, 'route_id')));
    if (rt == null) throw ApiError(404, 'Route not found.');
    final e = activeEntry(d['id'] as int);
    if (e != null && e['route_id'] != rt['id']) {
      endEntry(e, 'removed');
      addToQueue(d, rt);
    }
    d['route_id'] = rt['id'];
    log('${nameOf(d)} moved to ${rt['name']}');
    return _json({'ok': true});
  });

  r.post('/admin/spot-requests/<id>/confirm', (Request req, String id) {
    requireAdmin(req);
    final s = db.byId('spots', intParam(id));
    if (s == null || s['status'] != 'pending') throw ApiError(404, 'Request not found.');
    final driver = db.byId('users', s['driver_id'] as int)!;
    final rt = routeOf(s['route_id'] as int)!;
    if (activeEntry(driver['id'] as int) == null) {
      addToQueue(driver, rt);
      log('Confirmed ₱10 and listed ${nameOf(driver)} on ${rt['name']}');
    }
    s['status'] = 'confirmed';
    return _json({'ok': true});
  });

  r.post('/admin/spot-requests/<id>/decline', (Request req, String id) {
    requireAdmin(req);
    final s = db.byId('spots', intParam(id));
    if (s == null || s['status'] != 'pending') throw ApiError(404, 'Request not found.');
    s['status'] = 'declined';
    log('Declined spot request: ${nameOf(db.byId('users', s['driver_id'] as int)!)}');
    return _json({'ok': true});
  });

  r.get('/admin/routes', (Request req) {
    requireAdmin(req);
    return _json([
      for (final rt in db.t['routes']!)
        {'id': rt['id'], 'name': rt['name'], 'is_open': rt['is_open'], 'entries': queueRows(rt)}
    ]);
  });

  r.post('/admin/routes', (Request req) async {
    requireAdmin(req);
    final b = await body(req);
    final name = str(b, 'name').trim();
    if (name.isEmpty) throw ApiError(400, 'Route name is required.');
    if (db.find('routes', (x) => (x['name'] as String).toLowerCase() == name.toLowerCase()) != null) {
      throw ApiError(400, 'That route already exists.');
    }
    db.add('routes', {'name': name, 'is_open': true});
    log('Added route $name');
    return _json({'ok': true});
  });

  r.post('/admin/routes/<id>/next', (Request req, String id) {
    requireAdmin(req);
    final rt = routeOf(intParam(id));
    if (rt == null) throw ApiError(404, 'Route not found.');
    final w = waiting(rt['id'] as int);
    if (w.isEmpty) throw ApiError(400, 'Queue is empty.');
    endEntry(w.first, 'served');
    log('Driver left the queue: ${nameOf(db.byId('users', w.first['driver_id'] as int)!)}');
    return _json({'ok': true});
  });

  r.delete('/admin/queue/<id>', (Request req, String id) {
    requireAdmin(req);
    final e = db.byId('queue', intParam(id));
    if (e == null || e['status'] != 'waiting') throw ApiError(404, 'Queue entry not found.');
    endEntry(e, 'removed');
    log('Removed ${nameOf(db.byId('users', e['driver_id'] as int)!)} from the queue');
    return _json({'ok': true});
  });

  // ───────────── admin: delete (also removes the data from the database file) ─────────────
  r.delete('/admin/drivers/<id>', (Request req, String id) async {
    requireAdmin(req);
    final d = driverOf(intParam(id));
    log('Deleted driver ${nameOf(d)}');
    purgeUser(d);
    await db.flush();
    return _json({'ok': true});
  });

  r.delete('/admin/passengers/<id>', (Request req, String id) async {
    requireAdmin(req);
    final u = db.byId('users', intParam(id));
    if (u == null || u['role'] != 'user') throw ApiError(404, 'Passenger not found.');
    log('Deleted passenger ${nameOf(u)}');
    purgeUser(u);
    await db.flush();
    return _json({'ok': true});
  });

  r.delete('/admin/routes/<id>', (Request req, String id) async {
    requireAdmin(req);
    final rt = routeOf(intParam(id));
    if (rt == null) throw ApiError(404, 'Route not found.');
    log('Deleted route ${rt['name']}');
    purgeRoute(rt);
    await db.flush();
    return _json({'ok': true});
  });

  r.get('/admin/log', (Request req) {
    requireAdmin(req);
    final rows = db.t['log']!.reversed.take(60);
    return _json([for (final x in rows) {'text': x['text'], 'at': x['created_at']}]);
  });

  r.post('/admin/ml/retrain', (Request req) {
    requireAdmin(req);
    final meta = Ml.train(db);
    log('Retrained wait-time model (MAE ${meta['mae_minutes']} min, ${meta['real_samples']} real samples)');
    return _json(meta);
  });

  // ───────────── pipeline ─────────────
  Middleware errors() => (Handler inner) => (Request req) async {
        try {
          final res = await inner(req);
          if (req.method != 'GET' && req.method != 'OPTIONS') {
            db.save(); // every change is written to the file
            final path = req.url.path;
            if (!path.contains('login') && !path.contains('send-code')) db.bump(); // wake every live screen
          }
          return res;
        } on ApiError catch (e) {
          if (req.method != 'GET') db.save(); // e.g. a wrong-code attempt is counted
          return _json({'detail': e.message}, e.status);
        } catch (e, st) {
          stderr.writeln('$e\n$st');
          return _json({'detail': 'Server error. Please try again.'}, 500);
        }
      };

  return const Pipeline().addMiddleware(corsHeaders()).addMiddleware(errors()).addHandler(r.call);
}
