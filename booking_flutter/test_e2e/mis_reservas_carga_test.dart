// Mis Reservas real (cuenta de prueba): las primeras reservas llegan sin esperar a la
// fuente más lenta (autos) y cada vuelo trae su número para poder buscarlo.
//   flutter test test_e2e/mis_reservas_carga_test.dart --dart-define=API_URL=https://booking-core-api.azurewebsites.net/api/v1
// ignore_for_file: avoid_print, invalid_use_of_visible_for_testing_member
import 'dart:convert';
import 'dart:io';

import 'package:booking_flutter/services/booking_services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUpAll(() {
    SharedPreferences.setMockInitialValues({});
    HttpOverrides.global = null;
  });

  test('carga progresiva y números de vuelo', () async {
    String b64(Object o) => base64Url.encode(utf8.encode(jsonEncode(o))).replaceAll('=', '');
    final exp = DateTime.now().add(const Duration(hours: 2)).millisecondsSinceEpoch ~/ 1000;
    final tok = '${b64({'alg': 'HS256'})}.${b64({
      'sub': '5e2e0a11-7b2c-4d3e-9f10-a1b2c3d4e5f6',
      'email': 'prueba.app.movil@example.com',
      'role': 'authenticated',
      'exp': exp
    })}.x';
    final reloj = Stopwatch()..start();
    int? primeraMs;
    final lista = await BookingServices.getMisReservas(
      token: tok,
      email: 'prueba.app.movil@example.com',
      alAvanzar: (parcial) {
        if (primeraMs == null && parcial.isNotEmpty) primeraMs = reloj.elapsedMilliseconds;
      },
    );
    final totalMs = reloj.elapsedMilliseconds;
    final numeros = await BookingServices.numerosDeVuelo(lista, token: tok);
    print('Primeras reservas en $primeraMs ms; todas en $totalMs ms; ${lista.length} reservas; números: ${numeros.values.expand((x) => x).toSet()}');
    expect(primeraMs, isNotNull);
    expect(primeraMs!, lessThan(totalMs));
    expect(numeros.values.where((n) => n.isNotEmpty), isNotEmpty);
  }, timeout: const Timeout(Duration(minutes: 2)));
}
