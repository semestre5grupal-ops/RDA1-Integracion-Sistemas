// Cuerpo de `POST /vuelos/bookings` según el contrato de vuelos v2 (BookingRequest).
//
// El contrato pide `additionalProperties: false`: solo `holdId`, `passengers`,
// `payment` y `salesChannel`. Cada pasajero (PassengerItem) lleva su propio
// `passengerId`, `passengerType`, nacionalidad ISO alfa-2, género y contacto.
// Algunas aerolíneas socias (p. ej. RAM Alliance) validan esto al pie de la letra
// y rechazan cualquier campo de más (`offerId`, `contact` suelto, `method`...).
// El núcleo completa `payment` con la referencia real del cobro.

import '../services/api_client.dart';
import 'mapa_asientos.dart';

class PasajeroVuelo {
  final String tipo; // ADULT, YOUTH, CHILD, INFANT
  final String nombres;
  final String apellidos;
  final String tipoDocumento; // CEDULA, ID_CARD, PASSPORT (valores del formulario)
  final String numeroDocumento;
  final String nacionalidad; // ISO alfa-2
  final String fechaNacimiento; // AAAA-MM-DD
  final String genero; // M, F, X

  const PasajeroVuelo({
    required this.tipo,
    required this.nombres,
    required this.apellidos,
    required this.tipoDocumento,
    required this.numeroDocumento,
    required this.nacionalidad,
    required this.fechaNacimiento,
    required this.genero,
  });
}

/// Tipo de documento del formulario → enum del contrato (PASSPORT o NATIONAL_ID).
String documentoContrato(String tipo) => tipo.toUpperCase() == 'PASSPORT' ? 'PASSPORT' : 'NATIONAL_ID';

/// Teléfono a E.164 (Ecuador por defecto): 0991234567 → +593991234567.
String telefonoE164(String tel) {
  var t = tel.replaceAll(RegExp(r'[\s().-]'), '');
  if (t.startsWith('00')) return '+${t.substring(2)}';
  if (RegExp(r'^0\d{8,9}$').hasMatch(t)) return '+593${t.substring(1)}';
  if (RegExp(r'^593\d{8,9}$').hasMatch(t)) return '+$t';
  if (t.isNotEmpty && !t.startsWith('+')) t = '+$t';
  return t;
}

Map<String, dynamic> cuerpoReservaVueloV2({
  required String holdId,

  /// Asientos elegidos por tramo: { segmentId: ['5C', '5D'] } (ida, regreso, escalas).
  required Map<String, List<String>> asientosPorTramo,
  required String email,
  required String telefono,
  required List<PasajeroVuelo> pasajeros,
}) {
  // Asientos en orden para quienes ocupan asiento (los bebés van en brazos).
  final conAsiento = pasajeros.where((p) => p.tipo != 'INFANT').length;
  final reparto = List.generate(conAsiento, (_) => <Map<String, String>>[]);
  asientosPorTramo.forEach((segmentId, asientos) {
    final porPax = asientosPorPasajero(asientos, conAsiento, segmentId);
    for (var i = 0; i < conAsiento; i++) {
      reparto[i].addAll(porPax[i]);
    }
  });
  final idsAdultos = <String>[
    for (var k = 0; k < pasajeros.length; k++)
      if (pasajeros[k].tipo == 'ADULT') 'PAX-${k + 1}',
  ];
  final contacto = {'email': email.trim(), 'phone': telefonoE164(telefono)};

  var iAsiento = 0;
  var iBebe = 0;
  final lista = <Map<String, dynamic>>[];
  for (var k = 0; k < pasajeros.length; k++) {
    final p = pasajeros[k];
    final esBebe = p.tipo == 'INFANT';
    final propios = esBebe ? const <Map<String, String>>[] : reparto[iAsiento++];
    lista.add({
      'passengerId': 'PAX-${k + 1}',
      'passengerType': p.tipo,
      // Cada bebé va con un adulto distinto (INFANT_WITHOUT_ADULT).
      if (esBebe && idsAdultos.isNotEmpty) 'associatedAdultId': idsAdultos[iBebe++ % idsAdultos.length],
      'firstName': p.nombres.trim(),
      'lastName': p.apellidos.trim(),
      'documentType': documentoContrato(p.tipoDocumento),
      'documentNumber': p.numeroDocumento.trim(),
      'nationality': p.nacionalidad.trim().toUpperCase(),
      'birthDate': p.fechaNacimiento.trim(),
      'gender': p.genero,
      'contact': contacto,
      if (propios.isNotEmpty) 'assignedSeats': propios,
    });
  }

  return {
    'holdId': holdId,
    'passengers': lista,
    // El núcleo reemplaza esta referencia por la del cobro real antes de enviar a la aerolínea.
    'payment': {'paymentReference': 'PENDIENTE-BOOKING'},
  };
}

/// Mensaje claro cuando la reserva falla: sin la lista técnica en inglés de la aerolínea.
String mensajeFalloReservaVuelo(ApiException e) {
  var mensaje = e.userMessage;
  final esValidacionTecnica =
      e.invalidParams.isNotEmpty && RegExp(r'should not exist|must be|must match|regular expression', caseSensitive: false).hasMatch(mensaje);
  if (esValidacionTecnica) {
    final reembolso = RegExp(r'(Se reembolsó el cobro\.|El reembolso automático falló[^.]*\.)').firstMatch(e.detail)?.group(0);
    mensaje = 'La aerolínea no aceptó los datos de los pasajeros. Revisa nombres, documento, '
        'nacionalidad y género e intenta de nuevo. ${reembolso ?? 'La compra no se completó.'}';
  }
  final c = e.correlationId;
  return (c == null || c.isEmpty) ? mensaje : '$mensaje\nCódigo de soporte: $c';
}
