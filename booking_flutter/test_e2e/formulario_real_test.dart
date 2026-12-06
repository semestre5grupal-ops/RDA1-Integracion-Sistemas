// Compra real desde el FORMULARIO de la app: se llenan las tarjetas de pasajero como
// lo haría una persona (escribir, tocar chips, elegir fechas en el calendario) y el
// cuerpo que sale de ahí se envía a cada aerolínea socia. Cobro simulado; se cancela todo.
//
//   flutter test test_e2e/formulario_real_test.dart \
//     --dart-define=API_URL=https://booking-core-api.azurewebsites.net/api/v1
// ignore_for_file: invalid_use_of_visible_for_testing_member, avoid_print

import 'dart:convert';
import 'dart:io';

import 'package:booking_flutter/models/vuelo.dart';
import 'package:booking_flutter/services/api_client.dart';
import 'package:booking_flutter/services/booking_services.dart';
import 'package:booking_flutter/utils/mapa_asientos.dart';
import 'package:booking_flutter/utils/reserva_vuelo_v2.dart';
import 'package:booking_flutter/widgets/formulario_pasajero_vuelo.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

const _email = 'prueba.app.movil@example.com';
const _sub = '5e2e0a11-7b2c-4d3e-9f10-a1b2c3d4e5f6';

String _token() {
  String b64(Object o) => base64Url.encode(utf8.encode(jsonEncode(o))).replaceAll('=', '');
  final exp = DateTime.now().add(const Duration(hours: 2)).millisecondsSinceEpoch ~/ 1000;
  return '${b64({'alg': 'HS256', 'typ': 'JWT'})}.${b64({'sub': _sub, 'email': _email, 'role': 'authenticated', 'exp': exp})}.x';
}

String _fecha(int d) => DateFormat('yyyy-MM-dd').format(DateTime.now().add(Duration(days: d)));
String _corto(Object? e) {
  final s = (e is ApiException ? '${e.statusCode} ${e.title} ${e.detail} ${e.invalidParams.map((p) => '${p.name}: ${p.reason}').join('; ')}' : '$e')
      .replaceAll('\n', ' ');
  return s.length > 300 ? '${s.substring(0, 300)}…' : s;
}

final _res = <String>[];
void _caso(String quien, String paso, bool ok, [String d = '']) {
  final l = '${ok ? 'PASA ' : 'FALLA'}  ${quien.padRight(34)} $paso${d.isEmpty ? '' : '  · $d'}';
  _res.add(l);
  print(l);
}

/// Llena las tarjetas como una persona: escribe, toca chips y elige fechas en el calendario.
Future<void> _llenar(WidgetTester t, List<PasajeroForm> pax) async {
  const nombres = [('María José', 'Andrade Vera'), ('Luis', "O'Brien Paz"), ('Sofía', 'Andrade Vera'), ('Tomás', 'Andrade Vera')];
  const docs = ['1712345675', '0102030400', '0926687856', '1710034065'];
  for (var i = 0; i < pax.length; i++) {
    Future<void> escribir(String k, String v) async {
      final f = find.byKey(Key('pax-$i-$k'));
      await t.ensureVisible(f);
      await t.enterText(f, v);
      await t.pump();
    }

    await escribir('nombre', '${nombres[i].$1}3'); // el número se descarta al escribir
    await escribir('apellido', nombres[i].$2);
    await escribir('documento', docs[i]);
    final nace = find.byKey(Key('pax-$i-nacimiento'));
    await t.ensureVisible(nace);
    await t.tap(nace);
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('confirmar-fecha'))); // fecha propuesta por el calendario según el tipo
    await t.pumpAndSettle();
    final g = find.byKey(Key('pax-$i-genero-${i.isEven ? 'F' : 'M'}'));
    await t.ensureVisible(g);
    await t.tap(g);
    await t.pump();
    await escribir('correo', _email);
    await escribir('telefono', '0991234567');
  }
}

void main() {
  final token = _token();
  setUpAll(() {
    SharedPreferences.setMockInitialValues({});
    HttpOverrides.global = null;
  });
  tearDownAll(() => print('\n===== RESUMEN =====\n${_res.join('\n')}\nPasan ${_res.where((l) => l.startsWith('PASA')).length} de ${_res.length}'));

  // (nombre, ida y vuelta, adultos, niños, bebés, con asiento)
  const escenarios = [
    if (String.fromEnvironment('SOLO_IDA') != 'no') ('1 adulto · ida · asiento', false, 1, 0, 0, true),
    ('adulto+niño+bebé · ida y vuelta · asientos', true, 1, 1, 1, true),
  ];

  for (final esc in escenarios) {
    testWidgets('Formulario → compra real: ${esc.$1}', (t) async {
      t.view.physicalSize = const Size(1080, 2400);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);

      final ofertas = await t.runAsync(() async {
        final porSocio = <String, Vuelo>{};
        for (final dias in [12, 19, 26]) {
          final r = await BookingServices.searchVuelos(
            itineraries: [
              {'origin': 'UIO', 'destination': 'GYE', 'departureDate': _fecha(dias)},
              if (esc.$2) {'origin': 'GYE', 'destination': 'UIO', 'departureDate': _fecha(dias + 4)},
            ],
            passengers: {'adults': esc.$3, 'children': esc.$4, 'infants': esc.$5},
          );
          for (final o in r.offers) {
            if (o.itineraries.length >= (esc.$2 ? 2 : 1)) porSocio.putIfAbsent(o.offerId.split('~').first, () => o);
          }
          if (porSocio.length >= 5) break;
        }
        return porSocio;
      });

      for (final e in ofertas!.entries) {
        final quien = '${e.key.replaceFirst('NODE_VUE_', '')} ${esc.$1.split(' · ').first}';
        final oferta = e.value;
        final tramos = [for (final it in oferta.itineraries) ...it.segments];
        final viaje = DateTime.parse(extraerFechaIso(tramos.first.departureAt));
        final ultimo = DateTime.parse(extraerFechaIso(tramos.last.arrivalAt));

        // 1) Formulario en pantalla, llenado como una persona.
        final pax = pasajerosDesdeDesglose(adults: esc.$3, children: esc.$4, infants: esc.$5);
        var errores = <String, String>{};
        await t.pumpWidget(MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (ctx, set) => SingleChildScrollView(
                  child: Column(children: [
                for (var i = 0; i < pax.length; i++)
                  FormularioPasajeroVuelo(
                    key: ValueKey('${e.key}-$i'),
                    indice: i,
                    pasajero: pax[i],
                    todos: pax,
                    errores: errores,
                    internacional: false,
                    fechaViaje: viaje,
                    fechaUltimoVuelo: ultimo,
                    onCambio: () => set(() {}),
                  ),
              ])),
            ),
          ),
        ));
        await _llenar(t, pax);
        errores = validarPasajeros(pax, fechaViaje: viaje, fechaUltimoVuelo: ultimo, internacional: false);
        _caso(quien, 'formulario sin errores', errores.isEmpty, errores.isEmpty ? pax.map((p) => '${p.passengerType} ${p.birthDate}').join(', ') : '$errores');
        if (errores.isNotEmpty) continue;

        // 2) Hold, asientos por tramo, compra con el cuerpo del formulario y cancelación.
        await t.runAsync(() async {
          Map<String, dynamic> hold;
          try {
            hold = await BookingServices.crearHoldVuelo(
              offerId: oferta.offerId,
              itinerarySelections: [
                for (final it in oferta.itineraries)
                  {'itineraryId': it.itineraryId, 'cabinClass': it.pricingOptions.first.cabinClass, 'fareBrand': it.pricingOptions.first.fareBrand},
              ],
              passengersBreakdown: {'adults': esc.$3, 'youths': 0, 'children': esc.$4, 'infants': esc.$5},
              idempotencyKey: const Uuid().v4(),
              token: token,
            );
          } catch (err) {
            return _caso(quien, 'hold', false, _corto(err));
          }
          final conAsiento = esc.$3 + esc.$4;
          final porTramo = <String, List<String>>{};
          if (esc.$6) {
            for (final it in oferta.itineraries) {
              for (final seg in it.segments) {
                final crudo = await BookingServices.obtenerMapaAsientos(oferta.offerId, seg.segmentId, holdId: '${hold['holdId']}', token: token);
                final libres = [
                  for (final f in leerMapaAsientos(crudo, cabinClass: it.pricingOptions.first.cabinClass).filas)
                    for (final x in f.asientos)
                      if (x.libre) x.numero,
                ];
                // Asientos al azar: así no se repiten los de pruebas anteriores.
                libres.shuffle();
                if (libres.length >= conAsiento) porTramo[seg.segmentId] = libres.sublist(0, conAsiento);
              }
            }
            if (porTramo.isNotEmpty) {
              try {
                final lock = await BookingServices.bloquearAsientos(
                  oferta.offerId,
                  '${hold['holdId']}',
                  [
                    for (final x in porTramo.entries)
                      for (final n in x.value) {'segmentId': x.key, 'seatNumber': n}
                  ],
                  expiresAt: hold['expiresAt']?.toString(),
                  token: token,
                );
                final nuevo = lock?['holdId']?.toString();
                if (nuevo != null && nuevo.isNotEmpty) hold['holdId'] = nuevo;
              } catch (err) {
                _caso(quien, 'bloqueo de asientos', false, _corto(err));
              }
            }
          }
          final cuerpo = cuerpoReservaVueloV2(holdId: '${hold['holdId']}', asientosPorTramo: porTramo, pasajeros: pax);
          String id = '';
          try {
            final r = await BookingServices.crearReservaVuelo(cuerpo, const Uuid().v4(), token: token);
            id = '${r['bookingId'] ?? ''}';
            _caso(quien, 'compra', id.isNotEmpty, 'PNR ${r['pnr']} · ${porTramo.values.expand((x) => x).join(' ')}');
          } catch (err) {
            _caso(quien, 'compra', false, _corto(err));
            try {
              await BookingServices.liberarHoldVuelo('${hold['holdId']}', token: token);
            } catch (_) {}
            return;
          }
          try {
            final q = await BookingServices.cotizarCancelacionVuelo(id, token: token);
            await BookingServices.cancelarReservaVuelo(id, quoteId: '${q['quoteId']}', idempotencyKey: const Uuid().v4(), token: token);
            final det = await BookingServices.getVueloBookingDetalle(id, token: token);
            final estado = '${det?['status'] ?? ''}'.toUpperCase();
            _caso(quien, 'cancelada', estado.contains('CANCEL'), estado);
          } catch (err) {
            _caso(quien, 'cancelada', false, _corto(err));
          }
        });
      }
    }, timeout: const Timeout(Duration(minutes: 20)));
  }
}
