import 'dart:convert';

import 'package:booking_flutter/models/reserva.dart';
import 'package:booking_flutter/providers/auth_provider.dart';
import 'package:booking_flutter/providers/currency_provider.dart';
import 'package:booking_flutter/screens/reservas/mis_reservas_screen.dart';
import 'package:booking_flutter/services/api_client.dart';
import 'package:booking_flutter/services/sesion_storage.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

http.Response _json(Object b, [int s = 200]) => http.Response(jsonEncode(b), s, headers: {'content-type': 'application/json; charset=utf-8'});

/// Copia que guarda el checkout al reservar (nombre y total calculados en la app).
String _local(String id, String pnr, String nombre, double total, DateTime creada) => jsonEncode(Reserva(
      id: id,
      vertical: 'alojamientos',
      servicioNombre: nombre,
      fecha: '2026-12-10',
      checkin: '2026-12-10',
      checkout: '2026-12-12',
      total: total,
      estado: 'CONFIRMED',
      pnr: pnr,
      fechaCreacion: creada,
      fechaServicio: DateTime(2026, 12, 10),
    ).toJson());

void main() {
  testWidgets('Mis Reservas de alojamiento muestra lo que dice el servidor, no la copia local', (t) async {
    t.view.physicalSize = const Size(412, 4000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    SharedPreferences.setMockInitialValues({
      'reservas_alojamientos': [
        // Recién reservada en este teléfono: el servidor la tiene con otros datos.
        _local('11111111-0000-4000-8000-000000000001', 'BKG-315453', 'MOVIL PRUEBA (2 noches)', 199.99, DateTime.now()),
        // De otra cuenta / ya inexistente: el servidor no la devuelve.
        _local('22222222-0000-4000-8000-000000000002', 'BKG-000999', 'Hotel De Otra Cuenta (3 noches)', 999, DateTime.now().subtract(const Duration(days: 2))),
      ],
    });
    ApiClient.configureAuth(client: MockClient((req) async {
      if (req.url.path.endsWith('/alojamientos/reservations')) {
        return _json([
          {
            'reservation_id': '11111111-0000-4000-8000-000000000001',
            'codigo_reserva': 'BKG-315453',
            'status': 'RESERVADO',
            'checkin': '2026-12-10',
            'checkout': '2026-12-12',
            'huespedes': 2,
            'tipo_habitacion': {'nombre': 'Habitación Doble'},
            'total_price': {'currency': 'USD', 'total': 170},
            'created_at': DateTime.now().toIso8601String(),
            'nombre_alojamiento': 'MOVIL PRUEBA',
            'destino': 'Quito',
          }
        ]);
      }
      return _json(<dynamic>[]);
    }));
    addTearDown(ApiClient.resetConfig);

    final storage = MemorySesionStorage({
      'auth_token': 'jwt-real',
      'auth_refresh_token': 'r',
      'auth_expires_at': '${DateTime.now().add(const Duration(days: 1)).millisecondsSinceEpoch ~/ 1000}',
      'auth_user_data': jsonEncode({'nombre': 'Ana', 'apellido': 'T', 'email': 'ana@correo.ec', 'cedula': '1712345675', 'telefono': '0991234567'}),
    });
    await t.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => AuthProvider(storage: storage, client: MockClient((_) async => _json({}, 400)))),
        ChangeNotifierProvider(create: (_) => CurrencyProvider()),
      ],
      child: const MaterialApp(home: MisReservasScreen()),
    ));
    for (var i = 0; i < 8; i++) {
      await t.pump(const Duration(milliseconds: 300));
    }

    expect(find.text('MOVIL PRUEBA · Habitación Doble (2 personas)'), findsOneWidget);
    expect(find.text('MOVIL PRUEBA (2 noches)'), findsNothing);
    expect(find.textContaining('170.00'), findsWidgets);
    expect(find.textContaining('199.99'), findsNothing);
    expect(find.textContaining('Hotel De Otra Cuenta'), findsNothing);
    expect(find.text('Quito'), findsOneWidget);

    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 30));
  });
}
