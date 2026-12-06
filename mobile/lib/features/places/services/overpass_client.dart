import 'dart:async';

enum OverpassFailureKind {
  /// DNS failure, offline, connection refused, blocked by CORS.
  connection,
  timeout,

  /// The server answered with a non-success HTTP status.
  http,

  /// The server answered 200 but the body was not valid Overpass JSON.
  malformed,

  /// Overpass reported a runtime error / timeout inside a 200 response.
  serverRuntime,
}

class OverpassHttpResponse {
  const OverpassHttpResponse(this.statusCode, this.data);
  final int statusCode;
  final Object? data;
}

class OverpassTransportException implements Exception {
  const OverpassTransportException(this.kind, [this.message = '']);
  final OverpassFailureKind kind;
  final String message;
  @override
  String toString() => 'OverpassTransportException($kind, $message)';
}

/// HTTP abstraction so retry/fallback logic is testable without a network.
abstract class OverpassTransport {
  Future<OverpassHttpResponse> get(String endpoint, String query);
}

class OverpassAttempt {
  const OverpassAttempt(this.endpoint, this.failure, {this.statusCode});
  final String endpoint;

  /// null means the attempt succeeded.
  final OverpassFailureKind? failure;
  final int? statusCode;
  bool get ok => failure == null;
}

class OverpassOutcome {
  const OverpassOutcome(this.elements, this.attempts);

  /// Non-null only when a server returned a valid Overpass response
  /// (which may legitimately contain zero elements).
  final List<Map<String, dynamic>>? elements;
  final List<OverpassAttempt> attempts;

  bool get ok => elements != null;

  /// True when at least one server answered (even with an error). In that case
  /// the user's connection works and the failure is on the API side.
  bool get reachedServer => attempts.any((a) =>
      a.failure == OverpassFailureKind.http ||
      a.failure == OverpassFailureKind.malformed ||
      a.failure == OverpassFailureKind.serverRuntime);

  String get summary => attempts
      .map((a) =>
          '${Uri.tryParse(a.endpoint)?.host ?? a.endpoint}:${a.failure?.name ?? 'ok'}${a.statusCode != null ? '(${a.statusCode})' : ''}')
      .join(', ');
}

typedef DelayFn = Future<void> Function(Duration d);

/// Tries each Overpass endpoint in order.
///  * 429/502/503/504 and runtime errors: retried on the same endpoint (bounded),
///    then the next endpoint is tried.
///  * timeouts / connection errors: go straight to the next endpoint (no wait).
///  * 400: the query itself is bad; stop immediately, other mirrors will agree.
///  * Last endpoint that worked is tried first next time.
class OverpassClient {
  OverpassClient({
    required this.transport,
    required List<String> endpoints,
    this.maxAttemptsPerEndpoint = 2,
    this.baseBackoff = const Duration(milliseconds: 700),
    DelayFn? delay,
  })  : assert(endpoints.isNotEmpty),
        _endpoints = List.of(endpoints),
        _delay = delay ?? ((d) => Future<void>.delayed(d));

  final OverpassTransport transport;
  final int maxAttemptsPerEndpoint;
  final Duration baseBackoff;
  final DelayFn _delay;
  final List<String> _endpoints;

  List<String> get endpointOrder => List.unmodifiable(_endpoints);

  static bool _retryableStatus(int s) =>
      s == 429 || s == 502 || s == 503 || s == 504;

  Future<OverpassOutcome> run(String query) async {
    final attempts = <OverpassAttempt>[];
    for (final endpoint in List.of(_endpoints)) {
      for (var attempt = 1; attempt <= maxAttemptsPerEndpoint; attempt++) {
        OverpassFailureKind? failure;
        int? status;
        try {
          final response = await transport.get(endpoint, query);
          status = response.statusCode;
          if (status == 200) {
            final parsed = _parse(response.data);
            if (parsed.elements != null) {
              attempts.add(OverpassAttempt(endpoint, null, statusCode: 200));
              _promote(endpoint);
              return OverpassOutcome(parsed.elements, attempts);
            }
            failure = parsed.failure;
          } else {
            failure = OverpassFailureKind.http;
          }
        } on OverpassTransportException catch (e) {
          failure = e.kind;
        } on TimeoutException {
          failure = OverpassFailureKind.timeout;
        } catch (_) {
          failure = OverpassFailureKind.connection;
        }
        attempts.add(OverpassAttempt(endpoint, failure, statusCode: status));

        if (status == 400) return OverpassOutcome(null, attempts);

        final retryable = (status != null && _retryableStatus(status)) ||
            failure == OverpassFailureKind.serverRuntime;
        if (retryable && attempt < maxAttemptsPerEndpoint) {
          await _delay(baseBackoff * attempt);
          continue;
        }
        break;
      }
    }
    return OverpassOutcome(null, attempts);
  }

  void _promote(String endpoint) {
    if (_endpoints.first == endpoint) return;
    _endpoints
      ..remove(endpoint)
      ..insert(0, endpoint);
  }

  ({List<Map<String, dynamic>>? elements, OverpassFailureKind? failure}) _parse(
      Object? data) {
    if (data is! Map || data['elements'] is! List) {
      return (elements: null, failure: OverpassFailureKind.malformed);
    }
    final elements = (data['elements'] as List)
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
    final remark = '${data['remark'] ?? ''}'.toLowerCase();
    // Overpass sometimes returns 200 with an empty list and a remark when the
    // query was aborted. That is not a real "no results".
    if (elements.isEmpty &&
        (remark.contains('runtime error') ||
            remark.contains('timed out') ||
            remark.contains('out of memory'))) {
      return (elements: null, failure: OverpassFailureKind.serverRuntime);
    }
    return (elements: elements, failure: null);
  }
}
