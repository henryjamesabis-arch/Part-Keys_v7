import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api.dart';

class AppUser {
  final int id;
  final String name, firstName, username, emailMasked, role, status;
  final String? route, plate, favoriteRoute;
  final int? favoriteRouteId;
  AppUser.fromJson(Json j)
      : id = j['id'] as int,
        name = j['name'] as String,
        firstName = j['first_name'] as String,
        username = j['username'] as String,
        emailMasked = (j['email_masked'] ?? '') as String,
        role = j['role'] as String,
        status = j['status'] as String,
        route = j['route'] as String?,
        plate = j['plate_number'] as String?,
        favoriteRouteId = j['favorite_route_id'] as int?,
        favoriteRoute = j['favorite_route'] as String?;
}

class AppState extends ChangeNotifier {
  final Api api = Api();
  AppUser? user;
  bool ready = false;
  ThemeMode themeMode = ThemeMode.light;

  /// 'home' (landing page) or 'auth'
  String view = 'home';
  String authMode = 'login'; // login | user | driver | admin

  /// Shown once on the login screen (e.g. "your 3-day session ended").
  String? notice;

  SharedPreferences? _prefs;
  Timer? _expiry;

  /// Goes up every time the server data changed. Every live list listens to it and reloads at once.
  final ValueNotifier<int> tick = ValueNotifier<int>(0);
  bool _liveOn = false;

  int _nowSec() => DateTime.now().millisecondsSinceEpoch ~/ 1000;

  Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
    themeMode = _prefs!.getString('pk_theme') == 'dark' ? ThemeMode.dark : ThemeMode.light;

    // the "remembered device" token dies together with the 3 days
    if ((_prefs!.getInt('pk_trusted_exp') ?? 0) <= _nowSec()) {
      await _prefs!.remove('pk_trusted');
      await _prefs!.remove('pk_trusted_exp');
    }

    final t = _prefs!.getString('pk_token');
    final exp = _prefs!.getInt('pk_exp') ?? 0;
    if (t != null) {
      if (exp <= _nowSec()) {
        await _clearSession();
        notice = 'Your session ended. Please log in again.';
        view = 'auth';
      } else {
        api.token = t;
        try {
          user = AppUser.fromJson(await api.me());
          _scheduleExpiry(exp);
        } catch (_) {
          await _clearSession();
        }
      }
    }
    ready = true;
    notifyListeners();
    _startLive();
  }

  /// Long-poll loop: waits on the server and bumps [tick] the moment anything changes.
  Future<void> _startLive() async {
    if (_liveOn) return;
    _liveOn = true;
    var since = -1;
    while (_liveOn) {
      try {
        final v = await api.liveWait(since);
        if (since != -1 && v != since) {
          tick.value++;
          if (user != null) refreshUser(); // approval / suspension / deletion shows up instantly
        }
        since = v;
      } catch (_) {
        await Future<void>.delayed(const Duration(seconds: 3)); // server down: try again soon
      }
    }
  }

  void toggleTheme() {
    themeMode = themeMode == ThemeMode.dark ? ThemeMode.light : ThemeMode.dark;
    _prefs?.setString('pk_theme', themeMode == ThemeMode.light ? 'light' : 'dark');
    notifyListeners();
  }

  void openAuth(String mode) {
    authMode = mode;
    view = 'auth';
    notifyListeners();
  }

  void setAuthMode(String mode) {
    authMode = mode;
    notifyListeners();
  }

  void backToLanding() {
    view = 'home';
    notifyListeners();
  }

  String? takeNotice() {
    final n = notice;
    notice = null;
    return n;
  }

  /// Logs out by itself when the session (3 days with "Remember me") runs out.
  void _scheduleExpiry(int expSec) {
    _expiry?.cancel();
    final left = expSec - _nowSec();
    if (left <= 0) return;
    _expiry = Timer(Duration(seconds: left), () async {
      await _clearSession();
      user = null;
      notice = 'Your session ended. Please log in again — a new code will be sent to your email.';
      view = 'auth';
      authMode = 'login';
      notifyListeners();
    });
  }

  Future<void> _clearSession() async {
    _expiry?.cancel();
    api.token = null;
    await _prefs?.remove('pk_token');
    await _prefs?.remove('pk_exp');
  }

  Future<void> _accept(Json res) async {
    api.token = res['access_token'] as String;
    final exp = res['expires_at'] as int;
    await _prefs?.setString('pk_token', api.token!);
    await _prefs?.setInt('pk_exp', exp);
    final trusted = res['trusted_token'] as String?;
    if (trusted != null) {
      await _prefs?.setString('pk_trusted', trusted);
      await _prefs?.setInt('pk_trusted_exp', exp);
    }
    user = AppUser.fromJson(Map<String, dynamic>.from(res['user'] as Map));
    view = 'home';
    _scheduleExpiry(exp);
    notifyListeners();
  }

  /// Step 1 of login. Returns the server answer: either `requires_code: true` (+ challenge)
  /// or the user is already in (remembered device, no code needed).
  Future<Json> loginStart(String username, String password, bool remember) async {
    final trusted = remember ? _prefs?.getString('pk_trusted') : null;
    final res = await api.login(username, password, remember, trusted);
    if (res['requires_code'] == false) {
      await _accept(Map<String, dynamic>.from(res['token'] as Map));
    }
    return res;
  }

  Future<void> loginVerify(String challenge, String code, bool remember) async =>
      _accept(await api.loginVerify(challenge, code, remember));

  Future<Json> loginResend(String challenge) => api.loginResend(challenge);

  Future<void> register(Json body) async => _accept(await api.register(body));

  /// Saves (or clears, with null) the route where the passenger lives: shown in the header.
  Future<void> setFavorite(int? routeId) async {
    user = AppUser.fromJson(await api.setFavorite(routeId));
    notifyListeners();
  }

  Future<void> refreshUser() async {
    try {
      final fresh = AppUser.fromJson(await api.me());
      final old = user;
      user = fresh;
      if (old == null || old.status != fresh.status || old.route != fresh.route || old.favoriteRouteId != fresh.favoriteRouteId) {
        notifyListeners();
      }
    } on ApiException catch (e) {
      // the admin deleted this account -> leave the app right away
      if (e.status == 401 && user != null) {
        await logout();
        notice = 'This account is no longer available.';
        view = 'auth';
        authMode = 'login';
        notifyListeners();
      }
    } catch (_) {}
  }

  /// Normal logout keeps the remembered-device token (so "Remember me" still skips the code).
  Future<void> logout() async {
    if (user == null && api.token == null) return;
    await _clearSession();
    user = null;
    view = 'home';
    notifyListeners();
  }

  Future<void> deleteAccount() async {
    await api.deleteMe();
    await _prefs?.remove('pk_trusted');
    await _prefs?.remove('pk_trusted_exp');
    await logout();
  }
}
