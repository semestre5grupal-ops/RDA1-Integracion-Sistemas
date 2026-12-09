import 'dart:convert';

import 'package:booking_flutter/providers/auth_provider.dart';
import 'package:booking_flutter/screens/auth/login_screen.dart';
import 'package:booking_flutter/screens/main_shell.dart';
import 'package:booking_flutter/providers/currency_provider.dart';
import 'package:booking_flutter/services/api_client.dart';
import 'package:booking_flutter/services/sesion_storage.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

http.Response _json(Object body, int status) => http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'});

Map<String, dynamic> _sesion(String token) => {
      'access_token': token,
      'refresh_token': 'refresh-$token',
      'expires_in': 3600,
      'user': {'email': 'ana@correo.ec', 'user_metadata': {'nombre': 'Ana'}},
    };

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({'booking_cookie_decision': 'all'}));
  tearDown(ApiClient.resetConfig);

  group('401 del servidor', () {
    test('si la sesión se renovó y el recurso igual da 401, NO se cierra la sesión', () async {
      var cerro = false;
      ApiClient.configureAuth(
        tokenProvider: () => 'viejo',
        onRefreshToken: () async => 'nuevo',
        onUnauthorized: () async => cerro = true,
        client: MockClient((_) async => _json({'title': 'Unauthorized'}, 401)),
      );
      final res = await ApiClient.get('/recurso');
      expect(res.statusCode, 401);
      expect(cerro, isFalse);
    });

    test('si la sesión no se pudo renovar, se cierra y se pide login', () async {
      var cerro = false;
      ApiClient.configureAuth(
        tokenProvider: () => 'viejo',
        onRefreshToken: () async => null,
        onUnauthorized: () async => cerro = true,
        client: MockClient((_) async => _json({'title': 'Unauthorized'}, 401)),
      );
      await ApiClient.get('/recurso');
      expect(cerro, isTrue);
    });
  });

  test('varias pantallas renovando a la vez usan UNA sola renovación (el refresh token se rota)', () async {
    var renovaciones = 0;
    final ahora = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final p = AuthProvider(
      storage: MemorySesionStorage({
        'auth_token': 'viejo',
        'auth_refresh_token': 'refresh-0',
        'auth_expires_at': '${ahora + 3600}',
        'auth_user_data': jsonEncode({'nombre': 'Ana', 'email': 'ana@correo.ec'}),
      }),
      client: MockClient((req) async {
        renovaciones++;
        await Future<void>.delayed(const Duration(milliseconds: 20));
        return _json(_sesion('nuevo-$renovaciones'), 200);
      }),
    );
    await p.initAuth();
    final tokens = await Future.wait(List.generate(4, (_) => p.renovarTokenSiAplica()));
    expect(renovaciones, 1);
    expect(tokens.toSet(), {'nuevo-1'});
    p.dispose();
  });

  testWidgets('tras caducar la sesión, iniciar sesión vuelve a la app y no deja la pantalla en negro', (t) async {
    final original = FlutterError.onError;
    FlutterError.onError = (d) {
      if (d.exception.runtimeType.toString().contains('NetworkImageLoadException')) return;
      original?.call(d);
    };
    addTearDown(() => FlutterError.onError = original);
    final nav = GlobalKey<NavigatorState>();
    final auth = AuthProvider(
      storage: MemorySesionStorage(),
      client: MockClient((_) async => _json(_sesion('ok'), 200)),
    );
    await t.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: auth),
        ChangeNotifierProvider(create: (_) => CurrencyProvider()),
      ],
      child: MaterialApp(navigatorKey: nav, home: const MainShell(), routes: {'/login': (_) => const LoginScreen()}),
    ));
    await t.pump(const Duration(milliseconds: 300));
    // Lo que hace main.dart ante un 401 sin renovación posible.
    nav.currentState!.pushNamedAndRemoveUntil('/login', (r) => r.isFirst);
    await t.pumpAndSettle();
    expect(LoginScreen.abierto, isTrue);

    await t.enterText(find.byType(TextField).at(0), 'ana@correo.ec');
    await t.enterText(find.byType(TextField).at(1), 'Secreta123');
    await t.tap(find.widgetWithText(ElevatedButton, 'Iniciar sesión').first);
    await t.pumpAndSettle();
    expect(find.byType(LoginScreen), findsNothing);
    expect(find.byType(MainShell), findsOneWidget);
    expect(auth.isAuthenticated, isTrue);
    auth.dispose();
  });
}
