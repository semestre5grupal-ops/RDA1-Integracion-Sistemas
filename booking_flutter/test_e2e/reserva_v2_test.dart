// Compra real ida y vuelta en CADA aerolínea socia con el cuerpo del contrato v2
// (el mismo que arma vuelo_detail_screen.dart con cuerpoReservaVueloV2) y asiento
// en cada tramo. Cobro simulado; todo se cancela al final.
//
//   flutter test test_e2e/reserva_v2_test.dart \
//     --dart-define=API_URL=https://booking-core-api.azurewebsites.net/api/v1
// ignore_for_file: invalid_use_of_visible_for_testing_member, avoid_print

import 'dart:convert';
import 'dart:io';

import 'package:booking_flutter/models/vuelo.dart';
import 'package:booking_flutter/services/api_client.dart';
import 'package:booking_flutter/services/booking_services.dart';
import 'package:booking_flutter/utils/mapa_asientos.dart';
import 'package:booking_flutter/utils/reserva_vuelo_v2.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

const _email = 'prueba.app.movil@example.com';
const _sub = '5e2e0a11-7b2c-4d3e-9f10-a1b2c3d4e5f6';

String _tokenPrueba() {
  String b64(Object o) => base64Url.encode(utf8.encode(jsonEncode(o))).replaceAll('=', '');
  final exp = DateTime.now().add(const Duration(hours: 2)).millisecondsSinceEpoch ~/ 1000;
  return '${b64({'alg': 'HS256', 'typ': 'JWT'})}.${b64({'sub': _sub, 'email': _email, 'role': 'authenticated', 'exp': exp})}.x';
}

String _fecha(int dias) => DateFormat('yyyy-MM-dd').format(DateTime.now().add(Duration(days: dias)));
String _corto(Object? e) {
  final s = (e is ApiException ? '${e.statusCode} ${e.userMessage}' : e.toString()).replaceAll('\n', ' ');
  return s.length > 260 ? '${s.substring(0, 260)}…' : s;
}

final _res = <String>[];
void _caso(String socio, String paso, bool ok, [String d = '']) {
  final l = '${ok ? 'PASA ' : 'FALLA'}  ${socio.padRight(24)} $paso${d.isEmpty ? '' : '  · $d'}';
  _res.add(l);
  print(l);
}

void main() {
  final token = _tokenPrueba();
  setUpAll(() {
    SharedPreferences.setMockInitialValues({});
    HttpOverrides.global = null;
  });
  tearDownAll(() => print('\n===== RESUMEN =====\n${_res.join('\n')}\nPasan ${_res.where((l) => l.startsWith('PASA')).length} de ${_res.length}'));

  const modo = String.fromEnvironment('MODO', defaultValue: 'ida_vuelta_asiento');
  const soloSocios = String.fromEnvironment('SOCIOS');
  final conRegreso = modo.startsWith('ida_vuelta');
  final conAsiento = modo.endsWith('_asiento');

  test('Compra $modo en cada socia', () async {
    final porSocio = <String, Vuelo>{};
    for (final dias in [10, 17, 24]) {
      final r = await BookingServices.searchVuelos(
        itineraries: [
          {'origin': 'UIO', 'destination': 'GYE', 'departureDate': _fecha(dias)},
          if (conRegreso) {'origin': 'GYE', 'destination': 'UIO', 'departureDate': _fecha(dias + 3)},
        ],
        passengers: {'adults': 1, 'children': 0, 'infants': 0},
      );
      for (final o in r.offers) {
        final socio = o.offerId.split('~').first;
        if (soloSocios.isNotEmpty && !soloSocios.split(',').contains(socio)) continue;
        if (o.itineraries.length >= (conRegreso ? 2 : 1)) porSocio.putIfAbsent(socio, () => o);
      }
      if (porSocio.length >= 5) break;
    }
    print('Socios con ida y vuelta: ${porSocio.keys.join(', ')}');

    for (final e in porSocio.entries) {
      final socio = e.key;
      final oferta = e.value;
      Map<String, dynamic> hold;
      try {
        hold = await BookingServices.crearHoldVuelo(
          offerId: oferta.offerId,
          itinerarySelections: [
            for (final it in oferta.itineraries)
              {'itineraryId': it.itineraryId, 'cabinClass': it.pricingOptions.first.cabinClass, 'fareBrand': it.pricingOptions.first.fareBrand},
          ],
          passengersBreakdown: {'adults': 1, 'youths': 0, 'children': 0, 'infants': 0},
          idempotencyKey: const Uuid().v4(),
          token: token,
        );
        _caso(socio, 'hold ida y vuelta', hold['holdId'] != null);
      } catch (err) {
        _caso(socio, 'hold ida y vuelta', false, _corto(err));
        continue;
      }

      // Un asiento libre en cada tramo, como la pantalla (chips Ida / Regreso).
      final porTramo = <String, List<String>>{};
      for (final it in conAsiento ? oferta.itineraries : const <VueloItinerary>[]) {
        for (final seg in it.segments) {
          try {
            final crudo = await BookingServices.obtenerMapaAsientos(oferta.offerId, seg.segmentId, holdId: '${hold['holdId']}', token: token);
            final mapa = leerMapaAsientos(crudo, cabinClass: it.pricingOptions.first.cabinClass);
            final libres = [
              for (final f in mapa.filas)
                for (final x in f.asientos)
                  if (x.libre) x.numero
            ];
            if (libres.isNotEmpty) porTramo[seg.segmentId] = [libres[libres.length ~/ 2]];
          } catch (_) {}
        }
      }
      final tramos = oferta.itineraries.expand((i) => i.segments).length;
      if (conAsiento)
        _caso(socio, 'mapa por tramo', porTramo.isNotEmpty, '${porTramo.length}/$tramos tramos con asiento: ${porTramo.values.expand((x) => x).join(', ')}');
      if (porTramo.isNotEmpty) {
        try {
          final lock = await BookingServices.bloquearAsientos(
            oferta.offerId,
            '${hold['holdId']}',
            [
              for (final t in porTramo.entries)
                for (final n in t.value) {'segmentId': t.key, 'seatNumber': n}
            ],
            expiresAt: hold['expiresAt']?.toString(),
            token: token,
          );
          final nuevo = lock?['holdId']?.toString();
          if (nuevo != null && nuevo.isNotEmpty) hold['holdId'] = nuevo;
          _caso(socio, 'bloqueo de asientos de ida y regreso', true);
        } catch (err) {
          _caso(socio, 'bloqueo de asientos de ida y regreso', false, _corto(err));
        }
      }

      final cuerpo = cuerpoReservaVueloV2(
        holdId: '${hold['holdId']}',
        asientosPorTramo: porTramo,
        email: _email,
        telefono: '0991234567',
        pasajeros: const [
          PasajeroVuelo(
            tipo: 'ADULT',
            nombres: 'Prueba',
            apellidos: 'AppMovil',
            tipoDocumento: 'CEDULA',
            numeroDocumento: '1712345675',
            nacionalidad: 'EC',
            fechaNacimiento: '1995-05-10',
            genero: 'F',
          ),
        ],
      );
      String bookingId = '';
      try {
        final compra = await BookingServices.crearReservaVuelo(cuerpo, const Uuid().v4(), token: token);
        bookingId = '${compra['bookingId'] ?? ''}';
        _caso(socio, 'compra con cuerpo v2', bookingId.isNotEmpty, 'PNR ${compra['pnr']}');
      } catch (err) {
        _caso(socio, 'compra con cuerpo v2', false, _corto(err));
        try {
          await BookingServices.liberarHoldVuelo('${hold['holdId']}', token: token);
        } catch (_) {}
        continue;
      }

      try {
        final t = await BookingServices.listarTicketsVuelo(bookingId, token: token);
        final det = await BookingServices.getVueloBookingDetalle(bookingId, token: token);
        final txt = jsonEncode([t, det]);
        final vistos = porTramo.values.expand((x) => x).where((n) => txt.contains(n)).length;
        _caso(socio, 'reserva con los asientos de cada tramo', vistos == porTramo.length, '$vistos de ${porTramo.length} asientos en la reserva');
      } catch (err) {
        _caso(socio, 'reserva con los asientos de cada tramo', false, _corto(err));
      }

      try {
        final q = await BookingServices.cotizarCancelacionVuelo(bookingId, token: token);
        await BookingServices.cancelarReservaVuelo(bookingId, quoteId: '${q['quoteId']}', idempotencyKey: const Uuid().v4(), token: token);
        final det = await BookingServices.getVueloBookingDetalle(bookingId, token: token);
        final estado = '${det?['status'] ?? det?['estado'] ?? ''}'.toUpperCase();
        _caso(socio, 'cancelación confirmada', estado.contains('CANCEL'), estado);
      } catch (err) {
        _caso(socio, 'cancelación confirmada', false, _corto(err));
      }
    }
  }, timeout: const Timeout(Duration(minutes: 15)));
}
