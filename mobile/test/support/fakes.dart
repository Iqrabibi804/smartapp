import 'dart:async';
import 'dart:convert';

import 'package:smartmap_ai/features/places/services/facility_cache.dart';
import 'package:smartmap_ai/features/places/services/overpass_client.dart';

/// One scripted reply per call. A step is either a response or an exception.
typedef Step = Object; // OverpassHttpResponse | Exception

class RecordedCall {
  RecordedCall(this.endpoint, this.query);
  final String endpoint;
  final String query;
}

/// Replies by endpoint host so tests can script each mirror independently.
class FakeTransport implements OverpassTransport {
  FakeTransport(this.script, {this.fallback});

  /// host -> queue of steps. When a queue has one step left it repeats.
  final Map<String, List<Step>> script;
  final Step? fallback;
  final List<RecordedCall> calls = [];

  @override
  Future<OverpassHttpResponse> get(String endpoint, String query) async {
    calls.add(RecordedCall(endpoint, query));
    final host = Uri.parse(endpoint).host;
    final queue = script[host];
    final Step step;
    if (queue == null || queue.isEmpty) {
      step = fallback ??
          const OverpassTransportException(OverpassFailureKind.connection, 'no script');
    } else {
      step = queue.length > 1 ? queue.removeAt(0) : queue.first;
    }
    if (step is OverpassHttpResponse) return step;
    throw step as Object;
  }
}

OverpassHttpResponse okBody(List<Map<String, dynamic>> elements, {String? remark}) =>
    OverpassHttpResponse(200, {
      'elements': elements,
      if (remark != null) 'remark': remark,
    });

Map<String, dynamic> node(int id, String? name, double lat, double lon,
        {Map<String, String> extra = const {}}) =>
    {
      'type': 'node',
      'id': id,
      'lat': lat,
      'lon': lon,
      'tags': {if (name != null) 'name': name, ...extra},
    };

class FakeCache implements FacilityCacheStore {
  final Map<String, FacilityCacheEntry> store = {};
  final List<String> events = [];

  @override
  FacilityCacheEntry? read(String key) => store[key];

  @override
  Future<void> write(String key, List<Map<String, dynamic>> items, Duration ttl) async {
    // Round-trip through JSON exactly like the real Hive-backed cache does.
    final decoded = (jsonDecode(jsonEncode(items)) as List)
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
    store[key] = FacilityCacheEntry(decoded, savedAt: DateTime(2026, 12, 4, 10, 30));
    events.add('write:$key');
  }

  @override
  void reportOnline() => events.add('online');

  @override
  void reportOffline() => events.add('offline');
}
