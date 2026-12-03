import 'package:geolocator/geolocator.dart';

class GeolocationService {
  const GeolocationService();

  static const Duration _timeout = Duration(seconds: 10);

  /// Returns the current device position, or `null` if location services are
  /// disabled, permission is denied (including deniedForever), or the position
  /// cannot be retrieved within the timeout. No fake coordinates are returned.
  Future<Position?> getCurrentPosition() async {
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        return null;
      }

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }

      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        return null;
      }

      return await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.low,
          timeLimit: _timeout,
        ),
      ).timeout(_timeout);
    } catch (_) {
      return null;
    }
  }
}
