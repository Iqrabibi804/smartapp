import 'dart:async';

enum LocationFailure {
  servicesDisabled,
  permissionDenied,
  permissionDeniedForever,
  timeout,
  unavailable,
}

enum GatewayPermission { denied, deniedForever, granted, unknown }

class LocationGatewayException implements Exception {
  const LocationGatewayException(this.failure);
  final LocationFailure failure;
}

/// Thin seam over the geolocator plugin so permission handling is testable.
abstract class LocationGateway {
  Future<bool> isServiceEnabled();
  Future<GatewayPermission> checkPermission();
  Future<GatewayPermission> requestPermission();
  Future<({double latitude, double longitude})> currentPosition(Duration timeout);
}

class LocationOutcome {
  const LocationOutcome.granted(this.latitude, this.longitude) : failure = null;
  const LocationOutcome.failed(LocationFailure this.failure)
      : latitude = null,
        longitude = null;

  final double? latitude;
  final double? longitude;
  final LocationFailure? failure;

  bool get isGranted => failure == null && latitude != null && longitude != null;

  /// User-facing explanation. Location problems are never reported as
  /// "no facilities found".
  String get message => switch (failure) {
        null => 'Using your current GPS location.',
        LocationFailure.servicesDisabled =>
          'Location services are turned off. Turn on GPS to search near you.',
        LocationFailure.permissionDenied =>
          'Location permission was denied. Allow location access to search near you.',
        LocationFailure.permissionDeniedForever =>
          'Location permission is blocked. Enable it in your device or browser settings to search near you.',
        LocationFailure.timeout =>
          'Could not get a GPS fix in time. Move to an open area and try again.',
        LocationFailure.unavailable =>
          'Your location is currently unavailable. Please try again.',
      };
}

Future<LocationOutcome> resolveUserLocation(
  LocationGateway gateway, {
  Duration timeout = const Duration(seconds: 15),
}) async {
  try {
    if (!await gateway.isServiceEnabled()) {
      return const LocationOutcome.failed(LocationFailure.servicesDisabled);
    }
    var permission = await gateway.checkPermission();
    if (permission == GatewayPermission.denied) {
      permission = await gateway.requestPermission();
    }
    switch (permission) {
      case GatewayPermission.granted:
        break;
      case GatewayPermission.denied:
        return const LocationOutcome.failed(LocationFailure.permissionDenied);
      case GatewayPermission.deniedForever:
        return const LocationOutcome.failed(
            LocationFailure.permissionDeniedForever);
      case GatewayPermission.unknown:
        return const LocationOutcome.failed(LocationFailure.unavailable);
    }
    final p = await gateway.currentPosition(timeout);
    return LocationOutcome.granted(p.latitude, p.longitude);
  } on LocationGatewayException catch (e) {
    return LocationOutcome.failed(e.failure);
  } on TimeoutException {
    return const LocationOutcome.failed(LocationFailure.timeout);
  } catch (_) {
    return const LocationOutcome.failed(LocationFailure.unavailable);
  }
}
