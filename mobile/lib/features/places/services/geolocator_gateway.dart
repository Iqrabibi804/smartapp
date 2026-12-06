import 'dart:async';

import 'package:geolocator/geolocator.dart';

import 'location_outcome.dart';

/// geolocator-backed [LocationGateway]. Permission outcomes are mapped to the
/// same enum on Android, iOS and Web.
class GeolocatorGateway implements LocationGateway {
  const GeolocatorGateway();

  GatewayPermission _map(LocationPermission p) => switch (p) {
        LocationPermission.whileInUse ||
        LocationPermission.always =>
          GatewayPermission.granted,
        LocationPermission.denied => GatewayPermission.denied,
        LocationPermission.deniedForever => GatewayPermission.deniedForever,
        _ => GatewayPermission.unknown,
      };

  @override
  Future<bool> isServiceEnabled() => Geolocator.isLocationServiceEnabled();

  @override
  Future<GatewayPermission> checkPermission() async =>
      _map(await Geolocator.checkPermission());

  @override
  Future<GatewayPermission> requestPermission() async =>
      _map(await Geolocator.requestPermission());

  @override
  Future<({double latitude, double longitude})> currentPosition(
      Duration timeout) async {
    try {
      final p = await Geolocator.getCurrentPosition(
        locationSettings: LocationSettings(
          accuracy: LocationAccuracy.medium,
          timeLimit: timeout,
        ),
      );
      return (latitude: p.latitude, longitude: p.longitude);
    } on TimeoutException {
      throw const LocationGatewayException(LocationFailure.timeout);
    } on LocationServiceDisabledException {
      throw const LocationGatewayException(LocationFailure.servicesDisabled);
    } on PermissionDeniedException {
      throw const LocationGatewayException(LocationFailure.permissionDenied);
    }
  }
}
