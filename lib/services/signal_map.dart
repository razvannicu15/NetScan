import 'dart:math';

/// A place on the walked path, with the signal measured there.
class MapPoint {
  const MapPoint(this.x, this.y, this.rssi);
  final double x; // metres, east
  final double y; // metres, north
  final double rssi;

  double distanceTo(double px, double py) => sqrt((x - px) * (x - px) + (y - py) * (y - py));
}

/// Best place on the path: highest average signal within 1 m.
MapPoint? bestSpot(List<MapPoint> trail) {
  if (trail.length < 4) return null;
  MapPoint? best;
  for (final p in trail) {
    var sum = 0.0;
    var n = 0;
    for (final q in trail) {
      final dx = q.x - p.x, dy = q.y - p.y;
      if (dx * dx + dy * dy <= 1.0) {
        sum += q.rssi;
        n++;
      }
    }
    if (n < 2) continue;
    if (best == null || sum / n > best.rssi) best = MapPoint(p.x, p.y, sum / n);
  }
  return best;
}

/// Recent signal readings, to know what the signal was at the moment of a step.
class SignalLog {
  final List<(DateTime, double)> _log = [];

  void add(DateTime at, double rssi) {
    _log.add((at, rssi));
    if (_log.length > 60) _log.removeAt(0);
  }

  /// The reading closest in time to [at].
  double? at(DateTime at) {
    double? value;
    Duration? gap;
    for (final (t, r) in _log) {
      final g = t.difference(at).abs();
      if (gap == null || g < gap) {
        gap = g;
        value = r;
      }
    }
    return value;
  }
}
