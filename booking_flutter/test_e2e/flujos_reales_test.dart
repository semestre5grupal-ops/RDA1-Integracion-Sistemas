// Pruebas de punta a punta con el MISMO código de servicios que usa la app
// (BookingServices / ApiClient), contra el backend real y los socios reales.
//
//   flutter test test_e2e/flujos_reales_test.dart \
//     --dart-define=API_URL=https://booking-core-api.azurewebsites.net/api/v1
//
// No corre con `flutter test` normal (está fuera de test/). Crea reservas de prueba
// con el correo prueba.app.movil@example.com (el monitoreo de admin ignora example.com)
// y las cancela todas al final. Los cobros son simulados por Booking.
// ignore_for_file: invalid_use_of_visible_for_testing_member

import 'dart:convert';
import 'dart:io';

import 'package:booking_flutter/models/reserva.dart';
import 'package:booking_flutter/models/vuelo.dart';
import 'package:booking_flutter/services/booking_services.dart';
import 'package:booking_flutter/utils/mapa_asientos.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

const _email = 'prueba.app.movil@example.com';
const _sub = '5e2e0a11-7b2c-4d3e-9f10-a1b2c3d4e5f6';

/// El backend de vuelos hoy lee el `sub` del token SIN verificar la firma (hallazgo de
/// seguridad aparte). Se usa un token de prueba igual que el script oficial de vuelos.
String _tokenPrueba() {
  String b64(Object o) => base64Url.encode(utf8.encode(jsonEncode(o))).replaceAll('=', '');
  final exp = DateTime.now().add(const Duration(hours: 2)).millisecondsSinceEpoch ~/ 1000;
  return '${b64({'alg': 'HS256', 'typ': 'JWT'})}.${b64({'sub': _sub, 'email': _email, 'role': 'authenticated', 'exp': exp})}.x';
}

final _res = <String>[];
final _pendientesDeCancelar = <(String id, String vertical, String? pnr)>[];
void _caso(String id, String nombre, bool ok, [String detalle = '']) {
  final l = '${ok ? 'PASA ' : 'FALLA'}  ${id.padRight(5)} $nombre${detalle.isEmpty ? '' : '  · $detalle'}';
  _res.add(l);
  // ignore: avoid_print
  print(l);
}

String _corto(Object? e, [int n = 220]) {
  final s = e.toString().replaceAll('\n', ' ');
  return s.length > n ? '${s.substring(0, n)}…' : s;
}

String _fecha(int dias) => DateFormat('yyyy-MM-dd').format(DateTime.now().add(Duration(days: dias)));

Future<Reserva?> _enMisReservas(String token, bool Function(Reserva) cumple) async {
  final lista = await BookingServices.getMisReservas(token: token, email: _email);
  for (final r in lista) {
    if (cumple(r)) return r;
  }
  return null;
}

void main() {
  final token = _tokenPrueba();

  setUpAll(() {
    SharedPreferences.setMockInitialValues({});
    HttpOverrides.global = null; // red real
  });

  tearDownAll(() async {
    // Limpieza: todo lo que siga activo se cancela por la vía correcta.
    for (final (id, vertical, pnr) in _pendientesDeCancelar) {
      try {
        if (vertical == 'vuelos') {
          final q = await BookingServices.cotizarCancelacionVuelo(id, token: token);
          await BookingServices.cancelarReservaVuelo(id, quoteId: '${q['quoteId']}', idempotencyKey: const Uuid().v4(), token: token);
        } else {
          await BookingServices.cancelarReserva(id, vertical, pnr: pnr, token: token, reason: 'Limpieza prueba automática');
        }
      } catch (_) {}
    }
    // ignore: avoid_print
    print('\n===== RESUMEN =====\n${_res.join('\n')}\nPasan ${_res.where((l) => l.startsWith('PASA')).length} de ${_res.length}');
  });

  test('Vuelos: buscar, bloquear, comprar, check-in, pase, cancelar', () async {
    Vuelo? oferta;
    for (final dias in [14, 21, 30]) {
      try {
        final r = await BookingServices.searchVuelos(
          itineraries: [
            {'origin': 'UIO', 'destination': 'GYE', 'departureDate': _fecha(dias)},
          ],
          passengers: {'adults': 1, 'children': 0, 'infants': 0},
        );
        if (r.offers.isNotEmpty) {
          oferta = r.offers.first;
          _caso('V01', 'Búsqueda UIO→GYE', true, '${r.offers.length} ofertas, ${_fecha(dias)}');
          break;
        }
      } catch (e) {
        _caso('V01', 'Búsqueda UIO→GYE', false, _corto(e));
        return;
      }
    }
    if (oferta == null) return _caso('V01', 'Búsqueda UIO→GYE', false, 'sin ofertas');

    final it = oferta.itineraries.first;
    final op = it.pricingOptions.first;
    Map<String, dynamic> hold;
    try {
      hold = await BookingServices.crearHoldVuelo(
        offerId: oferta.offerId,
        itinerarySelections: [
          {'itineraryId': it.itineraryId, 'cabinClass': op.cabinClass, 'fareBrand': op.fareBrand},
        ],
        idempotencyKey: const Uuid().v4(),
        token: token,
      );
      _caso('V02', 'Bloqueo de cupo (hold)', hold['holdId'] != null, '${oferta.airlineName} · ${hold['holdId']}');
    } catch (e) {
      return _caso('V02', 'Bloqueo de cupo (hold)', false, _corto(e));
    }

    // Asiento: igual que la pantalla (mapa → elegir libre → bloquear → usar el hold que devuelva).
    final seg = it.segments.first;
    String? asiento;
    try {
      final crudo = await BookingServices.obtenerMapaAsientos(oferta.offerId, seg.segmentId, holdId: '${hold['holdId']}');
      final mapa = leerMapaAsientos(crudo, cabinClass: op.cabinClass);
      final libres = [for (final f in mapa.filas) for (final x in f.asientos) if (x.libre) x.numero];
      _caso('V02b', 'Mapa de asientos legible por la app', libres.isNotEmpty, '${mapa.filas.length} filas · ${libres.length} libres');
      if (libres.isNotEmpty) {
        asiento = libres[libres.length ~/ 2];
        final lock = await BookingServices.bloquearAsientos(oferta.offerId, '${hold['holdId']}', [
          {'segmentId': seg.segmentId, 'seatNumber': asiento},
        ], expiresAt: hold['expiresAt']?.toString());
        final nuevo = lock?['holdId']?.toString();
        if (nuevo != null && nuevo.isNotEmpty) hold['holdId'] = nuevo;
        _caso('V02c', 'Bloqueo del asiento elegido', true, '$asiento${nuevo != null ? ' · hold nuevo' : ''}');
      }
    } catch (e) {
      _caso('V02c', 'Bloqueo del asiento elegido', false, _corto(e));
      asiento = null;
    }

    // Mismo cuerpo que arma vuelo_detail_screen.dart al pagar.
    final payload = <String, dynamic>{
      'holdId': hold['holdId'],
      'offerId': oferta.offerId,
      'passengers': [
        {
          'type': 'ADULT',
          'firstName': 'Prueba',
          'lastName': 'AppMovil',
          'documentType': 'NATIONAL_ID',
          'documentNumber': '1712345675',
          'birthDate': '1995-05-10',
          if (asiento != null)
            'assignedSeats': [
              {'segmentId': seg.segmentId, 'seatNumber': asiento},
            ],
        },
      ],
      'contact': {'email': _email, 'phone': '+593991234567'},
      'payment': {'method': 'CARD', 'currency': oferta.currency, 'amount': double.parse(oferta.totalPrice.toStringAsFixed(2))},
    };
    Map<String, dynamic> compra;
    try {
      compra = await BookingServices.crearReservaVuelo(payload, const Uuid().v4(), token: token);
    } catch (e) {
      _caso('V03', 'Compra con los datos que envía la app', false, _corto(e));
      try {
        await BookingServices.liberarHoldVuelo('${hold['holdId']}');
      } catch (_) {}
      return;
    }
    final bookingId = '${compra['bookingId'] ?? compra['id'] ?? ''}';
    final pnr = '${compra['pnr'] ?? compra['airlinePnr'] ?? ''}';
    _caso('V03', 'Compra con los datos que envía la app', bookingId.isNotEmpty, 'PNR $pnr · ${compra['status']}');
    if (bookingId.isEmpty) return;
    _pendientesDeCancelar.add((bookingId, 'vuelos', pnr));

    final enLista = await _enMisReservas(token, (r) => r.id == bookingId || (pnr.isNotEmpty && r.pnr == pnr));
    _caso('V04', 'Aparece en Mis reservas', enLista != null, enLista == null ? '' : 'estado ${enLista.estado}');

    try {
      final det = await BookingServices.getVueloBookingDetalle(bookingId, token: token);
      _caso('V05', 'Detalle de la reserva', det != null, 'estado ${det?['status']}');
    } catch (e) {
      _caso('V05', 'Detalle de la reserva', false, _corto(e));
    }

    try {
      final t = await BookingServices.listarTicketsVuelo(bookingId, token: token);
      _caso('V06', 'Boletos emitidos', t.isNotEmpty, '${t.length} boleto(s)');
    } catch (e) {
      _caso('V06', 'Boletos emitidos', false, _corto(e));
    }

    try {
      final ci = await BookingServices.checkinVuelo(bookingId, token: token);
      _caso('V07', 'Check-in', true, 'estado ${ci['status'] ?? ci['bookingStatus'] ?? '—'}');
    } catch (e) {
      _caso('V07', 'Check-in', false, _corto(e));
    }

    try {
      final pases = await BookingServices.listarPasesAbordar(bookingId, token: token);
      final p = pases.isEmpty ? null : pases.first;
      if (asiento != null && p != null) _caso('V08b', 'El pase lleva el asiento elegido', '${p['seat']}' == asiento, 'elegido $asiento · pase ${p['seat']}');
      _caso('V08', 'Pase de abordar', pases.isNotEmpty,
          p == null ? 'sin pases' : 'asiento ${p['seat'] ?? '—'} · puerta ${p['gate'] ?? '—'} · código ${p['barcode'] != null ? 'sí' : 'no'}');
    } catch (e) {
      _caso('V08', 'Pase de abordar', false, _corto(e));
    }

    try {
      final est = await BookingServices.consultarEstadoVuelo(seg.flightNumber, seg.departureAt.substring(0, 10));
      _caso('V09', 'Estado del vuelo', est != null, '${est?['status'] ?? est?['flightStatus'] ?? '—'}');
    } catch (e) {
      _caso('V09', 'Estado del vuelo', false, _corto(e));
    }

    // Cancelar como lo hace el botón "Cancelar" de Mis reservas.
    final ok = await BookingServices.cancelarReserva(bookingId, 'vuelos', pnr: pnr, token: token, reason: 'Prueba automática app');
    await Future<void>.delayed(const Duration(seconds: 3));
    final det2 = await BookingServices.getVueloBookingDetalle(bookingId, token: token);
    final cancelada = '${det2?['status']}'.toUpperCase().contains('CANCEL');
    _caso('V10', 'Cancelar desde Mis reservas', cancelada, 'la app dijo ${ok ? 'cancelada' : 'error'}; servidor: ${det2?['status']}');
    if (cancelada) {
      _pendientesDeCancelar.removeWhere((x) => x.$1 == bookingId);
      return;
    }

    // Vía de post-venta (modal de la reserva): cotizar + cancelar.
    try {
      final q = await BookingServices.cotizarCancelacionVuelo(bookingId, token: token);
      final c = await BookingServices.cancelarReservaVuelo(bookingId, quoteId: '${q['quoteId']}', idempotencyKey: const Uuid().v4(), token: token);
      final det3 = await BookingServices.getVueloBookingDetalle(bookingId, token: token);
      final okC = '${det3?['status']}'.toUpperCase().contains('CANCEL');
      _caso('V11', 'Cancelar desde post-venta (cotización)', okC, 'reembolso ${q['refundAmount'] ?? q['refund']?['amount'] ?? '—'} · ${c['status'] ?? det3?['status']}');
      if (okC) _pendientesDeCancelar.removeWhere((x) => x.$1 == bookingId);
    } catch (e) {
      _caso('V11', 'Cancelar desde post-venta (cotización)', false, _corto(e));
    }
  }, timeout: const Timeout(Duration(minutes: 8)));

  test('Alojamientos: buscar, disponibilidad, reservar, cancelar', () async {
    final checkin = _fecha(20), checkout = _fecha(22);
    final lista = await BookingServices.searchAlojamientos(destino: 'Quito', checkin: checkin, checkout: checkout);
    _caso('A01', 'Búsqueda Quito', lista.isNotEmpty, '${lista.length} alojamientos');
    if (lista.isEmpty) return;

    for (final prop in lista.take(4)) {
      try {
        final disp = await BookingServices.consultarDisponibilidadAlojamiento(
            id: prop.id, checkin: checkin, checkout: checkout, adultos: 2, habitaciones: 1);
        if (disp.availableRooms <= 0) continue;
        _caso('A02', 'Disponibilidad', true, '${prop.nombre}: ${disp.availableRooms} hab.');
        final payload = <String, dynamic>{
          'checkin': checkin,
          'checkout': checkout,
          'habitaciones_count': 1,
          'nights': 2,
          'customer_name': 'Prueba AppMovil',
          'customer_email': _email,
          'adultos': 2,
          'ninos': 0,
          if (disp.products.isNotEmpty) 'tipo_habitacion_id': disp.products.first.productId,
          'phone': '+593 991234567',
          'documento_tipo': 'CEDULA',
          'documento_numero': '1712345675',
        };
        final r = await BookingServices.reservarAlojamiento(prop.id, payload, const Uuid().v4(), token: token);
        final data = r['data'] is Map ? Map<String, dynamic>.from(r['data']) : r;
        final id = '${data['reservation_id'] ?? data['id'] ?? data['codigo'] ?? data['booking_code'] ?? ''}';
        final pnr = '${data['codigo_reserva'] ?? data['booking_code'] ?? data['pnr'] ?? data['codigo'] ?? ''}';
        _caso('A03', 'Reservar', id.isNotEmpty || pnr.isNotEmpty, 'id $id · código $pnr');
        if (id.isEmpty && pnr.isEmpty) return;
        _pendientesDeCancelar.add((id.isNotEmpty ? id : pnr, 'alojamientos', pnr.isEmpty ? null : pnr));

        final enLista = await _enMisReservas(token, (x) => x.id == id || (pnr.isNotEmpty && (x.pnr == pnr || x.id == pnr)));
        _caso('A04', 'Aparece en Mis reservas', enLista != null, enLista == null ? '' : 'estado ${enLista.estado}');

        await BookingServices.cancelarReserva(enLista?.id ?? id, 'alojamientos', pnr: enLista?.pnr ?? pnr, token: token, reason: 'Prueba automática app');
        await Future<void>.delayed(const Duration(seconds: 3));
        SharedPreferences.setMockInitialValues({}); // ver el estado del servidor, no la marca local
        final despues = await _enMisReservas(token, (x) => x.id == (enLista?.id ?? id) || (pnr.isNotEmpty && x.pnr == pnr));
        final cancelada = despues != null && despues.estado.toUpperCase().startsWith('CANCEL');
        _caso('A05', 'Cancelar desde Mis reservas', cancelada, 'servidor: ${despues?.estado ?? 'no aparece'}');
        if (cancelada) _pendientesDeCancelar.removeWhere((x) => x.$1 == (id.isNotEmpty ? id : pnr));
        return;
      } catch (e) {
        _caso('A03', 'Reservar ${prop.nombre}', false, _corto(e));
        return;
      }
    }
    _caso('A02', 'Disponibilidad', false, 'ninguno de los 4 primeros tiene cupo');
  }, timeout: const Timeout(Duration(minutes: 6)));

  test('Autos: buscar, reservar, check-in, cancelar', () async {
    final pick = _fecha(25), drop = _fecha(28);
    final r = await BookingServices.searchAutos(pickupLocation: 'Quito', pickupDate: pick, dropoffDate: drop, pickupTime: '10:00', dropoffTime: '10:00');
    _caso('C01', 'Búsqueda Quito', r.autos.isNotEmpty, '${r.autos.length} autos');
    if (r.autos.isEmpty) return;
    final a = r.autos.first;
    final payload = <String, dynamic>{
      'vehicle_id': a.id,
      'auto_id': a.id,
      'pickup_location': 'Quito',
      'dropoff_location': 'Quito',
      'pickup_date': pick,
      'dropoff_date': drop,
      'fecha_recogida': pick,
      'fecha_devolucion': drop,
      'hora_recogida': '10:00',
      'hora_devolucion': '10:00',
      'dias': 3,
      'tipo_cobertura': 'BASICA',
      'cobertura': 'BASICA',
      'conductor': {'nombre': 'Prueba AppMovil', 'email': _email, 'telefono': '0991234567', 'licencia': '1712345675', 'edad': 30},
      'driver': {'age': 30, 'email': _email},
      'booker': {'country': 'EC', 'name': 'Prueba AppMovil', 'email': _email},
      'vehiculo': {'marca': a.marca, 'modelo': a.modelo, 'categoria': a.categoria, 'transmision': a.transmision},
      'payment_method': 'TARJETA',
      'metodo_pago': 'TARJETA',
    };
    Map<String, dynamic> res;
    try {
      res = await BookingServices.reservarAuto(payload, const Uuid().v4(), token: token);
    } catch (e) {
      return _caso('C02', 'Reservar ${a.marca} ${a.modelo}', false, _corto(e));
    }
    final data = res['data'] is Map ? Map<String, dynamic>.from(res['data']) : res;
    final id = '${data['order_id'] ?? data['orderId'] ?? data['id'] ?? data['reserva_id'] ?? ''}';
    final pnr = '${data['codigo_reserva'] ?? data['pnr'] ?? data['booking_code'] ?? data['codigo'] ?? ''}';
    _caso('C02', 'Reservar ${a.marca} ${a.modelo}', id.isNotEmpty || pnr.isNotEmpty, 'id $id · código $pnr');
    if (id.isEmpty && pnr.isEmpty) return;
    _pendientesDeCancelar.add((id.isNotEmpty ? id : pnr, 'autos', pnr.isEmpty ? null : pnr));

    final enLista = await _enMisReservas(token, (x) => x.id == id || (pnr.isNotEmpty && (x.pnr == pnr || x.id == pnr)));
    _caso('C03', 'Aparece en Mis reservas', enLista != null, enLista == null ? '' : 'estado ${enLista.estado}');

    try {
      await BookingServices.checkinAuto(pnr.isNotEmpty ? pnr : id, documentoIdentidad: '1712345675', numeroLicencia: '1712345675', token: token);
      _caso('C04', 'Check-in digital', true);
    } catch (e) {
      _caso('C04', 'Check-in digital', false, _corto(e));
    }

    await BookingServices.cancelarReserva(enLista?.id ?? id, 'autos', pnr: enLista?.pnr ?? pnr, token: token, reason: 'Prueba automática app');
    await Future<void>.delayed(const Duration(seconds: 3));
    SharedPreferences.setMockInitialValues({});
    final despues = await _enMisReservas(token, (x) => x.id == (enLista?.id ?? id) || (pnr.isNotEmpty && x.pnr == pnr));
    final cancelada = despues != null && despues.estado.toUpperCase().startsWith('CANCEL');
    _caso('C05', 'Cancelar desde Mis reservas', cancelada, 'servidor: ${despues?.estado ?? 'no aparece'}');
    if (cancelada) _pendientesDeCancelar.removeWhere((x) => x.$1 == (id.isNotEmpty ? id : pnr));
  }, timeout: const Timeout(Duration(minutes: 6)));

  test('Atracciones: listar, turnos, reservar, cancelar', () async {
    final lista = await BookingServices.getAtracciones(limit: 30);
    _caso('T01', 'Listado de atracciones', lista.isNotEmpty, '${lista.length} atracciones');
    if (lista.isEmpty) return;
    for (final a in lista.take(6)) {
      for (final dias in [7, 10, 14]) {
        final fecha = _fecha(dias);
        final turnos = (await BookingServices.getDisponibilidadAtraccion(a.id, fecha)).where((s) => s.cuposDisponibles >= 1).toList();
        if (turnos.isEmpty) continue;
        _caso('T02', 'Turnos disponibles', true, '${a.nombre} · $fecha · ${turnos.length} turno(s)');
        final payload = <String, dynamic>{
          'atraccion_id': a.id,
          'atraccionId': a.id,
          'slot_id': turnos.first.slotId,
          'date': fecha,
          'fecha': fecha,
          'time': turnos.first.horaInicio,
          'hora': turnos.first.horaInicio,
          'ticket_count': 1,
          'adult_count': 1,
          'child_count': 0,
          'senior_count': 0,
          'infant_count': 0,
          'customer_name': 'Prueba AppMovil',
          'customer_email': _email,
          'customer_phone': '0991234567',
          'document_id': '1712345675',
          'customer': {'full_name': 'Prueba AppMovil', 'nombre': 'Prueba AppMovil', 'email': _email, 'phone': '0991234567', 'telefono': '0991234567', 'document_id': '1712345675'},
          'payment_method': 'CREDIT_CARD',
          'metodo_pago': 'TARJETA',
          'proveedor_codigo': a.proveedorCodigo,
        };
        Map<String, dynamic> res;
        try {
          res = await BookingServices.reservarAtraccion(a.id, payload, const Uuid().v4(), token: token);
        } catch (e) {
          return _caso('T03', 'Reservar ${a.nombre}', false, _corto(e));
        }
        final data = res['data'] is Map ? Map<String, dynamic>.from(res['data']) : res;
        final id = '${data['reservation_id'] ?? data['reservationId'] ?? data['id'] ?? ''}';
        final pnr = '${data['codigo_reserva'] ?? data['booking_code'] ?? data['codigo'] ?? data['pnr'] ?? ''}';
        _caso('T03', 'Reservar ${a.nombre}', id.isNotEmpty || pnr.isNotEmpty, 'id $id · código $pnr');
        if (id.isEmpty && pnr.isEmpty) return;
        _pendientesDeCancelar.add((id.isNotEmpty ? id : pnr, 'atracciones', pnr.isEmpty ? null : pnr));

        final enLista = await _enMisReservas(token, (x) => x.id == id || (pnr.isNotEmpty && (x.pnr == pnr || x.id == pnr)));
        _caso('T04', 'Aparece en Mis reservas', enLista != null, enLista == null ? '' : 'estado ${enLista.estado}');

        await BookingServices.cancelarReserva(enLista?.id ?? id, 'atracciones', pnr: enLista?.pnr ?? pnr, token: token, reason: 'Prueba automática app');
        await Future<void>.delayed(const Duration(seconds: 3));
        SharedPreferences.setMockInitialValues({});
        final despues = await _enMisReservas(token, (x) => x.id == (enLista?.id ?? id) || (pnr.isNotEmpty && x.pnr == pnr));
        final cancelada = despues != null && despues.estado.toUpperCase().startsWith('CANCEL');
        _caso('T05', 'Cancelar desde Mis reservas', cancelada, 'servidor: ${despues?.estado ?? 'no aparece'}');
        if (cancelada) _pendientesDeCancelar.removeWhere((x) => x.$1 == (id.isNotEmpty ? id : pnr));
        return;
      }
    }
    _caso('T02', 'Turnos disponibles', false, 'sin turnos en 6 atracciones × 3 fechas');
  }, timeout: const Timeout(Duration(minutes: 6)));
}
