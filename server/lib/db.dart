import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'util.dart';

/// Tiny file database: everything lives in memory and is saved to one JSON file (data/parkkeys.json).
/// Dart runs handlers one at a time, so there are no race conditions, and reads cost nothing (no lag).
class Db {
  static const tables = ['routes', 'users', 'queue', 'spots', 'otp', 'log', 'samples'];

  final String path;
  Db(this.path);

  final Map<String, List<Row>> t = {for (final k in tables) k: <Row>[]};
  final Map<String, int> seq = {};
  Timer? _timer;

  /// Goes up by one every time something changes. Phones/browsers wait on it (see /live/wait)
  /// so every screen updates the moment the data changes, with no refresh button.
  int version = 0;
  final StreamController<void> _changes = StreamController<void>.broadcast();
  Stream<void> get changes => _changes.stream;
  void bump() {
    version++;
    _changes.add(null);
  }

  Future<void> load() async {
    final f = File(path);
    if (!await f.exists()) return;
    try {
      final d = jsonDecode(await f.readAsString()) as Map;
      for (final k in tables) {
        final l = d[k];
        if (l is List) t[k] = l.map((e) => Row.from(e as Map)).toList();
      }
      final s = d['seq'];
      if (s is Map) s.forEach((k, v) => seq[k.toString()] = (v as num).toInt());
    } catch (e) {
      stderr.writeln('Could not read $path ($e). Starting empty.');
    }
  }

  int nextId(String table) {
    final n = (seq[table] ?? 0) + 1;
    seq[table] = n;
    return n;
  }

  Row add(String table, Row row) {
    row['id'] = nextId(table);
    t[table]!.add(row);
    return row;
  }

  Row? find(String table, bool Function(Row) test) {
    for (final r in t[table]!) {
      if (test(r)) return r;
    }
    return null;
  }

  List<Row> where(String table, bool Function(Row) test) => t[table]!.where(test).toList();

  Row? byId(String table, int? id) => id == null ? null : find(table, (r) => r['id'] == id);

  void remove(String table, bool Function(Row) test) => t[table]!.removeWhere(test);

  /// Saves shortly after the last change (several changes = one write).
  void save() {
    _timer?.cancel();
    _timer = Timer(const Duration(milliseconds: 250), flush);
  }

  Future<void> flush() async {
    _timer?.cancel();
    try {
      final f = File(path);
      await f.parent.create(recursive: true);
      final tmp = File('$path.tmp');
      await tmp.writeAsString(jsonEncode({...t, 'seq': seq}));
      try {
        await tmp.rename(path);
      } catch (_) {
        await f.writeAsString(await tmp.readAsString());
      }
    } catch (e) {
      stderr.writeln('Could not save $path: $e');
    }
  }
}
