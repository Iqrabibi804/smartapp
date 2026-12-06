import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:smartmap_ai/features/places/services/location_outcome.dart';

class FakeGateway implements LocationGateway {
  FakeGateway({
    this.enabled = true,
    this.initial = GatewayPermission.granted,
    this.afterRequest,
    this.position = (latitude: 33.65, longitude: 72.45),
    this.positionError,
  });

  final bool enabled;
  final GatewayPermission initial;
  final GatewayPermission? afterRequest;
  final ({double latitude, double longitude}) position;
  final Object? positionError;
  int requests = 0;
  int positionCalls = 0;

  @override
  Future<bool> isServiceEnabled() async => enabled;
  @override
  Future<GatewayPermission> checkPermission() async => initial;
  @override
  Future<GatewayPermission> requestPermission() async {
    requests++;
    return afterRequest ?? initial;
  }

  @override
  Future<({double latitude, double longitude})> currentPosition(Duration timeout) async {
    positionCalls++;
    if (positionError != null) throw positionError!;
    return position;
  }
}

void main() {
  group('location outcomes', () {
    test('granted returns the real GPS coordinates', () async {
      final o = await resolveUserLocation(FakeGateway());
      expect(o.isGranted, isTrue);
      expect(o.latitude, 33.65);
      expect(o.longitude, 72.45);
      expect(o.failure, isNull);
    });

    test('services disabled: no permission prompt, no position request', () async {
      final g = FakeGateway(enabled: false);
      final o = await resolveUserLocation(g);
      expect(o.failure, LocationFailure.servicesDisabled);
      expect(o.isGranted, isFalse);
      expect(g.requests, 0);
      expect(g.positionCalls, 0);
    });

    test('denied then user allows -> granted after exactly one prompt', () async {
      final g = FakeGateway(initial: GatewayPermission.denied, afterRequest: GatewayPermission.granted);
      final o = await resolveUserLocation(g);
      expect(o.isGranted, isTrue);
      expect(g.requests, 1);
    });

    test('denied then user refuses -> permissionDenied, never reads position', () async {
      final g = FakeGateway(initial: GatewayPermission.denied, afterRequest: GatewayPermission.denied);
      final o = await resolveUserLocation(g);
      expect(o.failure, LocationFailure.permissionDenied);
      expect(g.positionCalls, 0);
    });

    test('permanently denied is reported separately and is not re-requested', () async {
      final g = FakeGateway(initial: GatewayPermission.deniedForever);
      final o = await resolveUserLocation(g);
      expect(o.failure, LocationFailure.permissionDeniedForever);
      expect(g.requests, 0);
    });

    test('denied then blocked forever during the prompt', () async {
      final g = FakeGateway(initial: GatewayPermission.denied, afterRequest: GatewayPermission.deniedForever);
      expect((await resolveUserLocation(g)).failure, LocationFailure.permissionDeniedForever);
    });

    test('undetermined permission -> unavailable', () async {
      final g = FakeGateway(initial: GatewayPermission.unknown);
      expect((await resolveUserLocation(g)).failure, LocationFailure.unavailable);
    });

    test('GPS timeout (TimeoutException) -> timeout', () async {
      final g = FakeGateway(positionError: TimeoutException('gps'));
      expect((await resolveUserLocation(g)).failure, LocationFailure.timeout);
    });

    test('gateway-classified failure is preserved', () async {
      final g = FakeGateway(
          positionError: const LocationGatewayException(LocationFailure.permissionDenied));
      expect((await resolveUserLocation(g)).failure, LocationFailure.permissionDenied);
    });

    test('unexpected exception -> unavailable (never crashes)', () async {
      final g = FakeGateway(positionError: StateError('boom'));
      expect((await resolveUserLocation(g)).failure, LocationFailure.unavailable);
    });

    test('every failure has its own non-empty message', () {
      final msgs = LocationFailure.values
          .map((f) => LocationOutcome.failed(f).message)
          .toList();
      expect(msgs.every((m) => m.isNotEmpty), isTrue);
      expect(msgs.toSet().length, LocationFailure.values.length);
      for (final m in msgs) {
        expect(m.toLowerCase(), isNot(contains('no facilities')));
      }
    });
  });
}
