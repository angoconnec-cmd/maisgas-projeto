/// Independent, deliberately small boundaries for the internal pilot.
class PilotRequestGate {
  PilotRequestGate();
  bool _used = false;
  bool get used => _used;

  /// This is a local safety net, not a substitute for the Google Cloud quota.
  bool reserve() {
    if (_used) return false;
    _used = true;
    return true;
  }
}

bool isPilotOrigin(double lat, double lng) =>
    lat.isFinite &&
    lng.isFinite &&
    lat >= -15.25 &&
    lat <= -15.12 &&
    lng >= 12.09 &&
    lng <= 12.23;

String? remainingTimeLabel(double seconds) {
  if (!seconds.isFinite || seconds < 0) return null;
  if (seconds < 60) return 'Menos de 1 min';
  return '${(seconds / 60).ceil()} min';
}

String? remainingDistanceLabel(double metres) {
  if (!metres.isFinite || metres < 0) return null;
  if (metres < 1000) return '${metres.round()} m';
  return '${(metres / 1000).toStringAsFixed(1).replaceAll('.', ',')} km';
}
