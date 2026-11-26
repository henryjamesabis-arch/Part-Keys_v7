import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

class ApiException implements Exception {
  final String message;
  final int status;
  ApiException(this.message, this.status);
  @override
  String toString() => message;
}

typedef Json = Map<String, dynamic>;

/// Talks to the Dart (shelf) backend.
/// Change the address with:  flutter run -d chrome --dart-define=API_URL=http://127.0.0.1:8000
/// (127.0.0.1, not localhost: on Windows "localhost" tries IPv6 first and every request waits ~1-2 s before falling back = lag)
class Api {
  static const String base = String.fromEnvironment('API_URL', defaultValue: 'http://127.0.0.1:8000');
  static const Duration _limit = Duration(seconds: 20);
  String? token;

  Map<String, String> get _headers => {
        'Content-Type': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
      };

  Future<dynamic> _send(String method, String path, [Object? body]) async {
    final uri = Uri.parse('$base$path');
    final payload = body == null ? null : jsonEncode(body);
    http.Response r;
    try {
      switch (method) {
        case 'POST':
          r = await http.post(uri, headers: _headers, body: payload).timeout(_limit);
          break;
        case 'PUT':
          r = await http.put(uri, headers: _headers, body: payload).timeout(_limit);
          break;
        case 'DELETE':
          r = await http.delete(uri, headers: _headers).timeout(_limit);
          break;
        default:
          r = await http.get(uri, headers: _headers).timeout(_limit);
      }
    } catch (_) {
      throw ApiException('Cannot reach the server. Is the backend running?', 0);
    }
    dynamic data;
    try {
      data = r.body.isEmpty ? null : jsonDecode(utf8.decode(r.bodyBytes));
    } catch (_) {
      data = null;
    }
    if (r.statusCode >= 200 && r.statusCode < 300) return data;
    var msg = 'Something went wrong. Please try again.';
    if (data is Map && data['detail'] != null) {
      final d = data['detail'];
      if (d is String) {
        msg = d;
      } else if (d is List && d.isNotEmpty && d.first is Map && (d.first as Map)['msg'] != null) {
        msg = 'Please check your entries.';
      }
    }
    throw ApiException(msg, r.statusCode);
  }

  Future<Json> _obj(String m, String p, [Object? b]) async => Map<String, dynamic>.from(await _send(m, p, b) as Map);
  Future<List<Json>> _list(String p) async =>
      (await _send('GET', p) as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();

  // auth
  Future<Json> login(String u, String p, bool remember, String? trusted) => _obj('POST', '/auth/login',
      {'username': u, 'password': p, 'remember_me': remember, 'trusted_token': trusted});
  Future<Json> loginVerify(String challenge, String code, bool remember) =>
      _obj('POST', '/auth/login/verify', {'challenge': challenge, 'code': code, 'remember_me': remember});
  Future<Json> loginResend(String challenge) => _obj('POST', '/auth/login/resend', {'challenge': challenge});
  Future<Json> sendCode(String email) => _obj('POST', '/auth/send-code', {'email': email});
  Future<Json> register(Json body) => _obj('POST', '/auth/register', body);
  Future<Json> me() => _obj('GET', '/me');
  Future<void> deleteMe() => _send('DELETE', '/me');
  Future<Json> setFavorite(int? routeId) => _obj('PUT', '/me/favorite', {'route_id': routeId});

  // live sync: the server answers when something changed (or after ~15 s)
  Future<int> liveWait(int since) async => (await _obj('GET', '/live/wait?since=$since'))['v'] as int;

  // public + shared
  Future<Json> publicLive() => _obj('GET', '/public/live');
  Future<List<Json>> routes() => _list('/routes');
  Future<Json> routeQueue(int id) => _obj('GET', '/routes/$id/queue');
  Future<Json> demand(int routeId) => _obj('GET', '/ml/demand/$routeId');

  // driver
  Future<Json> driverStatus() => _obj('GET', '/driver/status');
  Future<void> requestSpot(int routeId) => _send('POST', '/driver/request-spot', {'route_id': routeId});
  Future<void> cancelRequest() => _send('DELETE', '/driver/request-spot');
  Future<void> leaveQueue() => _send('POST', '/driver/leave');

  // admin
  Future<Json> adminOverview() => _obj('GET', '/admin/overview');
  Future<Json> adminRequests() => _obj('GET', '/admin/requests');
  Future<List<Json>> adminDrivers() => _list('/admin/drivers');
  Future<List<Json>> adminPassengers() => _list('/admin/passengers');
  Future<List<Json>> adminRoutes() => _list('/admin/routes');
  Future<List<Json>> adminLog() => _list('/admin/log');
  Future<void> driverAction(int id, String action) => _send('POST', '/admin/drivers/$id/$action');
  Future<void> setDriverRoute(int id, int routeId) => _send('PUT', '/admin/drivers/$id/route', {'route_id': routeId});
  Future<void> spotAction(int id, String action) => _send('POST', '/admin/spot-requests/$id/$action');
  Future<void> addRoute(String name) => _send('POST', '/admin/routes', {'name': name});
  Future<void> callNext(int id) => _send('POST', '/admin/routes/$id/next');
  Future<void> removeEntry(int id) => _send('DELETE', '/admin/queue/$id');
  Future<void> deleteDriver(int id) => _send('DELETE', '/admin/drivers/$id');
  Future<void> deletePassenger(int id) => _send('DELETE', '/admin/passengers/$id');
  Future<void> deleteRoute(int id) => _send('DELETE', '/admin/routes/$id');
  Future<Json> retrain() => _obj('POST', '/admin/ml/retrain');
}
