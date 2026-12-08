import 'dart:convert';

import 'package:booking_flutter/models/reserva.dart';
import 'package:booking_flutter/services/api_client.dart';
import 'package:booking_flutter/services/booking_services.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:flutter_test/flutter_test.dart';

/// Forma real de GET /alojamientos/reservations (buildReservaResponse y
/// AlojamientosSociosReservasService.respuesta): el hotel llega en
/// `nombre_alojamiento` y la foto en `photo_url`.
void main() {
  test('usa nombre_alojamiento con el formato de MisReservasPage.jsx', () {
    final r = Reserva.fromJson({
      'reservation_id': 'b1',
      'codigo_reserva': 'BKG-393637',
      'status': 'CONFIRMADO_ASISTIDO',
      'checkin': '2026-12-06',
      'checkout': '2026-12-08',
      'huespedes': 2,
      'habitaciones_count': 1,
      'tipo_habitacion': {'id': 't1', 'nombre': 'Habitación estándar'},
      'nombre_alojamiento': 'Hotel Grand Victoria',
      'destino': 'Loja',
      'photo_url': 'https://cdn/hotel.jpg',
      'total_price': {'currency': 'USD', 'total': 246},
    }, forcedVertical: 'alojamientos');
    expect(r.servicioNombre, 'Hotel Grand Victoria · Habitación estándar (2 personas)');
    expect(r.imagenUrl, 'https://cdn/hotel.jpg');
    expect(r.total, 246);
  });

  test('varias habitaciones, sin tipo y una persona', () {
    expect(
      Reserva.fromJson({
        'reservation_id': 'b2',
        'nombre_alojamiento': 'Hostal Andino',
        'habitaciones_count': 2,
        'tipo_habitacion': {'nombre': 'Doble'},
        'adultos': 3,
        'ninos': 1
      }, forcedVertical: 'alojamientos')
          .servicioNombre,
      'Hostal Andino · 2 × Doble (4 personas)',
    );
    expect(
      Reserva.fromJson({'reservation_id': 'b3', 'nombre_alojamiento': 'Casa Loja', 'huespedes': 1}, forcedVertical: 'alojamientos').servicioNombre,
      'Casa Loja (1 persona)',
    );
  });

  test('sin nombre_alojamiento conserva el comportamiento anterior', () {
    expect(Reserva.fromJson({'reservation_id': 'b4'}, forcedVertical: 'alojamientos').servicioNombre, 'Reserva de Alojamiento');
  });

  test('el concepto de la factura nunca supera los 200 caracteres del DTO', () async {
    Map<String, dynamic>? enviado;
    ApiClient.configureAuth(client: MockClient((req) async {
      enviado = jsonDecode(req.body) as Map<String, dynamic>;
      return http.Response('{}', 200, headers: {'content-type': 'application/json'});
    }));
    addTearDown(ApiClient.resetConfig);
    final largo = Reserva.fromJson({
      'reservation_id': 'b5',
      'nombre_alojamiento': 'H' * 180,
      'tipo_habitacion': {'nombre': 'Suite ' * 10},
      'huespedes': 2,
    }, forcedVertical: 'alojamientos');
    expect(largo.itemNombre.length, greaterThan(200));
    await BookingServices.enviarFacturaPorCorreo(pnr: 'BKG-1', concepto: largo.itemNombre);
    expect((enviado!['concepto'] as String).length, 200);
    await BookingServices.enviarFacturaPorCorreo(pnr: 'BKG-1', concepto: 'Corto');
    expect(enviado!['concepto'], 'Corto');
  });
}
