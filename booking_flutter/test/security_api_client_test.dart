import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:booking_flutter/providers/auth_provider.dart';
import 'package:booking_flutter/services/api_client.dart';

void main() {
  tearDown(() {
    ApiClient.resetConfig();
  });

  test('ApiClient inyecta Bearer y X-Correlation-Id con formato corr-app-<uuid>', () async {
    late Map<String, String> capturedHeaders;
    final mockClient = MockClient((req) async {
      capturedHeaders = req.headers;
      return http.Response('{"ok":true}', 200);
    });

    ApiClient.configureAuth(
      tokenProvider: () => 'jwt-token-valido',
      client: mockClient,
    );

    final res = await ApiClient.get('/vuelos/search');
    expect(res.statusCode, 200);
    expect(capturedHeaders['Authorization'], 'Bearer jwt-token-valido');
    expect(capturedHeaders['X-Correlation-Id'], startsWith('corr-app-'));
    expect(
      capturedHeaders['traceparent'],
      matches(RegExp(r'^00-[0-9a-f]{32}-[0-9a-f]{16}-01$')),
    );
  });

  test('ApiClient reintenta 1 vez con refresh_token ante HTTP 401 y purga sesión si falla', () async {
    int attempts = 0;
    bool unauthorizedTriggered = false;

    final mockClient = MockClient((req) async {
      attempts++;
      if (attempts == 1) {
        return http.Response('{"title":"Unauthorized"}', 401);
      }
      expect(req.headers['Authorization'], 'Bearer jwt-token-renovado');
      return http.Response('{"ok":true}', 200);
    });

    ApiClient.configureAuth(
      tokenProvider: () => 'jwt-token-expirado',
      onRefreshToken: () async => 'jwt-token-renovado',
      onUnauthorized: () async => unauthorizedTriggered = true,
      client: mockClient,
    );

    final res = await ApiClient.get('/esb/aggregate/mis-reservas/usr-1');
    expect(res.statusCode, 200);
    expect(attempts, 2);
    expect(unauthorizedTriggered, isFalse);

    // Ahora probar 401 irrecuperable: debe invocar onUnauthorized
    final failClient = MockClient((_) async => http.Response('{"title":"Unauthorized"}', 401));
    ApiClient.configureAuth(
      tokenProvider: () => 'jwt-invalido',
      onRefreshToken: () async => null,
      onUnauthorized: () async => unauthorizedTriggered = true,
      client: failClient,
    );

    final failedRes = await ApiClient.get('/esb/aggregate/mis-reservas/usr-1');
    expect(failedRes.statusCode, 401);
    expect(unauthorizedTriggered, isTrue);
  });

  test('AuthUser serializa y restaura id (UUID) para mitigación BOLA', () {
    final user = AuthUser(
      id: 'uuid-1234',
      nombre: 'Ana',
      apellido: 'Pérez',
      email: 'ana@booking.com',
      cedula: '1710034065',
      telefono: '0999999999',
      rolApp: 'cliente',
    );

    final restored = AuthUser.fromJson(user.toJson());
    expect(restored.id, 'uuid-1234');
    expect(restored.esAdmin, isFalse);
  });
}
