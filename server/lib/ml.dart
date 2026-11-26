/// Wait-time prediction in pure Dart (replaces scikit-learn).
///
/// Predicts: minutes until a driver is called.
/// Model   : weighted linear regression  wait = position × (a + b·rushHour + c·weekend + d·route)
///           solved with the normal equations — the same idea as the old model, small and instant.
/// Starts from synthetic "typical tricycle terminal" data so it works on day one, then
/// "Retrain" blends in REAL waits (samples saved when an admin taps "#1 has left"), weighted 5x.
import 'dart:math';

import 'db.dart';
import 'util.dart';

class Ml {
  static const double fallbackMinPerPosition = 3.0;
  static List<double>? _beta;
  static Map<String, dynamic> _meta = {'trained': false};

  static Map<String, dynamic> info() => Map<String, dynamic>.from(_meta);

  static List<double> _feat(int pos, int hour, int dow, int route) {
    final rush = ((hour >= 6 && hour <= 8) || (hour >= 16 && hour <= 18)) ? 1.0 : 0.0;
    final weekend = dow >= 5 ? 1.0 : 0.0;
    return [pos.toDouble(), pos * rush, pos * weekend, (pos * (route % 3)).toDouble()];
  }

  static double _gauss(Random r) {
    final u = 1 - r.nextDouble();
    final v = r.nextDouble();
    return sqrt(-2 * log(u)) * cos(2 * pi * v);
  }

  static List<_Sample> _synthetic([int n = 2500]) {
    final rng = Random(42);
    final out = <_Sample>[];
    for (var i = 0; i < n; i++) {
      final route = 1 + rng.nextInt(7);
      final hour = 5 + rng.nextInt(18);
      final dow = rng.nextInt(7);
      final qlen = 1 + rng.nextInt(11);
      final pos = rng.nextInt(qlen);
      final rush = ((hour >= 6 && hour <= 8) || (hour >= 16 && hour <= 18)) ? 1.0 : 0.0;
      final perPos = 4.2 - 1.6 * rush - 0.4 * (dow >= 5 ? 1 : 0) + (route % 3) * 0.25; // busier = trikes leave faster
      final y = max(0.0, pos * perPos + _gauss(rng) * 0.9);
      out.add(_Sample(_feat(pos, hour, dow, route), y, 1));
    }
    return out;
  }

  /// Train (or retrain). Returns the metrics.
  static Map<String, dynamic> train(Db db) {
    final rows = _synthetic();
    final real = db.t['samples']!;
    for (final r in real) {
      rows.add(_Sample(
        _feat(r['position'] as int, r['hour'] as int, r['dow'] as int, r['route_id'] as int),
        (r['wait_minutes'] as num).toDouble(),
        5, // real data counts 5x so it gradually overrides the synthetic prior
      ));
    }
    final idx = List<int>.generate(rows.length, (i) => i)..shuffle(Random(7));
    final cut = (rows.length * 0.8).floor();
    final tr = [for (final i in idx.take(cut)) rows[i]];
    final te = [for (final i in idx.skip(cut)) rows[i]];

    final beta = _fit(tr);
    var err = 0.0;
    for (final s in te) {
      err += (_dot(beta, s.x) - s.y).abs();
    }
    final mae = te.isEmpty ? 0.0 : err / te.length;
    _beta = beta;
    _meta = {
      'trained': true,
      'mae_minutes': double.parse(mae.toStringAsFixed(2)),
      'samples': rows.length + real.length * 4, // counted like the old model: real rows x5
      'real_samples': real.length,
    };
    return info();
  }

  static double _dot(List<double> a, List<double> b) {
    var s = 0.0;
    for (var i = 0; i < a.length; i++) {
      s += a[i] * b[i];
    }
    return s;
  }

  /// Weighted ridge regression via the normal equations (XᵀWX + λI) β = XᵀWy.
  static List<double> _fit(List<_Sample> data) {
    const k = 4;
    final a = List.generate(k, (_) => List<double>.filled(k + 1, 0)); // augmented matrix
    for (final s in data) {
      for (var i = 0; i < k; i++) {
        for (var j = 0; j < k; j++) {
          a[i][j] += s.w * s.x[i] * s.x[j];
        }
        a[i][k] += s.w * s.x[i] * s.y;
      }
    }
    for (var i = 0; i < k; i++) {
      a[i][i] += 1e-3;
    }
    for (var c = 0; c < k; c++) {
      var p = c;
      for (var r = c + 1; r < k; r++) {
        if (a[r][c].abs() > a[p][c].abs()) p = r;
      }
      final tmp = a[c];
      a[c] = a[p];
      a[p] = tmp;
      for (var r = 0; r < k; r++) {
        if (r == c) continue;
        final f = a[r][c] / a[c][c];
        for (var j = c; j <= k; j++) {
          a[r][j] -= f * a[c][j];
        }
      }
    }
    return [for (var i = 0; i < k; i++) a[i][k] / a[i][i]];
  }

  /// Estimated minutes until called. [position] is 0-based (0 = next).
  static int predict(int position, int queueLen, int hour, int dow, int routeId) {
    if (position <= 0) return 0;
    final b = _beta;
    if (b == null) return (position * fallbackMinPerPosition).round();
    final y = _dot(b, _feat(position, hour, dow, routeId));
    return max(1, y.round());
  }

  /// Predicted wait for a driver at position #4 in a 6-long queue, hour by hour.
  static List<Map<String, int>> demandCurve(int routeId, int dow) =>
      [for (var h = 5; h < 23; h++) {'hour': h, 'wait': predict(3, 6, h, dow, routeId)}];
}

class _Sample {
  final List<double> x;
  final double y;
  final double w;
  _Sample(this.x, this.y, this.w);
}
