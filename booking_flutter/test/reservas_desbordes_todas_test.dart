import 'dart:convert';

import 'package:booking_flutter/models/reserva.dart';
import 'package:booking_flutter/providers/auth_provider.dart';
import 'package:booking_flutter/providers/currency_provider.dart';
import 'package:booking_flutter/screens/reservas/mis_reservas_screen.dart';
import 'package:booking_flutter/screens/reservas/voucher_qr_screen.dart';
import 'package:booking_flutter/services/api_client.dart';
import 'package:booking_flutter/services/sesion_storage.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Desbordes de Mis Reservas y del voucher con reservas de vuelos, autos y
/// atracciones con textos largos (los de alojamiento están en otra prueba).
http.Response _json(Object b, [int s = 200]) => http.Response(jsonEncode(b), s, headers: {'content-type': 'application/json; charset=utf-8'});
const _mail = 'ana@correo.ec';
final _futuro = DateTime.now().add(const Duration(days: 20)).toIso8601String().split('T').first;

final _api = MockClient((req) async {
  final p = req.url.path;
  if (p.endsWith('/vuelos/bookings')) {
    return _json([
      {'id': 'VB-1', 'pnr': 'PNRVUELOLARGO123456', 'servicio_nombre': 'Quito (UIO) → Guayaquil (GYE) vuelo directo con equipaje', 'fecha': _futuro, 'total': 1999.5, 'status': 'CONFIRMED', 'proveedor': 'Aerolínea Andina del Pacífico Sur S.A.'},
      {'id': 'VB-2', 'pnr': 'PNRASISTIDOLARGO99', 'servicio_nombre': 'Vuelo asistido', 'fecha': '2026-12-01', 'total': 99, 'status': 'CONFIRMADO_ASISTIDO'},
    ]);
  }
  if (p.endsWith('/atracciones/reservations')) {
    return _json([
      {'id': 'AT-1', 'pnr': 'ATR-0001-RESERVA-LARGA', 'email': _mail, 'servicio_nombre': 'Tour Mitad del Mundo con guía bilingüe y almuerzo típico incluido', 'fecha': _futuro, 'hora': '08:30 - 17:45', 'total': 4500, 'status': 'CONFIRMADO_ASISTIDO'},
      {'id': 'AT-2', 'pnr': 'ATR-0002', 'email': _mail, 'servicio_nombre': 'Tour', 'fecha': _futuro, 'total': 45, 'status': 'CANCELLED'},
    ]);
  }
  if (p.endsWith('/autos/orders')) {
    return _json([
      {'id': 'AU-1', 'pnr': 'AUTO-0001-RESERVA-LARGA', 'email': _mail, 'vehiculo': {'marca': 'Chevrolet', 'modelo': 'Sail Sedán 1.5 Automático Full Equipo'}, 'fecha': _futuro, 'total': 1200, 'status': 'CONFIRMADO_ASISTIDO'},
      {'id': 'AU-2', 'pnr': 'AUTO-0002', 'email': _mail, 'vehiculo': {'marca': 'Kia', 'modelo': 'Rio'}, 'fecha': _futuro, 'total': 120, 'status': 'PENDING'},
    ]);
  }
  return _json(<dynamic>[]);
});

Future<List<String>> _desbordes(WidgetTester t, double ancho, Widget pantalla) async {
  final hallazgos = <String>[];
  final otros = <String>[];
  final original = FlutterError.onError;
  FlutterError.onError = (d) {
    final msg = d.exceptionAsString();
    if (d.exception.runtimeType.toString().contains('NetworkImageLoadException')) return;
    final lineas = RegExp(r'lib/[\w/]+\.dart:\d+').allMatches(d.toString()).map((m) => m.group(0)).toSet().join(', ');
    if (msg.contains('overflowed')) {
      hallazgos.add('${msg.split('\n').first} [$lineas]');
      // ignore: avoid_print
      print('DESBORDE ${ancho.toInt()}px $lineas :: ${msg.split('\n').first}');
    } else {
      otros.add('${msg.split('\n').first} [$lineas]');
    }
  };
  try {
    t.view.physicalSize = Size(ancho, 3000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final storage = MemorySesionStorage({
      'auth_token': 'jwt-real',
      'auth_refresh_token': 'r',
      'auth_expires_at': '${DateTime.now().add(const Duration(days: 1)).millisecondsSinceEpoch ~/ 1000}',
      'auth_user_data': jsonEncode({'nombre': 'Ana', 'apellido': 'Torres', 'email': _mail, 'cedula': '1712345675', 'telefono': '0991234567'}),
    });
    await t.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => AuthProvider(storage: storage, client: MockClient((_) async => _json({}, 400)))),
        ChangeNotifierProvider(create: (_) => CurrencyProvider()),
      ],
      child: MaterialApp(home: pantalla),
    ));
    for (var i = 0; i < 8; i++) {
      await t.pump(const Duration(milliseconds: 300));
    }
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 30));
  } finally {
    FlutterError.onError = original;
  }
  expect(otros, isEmpty, reason: 'excepciones distintas de desbordes');
  return hallazgos;
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    ApiClient.configureAuth(client: _api);
  });
  tearDown(ApiClient.resetConfig);

  for (final ancho in const [320.0, 360.0, 412.0]) {
    testWidgets('Mis Reservas (vuelos, autos, atracciones) sin desbordes a ${ancho.toInt()}px', (t) async {
      expect(await _desbordes(t, ancho, const MisReservasScreen()), isEmpty);
    });
    for (final (v, j) in [
      ('vuelos', {'id': 'VB-1', 'pnr': 'PNRVUELOLARGO123456', 'servicio_nombre': 'Quito → Guayaquil directo', 'fecha': '2026-12-20', 'hora': '07:45 - 09:10 (hora local)', 'total': 19999.5, 'status': 'CONFIRMADO_ASISTIDO'}),
      ('autos', {'id': 'AU-1', 'pnr': 'AUTO-0001', 'vehiculo': {'marca': 'Kia', 'modelo': 'Rio'}, 'fecha': '2026-12-23', 'total': 120, 'status': 'CONFIRMADO_ASISTIDO'}),
      ('atracciones', {'id': 'AT-1', 'pnr': 'ATR-1', 'servicio_nombre': 'Tour', 'fecha': '2026-12-22', 'hora': '08:30 - 17:45', 'total': 45, 'status': 'CANCELLED'}),
    ]) {
      testWidgets('Voucher de $v sin desbordes a ${ancho.toInt()}px', (t) async {
        expect(await _desbordes(t, ancho, VoucherQrScreen(reserva: Reserva.fromJson(j, forcedVertical: v))), isEmpty);
      });
    }
  }
}
