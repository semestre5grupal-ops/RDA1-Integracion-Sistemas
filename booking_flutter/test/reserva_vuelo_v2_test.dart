import 'package:booking_flutter/services/api_client.dart';
import 'package:booking_flutter/utils/reserva_vuelo_v2.dart';
import 'package:flutter_test/flutter_test.dart';

final _viaje = DateTime(2026, 12, 19);
final _hoy = DateTime(2026, 12, 5);

PasajeroForm _lleno(PasajeroForm p, {String nace = '1995-05-10', String doc = '1712345675'}) => p
  ..firstName = 'José Ángel'
  ..lastName = "O'Neil Pérez"
  ..documentNumber = doc
  ..birthDate = nace
  ..gender = 'M'
  ..email = 'ana@correo.com'
  ..phone = '0991234567';

Map<String, String> _val(List<PasajeroForm> l, {bool internacional = false}) =>
    validarPasajeros(l, fechaViaje: _viaje, fechaUltimoVuelo: DateTime(2026, 12, 22), internacional: internacional, hoy: _hoy);

void main() {
  test('pasajero correcto: sin errores y cuerpo idéntico al de la web', () {
    final l = pasajerosDesdeDesglose(adults: 1);
    _lleno(l.first);
    expect(_val(l), isEmpty);
    final c = cuerpoReservaVueloV2(holdId: 'H1', asientosPorTramo: const {}, pasajeros: l, paymentReference: 'pay_1');
    expect(c.keys.toSet(), {'holdId', 'passengers', 'payment'});
    expect((c['passengers'] as List).first, {
      'passengerId': 'pax-1',
      'passengerType': 'ADULT',
      'firstName': 'José Ángel',
      'lastName': "O'Neil Pérez",
      'documentType': 'NATIONAL_ID',
      'documentNumber': '1712345675',
      'nationality': 'EC',
      'birthDate': '1995-05-10',
      'gender': 'M',
      'contact': {'email': 'ana@correo.com', 'phone': '+593991234567'},
    });
  });

  test('edad según el tipo el día del viaje (lo que rechazaban las aerolíneas)', () {
    final l = pasajerosDesdeDesglose(adults: 1);
    _lleno(l.first, nace: '2015-01-01');
    expect(_val(l)['p0.birthDate'], contains('15 años o más'));
    final n = pasajerosDesdeDesglose(adults: 1, children: 1);
    _lleno(n[0]);
    _lleno(n[1], nace: '2010-01-01', doc: '0102030405');
    expect(_val(n)['p1.birthDate'], contains('entre 2 y 11'));
  });

  test('fecha mal escrita, futura, cédula, nombre con números y teléfono', () {
    final l = pasajerosDesdeDesglose(adults: 1);
    _lleno(l.first, nace: '1995-5-10', doc: '1712345678');
    l.first.firstName = 'Ana2';
    l.first.phone = '12345';
    final e = _val(l);
    expect(e['p0.birthDate'], 'Elige la fecha en el calendario.');
    expect(e['p0.documentNumber'], contains('Cédula no válida'));
    expect(e['p0.firstName'], contains('solo letras'));
    expect(e['p0.phone'], contains('+593'));
    l.first.birthDate = '2027-01-01';
    expect(_val(l)['p0.birthDate'], 'No puede ser futura.');
  });

  test('pasaporte: obligatorio en internacional y con vencimiento después del último vuelo', () {
    final l = pasajerosDesdeDesglose(adults: 1);
    _lleno(l.first);
    expect(_val(l, internacional: true)['p0.documentType'], contains('pasaporte'));
    l.first
      ..documentType = 'PASSPORT'
      ..documentNumber = 'A1234567';
    expect(_val(l)['p0.documentExpiryDate'], contains('vencimiento'));
    l.first.documentExpiryDate = '2026-12-20';
    expect(_val(l)['p0.documentExpiryDate'], contains('vigente después'));
    l.first.documentExpiryDate = '2031-06-30';
    expect(_val(l), isEmpty);
    final pax = (cuerpoReservaVueloV2(holdId: 'H', asientosPorTramo: const {}, pasajeros: l)['passengers'] as List).first as Map;
    expect(pax['documentExpiryDate'], '2031-06-30');
    expect(pax['documentType'], 'PASSPORT');
  });

  test('bebés: un adulto por bebé, no nacen antes que el adulto; documentos no repetidos', () {
    final l = pasajerosDesdeDesglose(adults: 1, infants: 2);
    expect(l[1].associatedAdultId, 'pax-1');
    _lleno(l[0]);
    _lleno(l[1], nace: '2025-06-01', doc: '0102030405');
    _lleno(l[2], nace: '2025-07-01', doc: '1712345675');
    final e = _val(l);
    expect(e['p2.documentNumber'], contains('pasajero 1'));
    expect(e['p2.associatedAdultId'], contains('otro bebé'));
  });

  test('asiento de ida y regreso por pasajero; el bebé va sin asiento y con su adulto', () {
    final l = pasajerosDesdeDesglose(adults: 1, children: 1, infants: 1);
    final c = cuerpoReservaVueloV2(
      holdId: 'H1',
      asientosPorTramo: const {
        'SEG-IDA': ['5C', '5D'],
        'SEG-REG': ['7A', '7B'],
      },
      pasajeros: l,
    );
    final pax = (c['passengers'] as List).cast<Map>();
    expect(pax[0]['assignedSeats'], [
      {'segmentId': 'SEG-IDA', 'seatNumber': '5C'},
      {'segmentId': 'SEG-REG', 'seatNumber': '7A'},
    ]);
    expect(pax[1]['assignedSeats'], [
      {'segmentId': 'SEG-IDA', 'seatNumber': '5D'},
      {'segmentId': 'SEG-REG', 'seatNumber': '7B'},
    ]);
    expect(pax[2].containsKey('assignedSeats'), isFalse);
    expect(pax[2]['associatedAdultId'], 'pax-1');
  });

  test('rango del calendario de nacimiento según el tipo', () {
    final (p, u) = rangoNacimiento('CHILD', _viaje, _hoy);
    expect(edadEn(u, _viaje), 2);
    expect(edadEn(p, _viaje), 11);
    final (_, uA) = rangoNacimiento('ADULT', _viaje, _hoy);
    expect(edadEn(uA, _viaje), 15);
  });

  test('teléfono guardado se separa en país y número', () {
    expect(separarTelefono('+593991234567'), ('EC', '991234567'));
    expect(separarTelefono('0991234567'), ('EC', '991234567'));
    expect(separarTelefono('+573001234567'), ('CO', '3001234567'));
  });

  test('el error técnico de la aerolínea se muestra en español y conserva el código', () {
    final e = ApiException(
      statusCode: 400,
      title: 'Bad Request',
      detail: 'Validation failed. Se reembolsó el cobro.',
      invalidParams: [ApiInvalidParam(name: 'passengers[0].birthDate', reason: 'must match format "date"')],
      correlationId: 'corr-123',
    );
    final m = mensajeFalloReservaVuelo(e);
    expect(m, contains('fecha de nacimiento'));
    expect(m, contains('Se reembolsó el cobro.'));
    expect(m, contains('Código de soporte: corr-123'));
    expect(m, isNot(contains('must match')));
  });
}
