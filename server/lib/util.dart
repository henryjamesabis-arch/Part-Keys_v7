import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';

import 'package:bcrypt/bcrypt.dart';
import 'package:crypto/crypto.dart';
import 'package:dart_jsonwebtoken/dart_jsonwebtoken.dart';

typedef Row = Map<String, dynamic>;

/// Thrown anywhere in a handler; the error middleware turns it into {"detail": message}.
class ApiError implements Exception {
  final int status;
  final String message;
  ApiError(this.status, this.message);
  @override
  String toString() => message;
}

/// Settings from the environment and an optional ".env" file next to pubspec.yaml.
class Config {
  static final Map<String, String> _env = {};

  static void load() {
    final f = File('.env');
    if (f.existsSync()) {
      for (var line in f.readAsLinesSync()) {
        line = line.trim();
        if (line.isEmpty || line.startsWith('#')) continue;
        final i = line.indexOf('=');
        if (i <= 0) continue;
        var v = line.substring(i + 1).trim();
        if (v.length >= 2 && ((v.startsWith('"') && v.endsWith('"')) || (v.startsWith("'") && v.endsWith("'")))) {
          v = v.substring(1, v.length - 1);
        }
        _env[line.substring(0, i).trim()] = v;
      }
    }
    _env.addAll(Platform.environment); // real environment variables win
  }

  static String s(String k, [String d = '']) => _env[k] ?? d;
  static int i(String k, int d) => int.tryParse(s(k)) ?? d;
  static bool b(String k, bool d) {
    final v = s(k).toLowerCase();
    if (v.isEmpty) return d;
    return v == '1' || v == 'true' || v == 'yes' || v == 'on';
  }

  static String get secret => s('SECRET_KEY', 'change-me-in-production-use-a-long-random-string');
  static int get tokenMinutes => i('TOKEN_MINUTES', 720);
  static int get rememberDays => i('REMEMBER_DAYS', 3);
  static int get bcryptRounds => i('BCRYPT_ROUNDS', 10);
  static bool get demoMode => b('DEMO_MODE', false);
  static String get adminKey => s('ADMIN_SIGNUP_KEY');
  static String get smtpUser => s('SMTP_USER');
  static String get smtpPass => s('SMTP_PASS').replaceAll(' ', ''); // Gmail shows app passwords with spaces
  static String get mailName => s('MAIL_FROM_NAME', 'Park Keys');
}

final emailRe = RegExp(r'^[A-Za-z0-9._%+\-]+@[A-Za-z0-9.\-]+\.[A-Za-z]{2,}$');
final usernameRe = RegExp(r'^[A-Za-z0-9_]{3,20}$');

String maskEmail(String? e) {
  if (e == null || !e.contains('@')) return '';
  final at = e.indexOf('@');
  final name = e.substring(0, at);
  final head = name.substring(0, min(2, name.length));
  return '$head${'•' * max(2, name.length - 2)}${e.substring(at)}';
}

String nowIso() => DateTime.now().toUtc().toIso8601String();
int nowSec() => DateTime.now().millisecondsSinceEpoch ~/ 1000;

/// Philippine time (UTC+8, no daylight saving) for the rush-hour features of the wait model.
DateTime manila([DateTime? t]) => (t ?? DateTime.now()).toUtc().add(const Duration(hours: 8));

// ───────────── passwords: bcrypt runs in a separate isolate so it never freezes the server ─────────────
Future<String> hashPassword(String pw) {
  final rounds = Config.bcryptRounds;
  return Isolate.run(() => BCrypt.hashpw(pw, BCrypt.gensalt(logRounds: rounds)));
}

Future<bool> verifyPassword(String pw, String hashed) {
  return Isolate.run(() {
    try {
      return BCrypt.checkpw(pw, hashed);
    } catch (_) {
      return false;
    }
  });
}

String? _dummyHash;

/// Unknown username and wrong password should take the same time.
Future<void> burnTime(String pw) async {
  _dummyHash ??= await hashPassword('not-a-real-password');
  await verifyPassword(pw, _dummyHash!);
}

String hashCode6(String email, String code) =>
    Hmac(sha256, utf8.encode(Config.secret)).convert(utf8.encode('$email:$code')).toString();

String newCode() => (Random.secure().nextInt(900000) + 100000).toString();

// ───────────── tokens ─────────────
/// Returns the unix-seconds expiry together with the signed token.
({String token, int exp}) makeToken(int userId, String typ, Duration life) {
  final token = JWT({'sub': '$userId', 'typ': typ}).sign(SecretKey(Config.secret), expiresIn: life);
  return (token: token, exp: nowSec() + life.inSeconds);
}

/// The user id inside a valid, unexpired token of type [typ] (access | chal | trust), else null.
int? readToken(String? token, String typ) {
  if (token == null || token.isEmpty) return null;
  try {
    final jwt = JWT.verify(token, SecretKey(Config.secret));
    final p = jwt.payload;
    if (p is Map && p['typ'] == typ) return int.tryParse('${p['sub']}');
  } catch (_) {}
  return null;
}
