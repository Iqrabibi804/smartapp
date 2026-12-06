import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kIsWeb;

import 'overpass_client.dart';

/// Dio transport for Overpass. GET with a `data` query parameter is the most
/// browser-friendly form (no CORS preflight for a simple GET).
class DioOverpassTransport implements OverpassTransport {
  DioOverpassTransport({Dio? dio})
      : _dio = dio ??
            Dio(BaseOptions(
              connectTimeout: const Duration(seconds: 18),
              receiveTimeout: const Duration(seconds: 25),
              sendTimeout: const Duration(seconds: 18),
              // Browsers forbid setting User-Agent from Flutter Web (it logs
              // "Refused to set unsafe header"). Only native sets it.
              headers: kIsWeb
                  ? const {}
                  : const {
                      'User-Agent': 'SmartMapPunjab/1.0 (free OSM facilities search)'
                    },
              // Handle status codes ourselves so 429/5xx can be told apart
              // from network failures.
              validateStatus: (_) => true,
            ));

  final Dio _dio;

  @override
  Future<OverpassHttpResponse> get(String endpoint, String query) async {
    try {
      final r = await _dio.get<dynamic>(endpoint, queryParameters: {'data': query});
      return OverpassHttpResponse(r.statusCode ?? 0, r.data);
    } on DioException catch (e) {
      switch (e.type) {
        case DioExceptionType.connectionTimeout:
        case DioExceptionType.receiveTimeout:
        case DioExceptionType.sendTimeout:
          throw OverpassTransportException(OverpassFailureKind.timeout, '${e.message}');
        default:
          throw OverpassTransportException(OverpassFailureKind.connection, '${e.message}');
      }
    }
  }
}
