import 'dart:math' as math;

/// Same smoothing as the PWA's `geo-filter.js` (a small Kalman filter): GPS wobble while standing still is
/// ignored, real movement is followed. Only used for the on-screen dot, never for the points sent to the server.
///
/// Standing still is "strict": a fix that is vaguer than what the dot already knows (the phone fell back from
/// GPS to Wi-Fi/cell indoors) cannot drag the dot away, and the dot only relocates without a speed reading
/// after three precise fixes in a row agree that it is somewhere else.
class GeoFilter {
  GeoFilter({this.maxAccuracy = 60, this.idleSpeed = 0.3, this.minStep = 3});
  final double maxAccuracy, idleSpeed, minStep;

  double? _lat, _lng;
  double _outLat = 0, _outLng = 0;
  double _variance = 0; // m²
  int _lastMs = 0;
  int _away = 0;

  static double metres(double aLat, double aLng, double bLat, double bLng) {
    const rad = math.pi / 180;
    final s1 = math.sin((bLat - aLat) * rad / 2), s2 = math.sin((bLng - aLng) * rad / 2);
    final h = s1 * s1 + math.cos(aLat * rad) * math.cos(bLat * rad) * s2 * s2;
    return 12742000 * math.asin(math.sqrt(h));
  }

  /// Real movement: a speed clearly above walking-pace noise and above its own error bar.
  static bool moving(double speed, double speedAccuracy) => speed > 1.0 && (speedAccuracy <= 0 || speed > speedAccuracy);

  /// The new dot position, or null when the dot should stay where it is.
  ({double lat, double lng, double accuracy})? push(
      {required double lat, required double lng, required double accuracy, required double speed, double speedAccuracy = 0, required int timeMs}) {
    final acc = math.max(accuracy > 0 ? accuracy : 25.0, 5.0);
    if (_lat == null) {
      _lat = _outLat = lat;
      _lng = _outLng = lng;
      _variance = acc * acc;
      _lastMs = timeMs;
      return (lat: lat, lng: lng, accuracy: acc);
    }
    if (acc > maxAccuracy) return null; // too vague to trust
    final dt = math.max((timeMs - _lastMs) / 1000, 0.0);
    _lastMs = timeMs;
    final go = moving(speed, speedAccuracy);
    final q = go ? speed : idleSpeed;
    _variance += dt * q * q;
    final sd = math.sqrt(_variance);
    final far = metres(_lat!, _lng!, lat, lng) > 2 * acc + 10;
    // Three precise fixes in a row somewhere else: the user really moved (slow walk, no speed reading).
    _away = far && acc <= 25 ? _away + 1 : 0;
    if (_away >= 3) {
      _variance = math.max(_variance, 4 * acc * acc);
      _away = 0;
    } else if (!go && (far || acc > 2 * sd + 10)) {
      return null; // standing still: a stray or vaguer fix may not pull the dot
    }
    final k = _variance / (_variance + acc * acc);
    _lat = _lat! + k * (lat - _lat!);
    _lng = _lng! + k * (lng - _lng!);
    _variance *= 1 - k;
    // Dead band: ignore wobble smaller than the filter's own uncertainty (much smaller while walking or driving).
    final band = go ? 0.5 : math.max(minStep, math.sqrt(_variance));
    if (metres(_outLat, _outLng, _lat!, _lng!) < band) return null;
    _outLat = _lat!;
    _outLng = _lng!;
    return (lat: _outLat, lng: _outLng, accuracy: math.sqrt(_variance));
  }
}
