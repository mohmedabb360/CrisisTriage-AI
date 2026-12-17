import 'package:geolocator/geolocator.dart';

/// GPS konum alma işleminin sonucunu taşır.
class LocationResult {
  const LocationResult({
    this.latitude,
    this.longitude,
    this.errorMessage,
  });

  final double? latitude;
  final double? longitude;
  final String? errorMessage;

  bool get isSuccess => latitude != null && longitude != null;
}

/// Cihazın GPS donanımından mevcut enlem ve boylam bilgisini okuyan servis.
class LocationService {
  /// İzinleri kontrol ederek yüksek doğrulukta mevcut konumu döndürür.
  Future<LocationResult> getCurrentLocation() async {
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        return const LocationResult(
          errorMessage:
              'Konum servisi (GPS) kapalı. Lütfen cihaz ayarlarından açın.',
        );
      }

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }

      if (permission == LocationPermission.denied) {
        return const LocationResult(
          errorMessage: 'Konum izni reddedildi.',
        );
      }

      if (permission == LocationPermission.deniedForever) {
        return const LocationResult(
          errorMessage:
              'Konum izni kalıcı olarak reddedildi. Uygulama ayarlarından izin verin.',
        );
      }

      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 12),
        ),
      );

      return LocationResult(
        latitude: position.latitude,
        longitude: position.longitude,
      );
    } catch (_) {
      return const LocationResult(
        errorMessage: 'GPS konumu alınamadı. Açık alanda tekrar deneyin.',
      );
    }
  }
}
