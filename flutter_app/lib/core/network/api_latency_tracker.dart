import 'dart:collection';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

class ApiLatencyMetric {
  final String method;
  final String path;
  final DateTime startedAt;
  final DateTime completedAt;
  final int durationMs;
  final int? statusCode;
  final bool isTimeout;
  final String? errorType;

  const ApiLatencyMetric({
    required this.method,
    required this.path,
    required this.startedAt,
    required this.completedAt,
    required this.durationMs,
    this.statusCode,
    this.isTimeout = false,
    this.errorType,
  });

  bool get isSuccess => statusCode != null && statusCode! >= 200 && statusCode! < 300;
}

/// Lightweight client-side API latency telemetry interceptor.
/// Records non-sensitive request timing, HTTP status, and timeouts for diagnostics.
class ApiLatencyTracker extends Interceptor {
  ApiLatencyTracker._();
  static final ApiLatencyTracker instance = ApiLatencyTracker._();

  static const int _maxEntries = 100;
  static const String _startKey = '_obLatencyStart';
  final ListQueue<ApiLatencyMetric> _metrics = ListQueue<ApiLatencyMetric>(_maxEntries);

  List<ApiLatencyMetric> get recentMetrics => List.unmodifiable(_metrics);

  void clear() => _metrics.clear();

  void _record(ApiLatencyMetric metric) {
    if (_metrics.length >= _maxEntries) {
      _metrics.removeFirst();
    }
    _metrics.addLast(metric);
    if (kDebugMode) {
      debugPrint(
        '[ApiLatency] ${metric.method} ${metric.path} -> '
        '${metric.statusCode ?? metric.errorType ?? "ERR"} '
        '(${metric.durationMs}ms${metric.isTimeout ? ", TIMEOUT" : ""})',
      );
    }
  }

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    options.extra[_startKey] = DateTime.now();
    super.onRequest(options, handler);
  }

  @override
  void onResponse(Response response, ResponseInterceptorHandler handler) {
    final startedAt = response.requestOptions.extra[_startKey] as DateTime? ?? DateTime.now();
    final completedAt = DateTime.now();
    _record(
      ApiLatencyMetric(
        method: response.requestOptions.method,
        path: response.requestOptions.path,
        startedAt: startedAt,
        completedAt: completedAt,
        durationMs: completedAt.difference(startedAt).inMilliseconds,
        statusCode: response.statusCode,
      ),
    );
    super.onResponse(response, handler);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    final startedAt = err.requestOptions.extra[_startKey] as DateTime? ?? DateTime.now();
    final completedAt = DateTime.now();
    final isTimeout = err.type == DioExceptionType.connectionTimeout ||
        err.type == DioExceptionType.receiveTimeout ||
        err.type == DioExceptionType.sendTimeout;
    _record(
      ApiLatencyMetric(
        method: err.requestOptions.method,
        path: err.requestOptions.path,
        startedAt: startedAt,
        completedAt: completedAt,
        durationMs: completedAt.difference(startedAt).inMilliseconds,
        statusCode: err.response?.statusCode,
        isTimeout: isTimeout,
        errorType: err.type.name,
      ),
    );
    super.onError(err, handler);
  }
}
