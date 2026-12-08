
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

  test('la factura envía el mismo concepto que main, aunque la pantalla muestre el título del hotel', () {
    final r = Reserva.fromJson({
      'reservation_id': 'b5',
      'nombre_alojamiento': 'Hotel Andino',
      'tipo_habitacion': {'nombre': 'Suite'},
      'huespedes': 2,
    }, forcedVertical: 'alojamientos');
    expect(r.itemNombre, 'Hotel Andino · Suite (2 personas)');
    expect(r.conceptoFactura, 'Reserva de Alojamiento'); // lo mismo que enviaba main
    expect(r.copyWithEstado('CANCELLED').conceptoFactura, 'Reserva de Alojamiento');
    final conServicio = Reserva.fromJson({'reservation_id': 'b6', 'servicio_nombre': 'Hab. 12', 'nombre_alojamiento': 'Hotel'}, forcedVertical: 'alojamientos');
    expect(conServicio.itemNombre, 'Hab. 12');
    expect(conServicio.conceptoFactura, 'Hab. 12');
  });

  test('las demás verticales no cambian: ni nombre ni concepto', () {
    final vuelo = Reserva.fromJson({
      'reservation_id': 'v1',
      'servicio_nombre': 'X' * 250,
      'nombre_alojamiento': 'No debe usarse',
      'photo_url': 'https://no.debe/usarse.jpg',
    }, forcedVertical: 'vuelos');
    expect(vuelo.itemNombre, 'X' * 250);
    expect(vuelo.conceptoFactura, 'X' * 250);
    expect(vuelo.imagenUrl, isNull);
    final auto = Reserva.fromJson({'reservation_id': 'a1', 'nombre_alojamiento': 'Hotel'}, forcedVertical: 'autos');
    expect(auto.itemNombre, isNot(contains('Hotel')));
  });

  test('una reserva de socio CANCELADO se trata como cancelada (sin botón de cancelar)', () {
    final r = Reserva.fromJson({
      'reservation_id': 's1',
      'codigo_reserva': 'BKG-796552',
      'status': 'CANCELADO',
      'checkin': '2099-12-10',
      'nombre_alojamiento': 'Movil Prueba Sam',
    }, forcedVertical: 'alojamientos');
    expect(r.esCancelada, isTrue);
    expect(r.cancelable, isFalse);
    expect(r.estadoDisplay, 'Cancelada');
    final reservada = Reserva.fromJson({'reservation_id': 's2', 'status': 'RESERVADO', 'checkin': '2099-12-10'}, forcedVertical: 'alojamientos');
    expect(reservada.esCancelada, isFalse);
    expect(reservada.cancelable, isTrue);
    // Otras verticales: igual que antes.
    expect(Reserva.fromJson({'id': 'v', 'status': 'CANCELADO'}, forcedVertical: 'vuelos').esCancelada, isFalse);
  });

  test('alojamiento: checkin_at cuenta como check-in y CHECKED_OUT no es cancelable', () {
    final conCheckin = Reserva.fromJson({'reservation_id': 'c1', 'status': 'RESERVADO', 'checkin': '2099-12-10', 'checkin_at': '2026-12-08T10:00:00Z'}, forcedVertical: 'alojamientos');
    expect(conCheckin.esAsistido, isTrue);
    expect(conCheckin.cancelable, isFalse);
    final checkout = Reserva.fromJson({'reservation_id': 'c2', 'status': 'CHECKED_OUT', 'checkin': '2099-12-10'}, forcedVertical: 'alojamientos');
    expect(checkout.estadoDisplay, 'Check-out completado');
    expect(checkout.cancelable, isFalse);
    // Otras verticales, igual que antes.
    final vuelo = Reserva.fromJson({'id': 'v', 'status': 'CONFIRMED', 'checkin_at': 'x'}, forcedVertical: 'vuelos');
    expect(vuelo.estado, 'CONFIRMED');
  });

  test('cancelar un alojamiento usa el id de la reserva (como la web), no el código BKG', () async {
    final rutas = <String>[];
    ApiClient.configureAuth(client: MockClient((req) async {
      rutas.add(req.url.path);
      return http.Response('{}', 200, headers: {'content-type': 'application/json'});
    }));
    addTearDown(ApiClient.resetConfig);
    await BookingServices.cancelarReserva('7f0c2b1e-0000-4000-8000-000000000001', 'alojamientos', pnr: 'BKG-123456', token: 't');
    expect(rutas.single, endsWith('/alojamientos/reservations/7f0c2b1e-0000-4000-8000-000000000001/cancel'));
  });
}
