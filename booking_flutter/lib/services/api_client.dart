import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';
import '../config/api_config.dart';

class ApiInvalidParam {
  final String name;
  final String reason;

  ApiInvalidParam({required this.name, required this.reason});

  factory ApiInvalidParam.fromJson(Map<String, dynamic> json) {
    return ApiInvalidParam(
      name: json['name']?.toString() ?? '',
      reason: json['reason']?.toString() ?? '',
    );
  }
}

class ApiException implements Exception {
  final int statusCode;
  final String title;
  final String detail;
  final String? code;
  final String? type;
  final List<ApiInvalidParam> invalidParams;
  final Map<String, dynamic>? rawBody;

  /// Código de la petición (`X-Correlation-Id`). Es el mismo que se manda al servidor,
  /// así que con él se encuentra la traza en el panel de observabilidad.
  final String? correlationId;

  ApiException({
    required this.statusCode,
    required this.title,
    required this.detail,
    this.code,
    this.type,
    this.invalidParams = const [],
    this.rawBody,
    this.correlationId,
  });

  String get userMessage {
    if (invalidParams.isNotEmpty) {
      return invalidParams.map((p) => p.reason.isNotEmpty ? p.reason : p.name).join(' · ');
    }
    if (detail.isNotEmpty) return detail;
    if (title.isNotEmpty) return title;
    return 'Error del servidor (HTTP $statusCode).';
  }

  /// Mensaje para mostrar en errores de compra: añade el código de soporte para
  /// que el equipo pueda seguir la petición de punta a punta.
  String get userMessageConCodigo {
    final c = correlationId;
    if (c == null || c.isEmpty) return userMessage;
    return '$userMessage\nCódigo de soporte: $c';
  }

  @override
  String toString() => userMessage;
}

class ApiClient {
  static http.Client _client = http.Client();
  static const Uuid _uuid = Uuid();
  static const String _fpKey = 'booking_device_fingerprint_v1';
  static String? _cachedFingerprint;

  /// Proveedor centralizado de JWT (inyecta Bearer automáticamente si no se pasa manual).
  static String? Function()? _tokenProvider;

  /// Callback opcional para renovar el token una sola vez ante HTTP 401.
  static Future<String?> Function()? _onRefreshToken;

  /// Callback determinista ante HTTP 401 irrecuperable (purga sesión + redirección a Login).
  static Future<void> Function()? _onUnauthorized;

  static void configureAuth({
    String? Function()? tokenProvider,
    Future<String?> Function()? onRefreshToken,
    Future<void> Function()? onUnauthorized,
    http.Client? client,
  }) {
    _tokenProvider = tokenProvider;
    _onRefreshToken = onRefreshToken;
    _onUnauthorized = onUnauthorized;
    if (client != null) _client = client;
  }

  static void resetConfig() {
    _tokenProvider = null;
    _onRefreshToken = null;
    _onUnauthorized = null;
    _client = http.Client();
  }

  /// Obtiene o genera la huella persistente del dispositivo (`X-Device-Fingerprint`),
  /// obligatoria en el contrato de vuelos (`/vuelos/*`) para asociar holds y reservas.
  static Future<String> getDeviceFingerprint() async {
    if (_cachedFingerprint != null && _cachedFingerprint!.isNotEmpty) {
      return _cachedFingerprint!;
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_fpKey);
      if (saved != null && saved.isNotEmpty) {
        _cachedFingerprint = saved;
        return saved;
      }
      final created = 'fl-${_uuid.v4()}';
      await prefs.setString(_fpKey, created);
      _cachedFingerprint = created;
      return created;
    } catch (_) {
      _cachedFingerprint ??= 'fl-${_uuid.v4()}';
      return _cachedFingerprint!;
    }
  }

  /// Genera un header W3C Trace Context válido (`00-<trace_id:32hex>-<span_id:16hex>-01`)
  /// para que las trazas en Jaeger nazcan desde la app móvil (Semana 10 §10.2).
  static String _generarTraceparent() {
    final traceId = _uuid.v4().replaceAll('-', '');
    final spanId = _uuid.v4().replaceAll('-', '').substring(0, 16);
    return '00-$traceId-$spanId-01';
  }

  static Future<Map<String, String>> _buildHeaders({
    String? token,
    String? idempotencyKey,
    String? correlationId,
    bool includeFingerprint = false,
  }) async {
    final corr = correlationId ?? 'corr-app-${_uuid.v4()}';
    final effectiveToken = (token != null && token.isNotEmpty) ? token : _tokenProvider?.call();
    final headers = <String, String>{
      'Content-Type': 'application/json',
      'Accept': 'application/json',
      'X-Correlation-Id': corr,
      'traceparent': _generarTraceparent(),
    };
    if (idempotencyKey != null && idempotencyKey.isNotEmpty) {
      headers['Idempotency-Key'] = idempotencyKey;
    }
    if (effectiveToken != null && effectiveToken.isNotEmpty) {
      headers['Authorization'] = 'Bearer $effectiveToken';
    }
    if (includeFingerprint) {
      headers['X-Device-Fingerprint'] = await getDeviceFingerprint();
    }
    return headers;
  }

  /// Ejecuta la llamada HTTP con manejo determinista de HTTP 401:
  /// 1) Si recibe 401 y la petición llevaba Bearer, intenta renovar 1 vez con refresh_token.
  /// 2) Si la renovación devuelve nuevo token, reintenta la solicitud original.
  /// 3) Si vuelve a responder 401 o la renovación falla, purga sesión y redirige a Login.
  static Future<http.Response> _executeWith401Interceptor(
    Future<http.Response> Function(Map<String, String> headers) send, {
    String? token,
    String? idempotencyKey,
    String? correlationId,
    bool includeFingerprint = false,
  }) async {
    final corr = correlationId ?? 'corr-app-${_uuid.v4()}';
    final headers = await _buildHeaders(
      token: token,
      idempotencyKey: idempotencyKey,
      correlationId: corr,
      includeFingerprint: includeFingerprint,
    );
    var res = await send(headers);
    if (res.statusCode == 401 && headers.containsKey('Authorization')) {
      final refreshed = await _onRefreshToken?.call();
      if (refreshed != null && refreshed.isNotEmpty) {
        final retryHeaders = await _buildHeaders(
          token: refreshed,
          idempotencyKey: idempotencyKey,
          correlationId: corr,
          includeFingerprint: includeFingerprint,
        );
        res = await send(retryHeaders);
      }
      // Solo se cierra la sesión si NO se pudo renovar. Si se renovó y el servidor
      // igual responde 401, el rechazo es de ese recurso y no de la sesión: se
      // devuelve el error a la pantalla sin sacar a la persona al login.
      if (res.statusCode == 401 && (refreshed == null || refreshed.isEmpty)) {
        await _onUnauthorized?.call();
      }
    }
    return res;
  }

  static ApiException parseError(http.Response res) {
    // El código que se mandó en la petición; si no está, el que devuelve el servidor.
    final corr = res.request?.headers['X-Correlation-Id'] ?? res.headers['x-correlation-id'];
    try {
      final decoded = jsonDecode(res.body);
      if (decoded is Map<String, dynamic>) {
        final rawParams = decoded['invalidParams'];
        final params = rawParams is List
            ? rawParams
                .whereType<Map>()
                .map((m) => ApiInvalidParam.fromJson(Map<String, dynamic>.from(m)))
                .toList()
            : <ApiInvalidParam>[];
        return ApiException(
          statusCode: res.statusCode,
          title: decoded['title']?.toString() ?? 'Error',
          detail: decoded['detail']?.toString() ?? decoded['message']?.toString() ?? '',
          code: decoded['code']?.toString(),
          type: decoded['type']?.toString(),
          invalidParams: params,
          rawBody: decoded,
          correlationId: corr,
        );
      }
    } catch (_) {}
    return ApiException(
      statusCode: res.statusCode,
      title: 'HTTP ${res.statusCode}',
      detail: res.body.isNotEmpty ? res.body : 'Error inesperado de comunicación.',
      correlationId: corr,
    );
  }

  static Uri _buildUri(String path, [Map<String, String>? queryParams]) {
    final base = Uri.parse('${ApiConfig.baseUrl}$path');
    if (queryParams == null || queryParams.isEmpty) return base;
    final clean = <String, String>{};
    queryParams.forEach((k, v) {
      if (v.isNotEmpty) clean[k] = v;
    });
    return base.replace(queryParameters: {...base.queryParameters, ...clean});
  }

  static Future<http.Response> get(
    String path, {
    Map<String, String>? queryParams,
    String? token,
    String? correlationId,
    bool includeFingerprint = false,
    Duration? timeout,
  }) async {
    final uri = _buildUri(path, queryParams);
    return _executeWith401Interceptor(
      (headers) => _client.get(uri, headers: headers).timeout(timeout ?? ApiConfig.timeout),
      token: token,
      correlationId: correlationId,
      includeFingerprint: includeFingerprint,
    );
  }

  static Future<http.Response> post(
    String path, {
    dynamic body,
    String? token,
    String? idempotencyKey,
    String? correlationId,
    bool includeFingerprint = false,
    Duration? timeout,
  }) async {
    final uri = _buildUri(path);
    return _executeWith401Interceptor(
      (headers) => _client
          .post(
            uri,
            headers: headers,
            body: body != null ? jsonEncode(body) : null,
          )
          .timeout(timeout ?? ApiConfig.timeout),
      token: token,
      idempotencyKey: idempotencyKey,
      correlationId: correlationId,
      includeFingerprint: includeFingerprint,
    );
  }

  static Future<http.Response> put(
    String path, {
    dynamic body,
    String? token,
    String? correlationId,
    bool includeFingerprint = false,
    Duration? timeout,
  }) async {
    final uri = _buildUri(path);
    return _executeWith401Interceptor(
      (headers) => _client
          .put(
            uri,
            headers: headers,
            body: body != null ? jsonEncode(body) : null,
          )
          .timeout(timeout ?? ApiConfig.timeout),
      token: token,
      correlationId: correlationId,
      includeFingerprint: includeFingerprint,
    );
  }

  static Future<http.Response> delete(
    String path, {
    Map<String, String>? queryParams,
    String? token,
    String? correlationId,
    bool includeFingerprint = false,
    Duration? timeout,
  }) async {
    final uri = _buildUri(path, queryParams);
    return _executeWith401Interceptor(
      (headers) => _client.delete(uri, headers: headers).timeout(timeout ?? ApiConfig.timeout),
      token: token,
      correlationId: correlationId,
      includeFingerprint: includeFingerprint,
    );
  }
}
