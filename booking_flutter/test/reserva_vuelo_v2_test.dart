import 'package:booking_flutter/services/api_client.dart';
import 'package:booking_flutter/utils/reserva_vuelo_v2.dart';
import 'package:flutter_test/flutter_test.dart';

PasajeroVuelo _p(String tipo, {String doc = 'CEDULA'}) => PasajeroVuelo(
      tipo: tipo,
      nombres: ' Ana ',
      apellidos: 'Pérez',
      tipoDocumento: doc,
      numeroDocumento: '1712345675',
      nacionalidad: 'ec',
      fechaNacimiento: '1995-05-10',
      genero: 'F',
    );

void main() {
  test('solo lleva los campos del contrato v2 (sin offerId, contact suelto ni method)', () {
    final c = cuerpoReservaVueloV2(holdId: 'H1', asientosPorTramo: const {}, email: 'a@b.co', telefono: '0991234567', pasajeros: [_p('ADULT')]);
    expect(c.keys.toSet(), {'holdId', 'passengers', 'payment'});
    expect(c['payment'], {'paymentReference': 'PENDIENTE-BOOKING'});
    final pax = (c['passengers'] as List).first as Map;
    expect(pax['passengerId'], 'PAX-1');
    expect(pax['passengerType'], 'ADULT');
    expect(pax.containsKey('type'), isFalse);
    expect(pax['documentType'], 'NATIONAL_ID');
    expect(pax['nationality'], 'EC');
    expect(pax['gender'], 'F');
    expect(pax['firstName'], 'Ana');
    expect(pax['contact'], {'email': 'a@b.co', 'phone': '+593991234567'});
  });

  test('asiento de ida y de regreso para cada pasajero; el bebé va con un adulto', () {
    final c = cuerpoReservaVueloV2(
      holdId: 'H1',
      asientosPorTramo: const {
        'SEG-IDA': ['5C', '5D'],
        'SEG-REG': ['7A', '7B'],
      },
      email: 'a@b.co',
      telefono: '+593991234567',
      pasajeros: [_p('ADULT', doc: 'PASSPORT'), _p('CHILD'), _p('INFANT')],
    );
    final pax = (c['passengers'] as List).cast<Map>();
    expect(pax[0]['documentType'], 'PASSPORT');
    expect(pax[0]['assignedSeats'], [
      {'segmentId': 'SEG-IDA', 'seatNumber': '5C'},
      {'segmentId': 'SEG-REG', 'seatNumber': '7A'},
    ]);
    expect(pax[1]['assignedSeats'], [
      {'segmentId': 'SEG-IDA', 'seatNumber': '5D'},
      {'segmentId': 'SEG-REG', 'seatNumber': '7B'},
    ]);
    expect(pax[2].containsKey('assignedSeats'), isFalse);
    expect(pax[2]['associatedAdultId'], 'PAX-1');
  });

  test('el error técnico de la aerolínea se muestra en español y conserva el código', () {
    final e = ApiException(
      statusCode: 400,
      title: 'Bad Request',
      detail: 'Validation failed. Se reembolsó el cobro.',
      invalidParams: [ApiInvalidParam(name: 'offerId', reason: 'offerId should not exist')],
      correlationId: 'corr-123',
    );
    final m = mensajeFalloReservaVuelo(e);
    expect(m, contains('La aerolínea no aceptó los datos'));
    expect(m, contains('Se reembolsó el cobro.'));
    expect(m, contains('Código de soporte: corr-123'));
    expect(m, isNot(contains('should not exist')));
  });
}
