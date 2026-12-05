import 'package:geolocator/geolocator.dart';

class LocationService {
  /// Returns the current GPS position or throws a readable message.
  static Future<Position> current() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      throw 'Please turn on the GPS / location service';
    }
    var perm = await Geolocator.checkPermission();
    if (perm == LocationPermission.denied) {
      perm = await Geolocator.requestPermission();
    }
    if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) {
      throw 'Location permission is required. Allow it from the app settings';
    }
    return Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(accuracy: LocationAccuracy.high),
    );
  }
}
