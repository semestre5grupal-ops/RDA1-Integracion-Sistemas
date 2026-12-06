// Formulario de pasajeros de vuelos y cuerpo de `POST /vuelos/bookings`, réplica
// de la web (frontend/src/components/FormularioReserva.jsx), que ya funcionaba con
// las 5 aerolíneas. Contrato de vuelos v2 (BookingRequest / PassengerItem):
//
//   { holdId, passengers: [PassengerItem], payment: { paymentReference } }
//   PassengerItem = passengerId, passengerType, associatedAdultId (solo INFANT),
//     firstName, lastName, documentType (NATIONAL_ID | PASSPORT), documentNumber,
//     documentExpiryDate (pasaporte), nationality (ISO alfa-2), birthDate (AAAA-MM-DD),
//     gender (M | F | X), contact { email, phone E.164 }, assignedSeats.
//
// Las aerolíneas validan formato y edad (birthDate "must match format date",
// "edad 11 no válida para ADULT"): por eso las mismas reglas se revisan aquí
// antes de cobrar, con calendario para las fechas.

import '../services/api_client.dart';
import 'cedula_ecuador.dart';
import 'mapa_asientos.dart';

class Pais {
  final String codigo;
  final String nombre;
  const Pais(this.codigo, this.nombre);
}

/// Nacionalidades (mismas que la web).
const paisesNacionalidad = [
  Pais('EC', 'Ecuador'),
  Pais('CO', 'Colombia'),
  Pais('PE', 'Perú'),
  Pais('AR', 'Argentina'),
  Pais('CL', 'Chile'),
  Pais('US', 'Estados Unidos'),
  Pais('MX', 'México'),
  Pais('ES', 'España'),
  Pais('BR', 'Brasil'),
];

class PaisTelefono {
  final String pais;
  final String bandera;
  final String prefijo;
  final int max;
  final RegExp regla;
  final String ejemplo;
  final String ayuda;
  const PaisTelefono(this.pais, this.bandera, this.prefijo, this.max, this.regla, this.ejemplo, this.ayuda);
}

final paisesTelefono = [
  PaisTelefono('EC', '🇪🇨', '593', 9, RegExp(r'^(9\d{8}|[2-7]\d{7})$'), '991234567', 'celular de 9 dígitos que empieza con 9, u 8 dígitos fijo'),
  PaisTelefono('CO', '🇨🇴', '57', 10, RegExp(r'^(3\d{9}|60\d{8})$'), '3001234567', '10 dígitos (celular empieza con 3)'),
  PaisTelefono('PE', '🇵🇪', '51', 9, RegExp(r'^(9\d{8}|[1-8]\d{7})$'), '912345678', 'celular de 9 dígitos que empieza con 9'),
  PaisTelefono('AR', '🇦🇷', '54', 11, RegExp(r'^9?\d{10}$'), '91123456789', '10 dígitos con código de área (celular: 9 + 10)'),
  PaisTelefono('CL', '🇨🇱', '56', 9, RegExp(r'^\d{9}$'), '912345678', '9 dígitos'),
  PaisTelefono('UY', '🇺🇾', '598', 8, RegExp(r'^[249]\d{7}$'), '94123456', '8 dígitos (celular empieza con 9)'),
  PaisTelefono('US', '🇺🇸', '1', 10, RegExp(r'^[2-9]\d{2}[2-9]\d{6}$'), '2025550123', '10 dígitos'),
  PaisTelefono('MX', '🇲🇽', '52', 10, RegExp(r'^\d{10}$'), '5512345678', '10 dígitos'),
  PaisTelefono('ES', '🇪🇸', '34', 9, RegExp(r'^[6-9]\d{8}$'), '612345678', '9 dígitos'),
  PaisTelefono('BR', '🇧🇷', '55', 11, RegExp(r'^[1-9]{2}9?\d{8}$'), '11912345678', 'DDD + número (10 u 11 dígitos)'),
];

PaisTelefono paisTelefono(String pais) => paisesTelefono.firstWhere((p) => p.pais == pais, orElse: () => paisesTelefono.first);

/// Solo dígitos, sin ceros al inicio (0991234567 → 991234567).
String numeroNacional(String valor) => valor.replaceAll(RegExp(r'\D'), '').replaceFirst(RegExp(r'^0+'), '');

String? errorTelefono(String pais, String local) {
  final def = paisesTelefono.where((p) => p.pais == pais).firstOrNull;
  if (def == null) return 'Elige el país del teléfono.';
  final n = numeroNacional(local);
  if (n.isEmpty) return 'El teléfono es obligatorio.';
  return def.regla.hasMatch(n) ? null : 'Número no válido para ${def.bandera} +${def.prefijo}: ${def.ayuda}.';
}

String telefonoE164(String pais, String local) => '+${paisTelefono(pais).prefijo}${numeroNacional(local)}';

/// Separa un teléfono guardado (+593991234567, 0991234567) en país y número local.
(String pais, String local) separarTelefono(String tel) {
  final t = tel.replaceAll(RegExp(r'[\s().-]'), '');
  if (t.startsWith('+') || t.startsWith('00')) {
    final d = t.replaceFirst(RegExp(r'^(\+|00)'), '');
    final porLargo = [...paisesTelefono]..sort((a, b) => b.prefijo.length.compareTo(a.prefijo.length));
    for (final p in porLargo) {
      if (d.startsWith(p.prefijo)) return (p.pais, d.substring(p.prefijo.length));
    }
  }
  return ('EC', numeroNacional(t));
}

final _letrasNoNombre = RegExp(r"[^A-Za-zÁÉÍÓÚÜÑáéíóúüñ' -]");
final _reNombre = RegExp(r"^[A-Za-zÁÉÍÓÚÜÑáéíóúüñ]+(?:[' -][A-Za-zÁÉÍÓÚÜÑáéíóúüñ]+)*$");

/// Lo que se puede escribir en un nombre: letras, espacio, apóstrofo y guion (máx. 40).
String limpiarNombre(String v) {
  final t = v.replaceAll(_letrasNoNombre, '').replaceAll(RegExp(r'\s{2,}'), ' ').replaceFirst(RegExp(r'^\s+'), '');
  return t.length > 40 ? t.substring(0, 40) : t;
}

String? errorNombre(String que, String v) {
  final t = v.trim();
  if (t.isEmpty) return '$que es obligatorio.';
  if (t.length < 2 || t.length > 40) return '$que debe tener entre 2 y 40 letras.';
  return _reNombre.hasMatch(t) ? null : '$que: solo letras, espacios, apóstrofo o guion (sin números).';
}

String? errorCorreo(String v) {
  final t = v.trim();
  if (t.isEmpty) return 'El correo es obligatorio.';
  if (t.length > 100) return 'El correo no puede pasar de 100 caracteres.';
  return RegExp(r'^[^@\s]+@[^@\s.]+(\.[^@\s.]+)+$').hasMatch(t) ? null : 'Correo no válido (ejemplo: nombre@correo.com).';
}

/// Edades de Booking medidas el día del primer vuelo (iguales a la web).
class ReglaEdad {
  final int min;
  final int? max;
  final String texto;
  const ReglaEdad(this.min, this.max, this.texto);
}

const edades = {
  'ADULT': ReglaEdad(15, null, 'Un adulto debe tener 15 años o más el día del viaje.'),
  'YOUTH': ReglaEdad(12, 14, 'Un joven debe tener entre 12 y 14 años el día del viaje.'),
  'CHILD': ReglaEdad(2, 11, 'Un niño debe tener entre 2 y 11 años el día del viaje.'),
  'INFANT': ReglaEdad(0, 1, 'Un bebé debe tener menos de 2 años el día del viaje.'),
};

const etiquetaTipo = {'ADULT': 'Adulto', 'YOUTH': 'Joven', 'CHILD': 'Niño', 'INFANT': 'Bebé'};

/// Edad cumplida en `fecha` para alguien nacido en `nacimiento`.
int edadEn(DateTime nacimiento, DateTime fecha) {
  var e = fecha.year - nacimiento.year;
  if (fecha.month < nacimiento.month || (fecha.month == nacimiento.month && fecha.day < nacimiento.day)) e--;
  return e;
}

/// AAAA-MM-DD siempre con dos dígitos (lo que exige el contrato: format "date").
String fechaIso(DateTime d) => '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

DateTime? leerFecha(String v) {
  if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(v)) return null;
  final d = DateTime.tryParse(v);
  return (d != null && fechaIso(d) == v) ? d : null;
}

/// Rango de nacimiento válido para un tipo de pasajero en la fecha del viaje (para el calendario).
(DateTime primera, DateTime ultima) rangoNacimiento(String tipo, DateTime viaje, DateTime hoy) {
  final r = edades[tipo] ?? edades['ADULT']!;
  // Nació a más tardar viaje - min años; si hay máximo, después de viaje - (max+1) años.
  var ultima = DateTime(viaje.year - r.min, viaje.month, viaje.day);
  if (ultima.isAfter(hoy)) ultima = hoy;
  final primera = r.max == null ? DateTime(1900) : DateTime(viaje.year - r.max! - 1, viaje.month, viaje.day).add(const Duration(days: 1));
  return (primera, ultima);
}

const aeropuertosEcuador = {
  'UIO', 'GYE', 'CUE', 'MEC', 'OCC', 'LOH', 'ESM', 'LTX', 'MCH', 'TPC', 'GPS', 'SCY', //
  'LGQ', 'SNC', 'TUA', 'XMS', 'ETR', 'PVO', 'ATF', 'IBB', 'JIP', 'SUQ',
};

/// true si algún tramo sale o llega fuera de Ecuador (el contrato exige pasaporte).
bool esViajeInternacional(Iterable<(String origen, String destino)> tramos) =>
    tramos.any((t) => !aeropuertosEcuador.contains(t.$1.toUpperCase()) || !aeropuertosEcuador.contains(t.$2.toUpperCase()));

/// Datos de un pasajero tal como los llena el formulario.
class PasajeroForm {
  final String passengerId; // pax-1, pax-2…
  final String passengerType; // ADULT, YOUTH, CHILD, INFANT
  String? associatedAdultId;
  String firstName = '';
  String lastName = '';
  String documentType = 'NATIONAL_ID'; // NATIONAL_ID | PASSPORT
  String documentNumber = '';
  String documentExpiryDate = '';
  String nationality = 'EC';
  String birthDate = '';
  String gender = '';
  String email = '';
  String phoneCountry = 'EC';
  String phone = '';

  PasajeroForm(this.passengerId, this.passengerType, {this.associatedAdultId});

  bool get esCedulaEc => documentType == 'NATIONAL_ID' && nationality == 'EC';
}

/// Un formulario por pasajero, en el orden del desglose del hold; cada bebé con un adulto distinto.
List<PasajeroForm> pasajerosDesdeDesglose({int adults = 1, int youths = 0, int children = 0, int infants = 0}) {
  final tipos = [
    ...List.filled(adults, 'ADULT'),
    ...List.filled(youths, 'YOUTH'),
    ...List.filled(children, 'CHILD'),
    ...List.filled(infants, 'INFANT'),
  ];
  final ids = [for (var i = 0; i < tipos.length; i++) 'pax-${i + 1}'];
  final adultos = [
    for (var i = 0; i < tipos.length; i++)
      if (tipos[i] == 'ADULT') ids[i]
  ];
  var bebe = 0;
  return [
    for (var i = 0; i < tipos.length; i++)
      PasajeroForm(ids[i], tipos[i],
          associatedAdultId: tipos[i] == 'INFANT' ? (bebe < adultos.length ? adultos[bebe++] : (adultos.isEmpty ? null : adultos.first)) : null),
  ];
}

/// Errores por campo ('p0.birthDate' → mensaje), con las mismas reglas que la web.
/// 'general' explica el motivo cuando no es de un solo campo.
Map<String, String> validarPasajeros(
  List<PasajeroForm> lista, {
  required DateTime fechaViaje,
  required DateTime fechaUltimoVuelo,
  required bool internacional,
  DateTime? hoy,
}) {
  final ahora = hoy ?? DateTime.now();
  final hoyD = DateTime(ahora.year, ahora.month, ahora.day);
  final maxVencimiento = DateTime(hoyD.year + 10, hoyD.month, hoyD.day);
  final e = <String, String>{};
  void err(int i, String campo, String? m) {
    if (m != null && !e.containsKey('p$i.$campo')) e['p$i.$campo'] = m;
  }

  for (var i = 0; i < lista.length; i++) {
    final p = lista[i];
    err(i, 'firstName', errorNombre('El nombre', p.firstName));
    err(i, 'lastName', errorNombre('El apellido', p.lastName));

    final doc = p.documentNumber.trim().toUpperCase();
    if (doc.isNotEmpty) {
      final k = lista.indexWhere((o) => o.documentNumber.trim().toUpperCase() == doc);
      if (k != -1 && k < i) err(i, 'documentNumber', 'Este documento ya está en el pasajero ${k + 1}: cada pasajero necesita el suyo.');
    }
    if (p.esCedulaEc) {
      if (!RegExp(r'^\d{10}$').hasMatch(doc)) {
        err(i, 'documentNumber', 'La cédula debe tener 10 dígitos.');
      } else if (!cedulaValida(doc)) {
        err(i, 'documentNumber', 'Cédula no válida: revisa los dígitos.');
      }
    } else if (!RegExp(r'^[A-Z0-9]{5,20}$').hasMatch(doc)) {
      err(i, 'documentNumber', 'Debe tener entre 5 y 20 letras o números, sin espacios ni símbolos.');
    }
    if (!RegExp(r'^[A-Z]{2}$').hasMatch(p.nationality.trim())) err(i, 'nationality', 'Debe seleccionar una nacionalidad.');

    final nac = leerFecha(p.birthDate);
    if (p.birthDate.isEmpty) {
      err(i, 'birthDate', 'La fecha de nacimiento es obligatoria.');
    } else if (nac == null) {
      err(i, 'birthDate', 'Elige la fecha en el calendario.');
    } else if (nac.isAfter(hoyD)) {
      err(i, 'birthDate', 'No puede ser futura.');
    } else if (nac.isBefore(DateTime(1900))) {
      err(i, 'birthDate', 'Revisa el año de nacimiento.');
    }
    if (p.gender.isEmpty) err(i, 'gender', 'Selecciona una opción.');
    err(i, 'email', errorCorreo(p.email));
    err(i, 'phone', errorTelefono(p.phoneCountry, p.phone));

    if (internacional && p.documentType != 'PASSPORT') err(i, 'documentType', 'Para vuelos internacionales se necesita pasaporte.');
    if (p.documentType == 'PASSPORT') {
      final v = leerFecha(p.documentExpiryDate);
      if (v == null) {
        err(i, 'documentExpiryDate', 'Indica la fecha de vencimiento del pasaporte.');
      } else if (!v.isAfter(fechaUltimoVuelo)) {
        err(i, 'documentExpiryDate', 'El pasaporte debe seguir vigente después del último vuelo de la reserva.');
      } else if (v.isAfter(maxVencimiento)) {
        err(i, 'documentExpiryDate', 'Revisa la fecha: un pasaporte no vence a más de 10 años.');
      }
    }

    if (p.passengerType == 'INFANT' && (p.associatedAdultId ?? '').isEmpty) {
      err(i, 'associatedAdultId', 'Un bebé debe ir asociado a un adulto del formulario.');
    }
    final regla = edades[p.passengerType];
    if (regla != null && nac != null && !e.containsKey('p$i.birthDate')) {
      final edad = edadEn(nac, fechaViaje);
      if (edad < regla.min || (regla.max != null && edad > regla.max!)) {
        final n = edad < 0 ? 0 : edad;
        err(i, 'birthDate', '${regla.texto} Con esta fecha tendría $n año${n == 1 ? '' : 's'}.');
      }
    }
    if (p.passengerType == 'INFANT' && (p.associatedAdultId ?? '').isNotEmpty) {
      final otro = lista.indexWhere((o) => o.passengerType == 'INFANT' && o.associatedAdultId == p.associatedAdultId);
      if (otro != -1 && otro < i) err(i, 'associatedAdultId', 'Ese adulto ya viaja con otro bebé: cada adulto puede llevar solo uno.');
    }
    if ((p.passengerType == 'CHILD' || p.passengerType == 'INFANT') && nac != null) {
      final adultos = lista.where((o) => o.passengerType == 'ADULT').map((o) => leerFecha(o.birthDate)).whereType<DateTime>();
      if (adultos.any((a) => !a.isBefore(nac))) err(i, 'birthDate', 'Un menor no puede nacer antes que su adulto acompañante.');
    }
  }
  if (lista.any((p) => p.passengerType != 'ADULT') && !lista.any((p) => p.passengerType == 'ADULT')) {
    e['general'] = 'Los menores deben viajar acompañados de un adulto.';
  }
  return e;
}

/// Cuerpo exacto de la web para `POST /vuelos/bookings`.
/// `asientosPorTramo`: { segmentId: ['5C', '5D'] } en el orden de los pasajeros con asiento.
Map<String, dynamic> cuerpoReservaVueloV2({
  required String holdId,
  required Map<String, List<String>> asientosPorTramo,
  required List<PasajeroForm> pasajeros,
  String? paymentReference,
}) {
  final conAsiento = pasajeros.where((p) => p.passengerType != 'INFANT').length;
  final reparto = List.generate(conAsiento, (_) => <Map<String, String>>[]);
  asientosPorTramo.forEach((segmentId, asientos) {
    final porPax = asientosPorPasajero(asientos, conAsiento, segmentId);
    for (var i = 0; i < conAsiento; i++) {
      reparto[i].addAll(porPax[i]);
    }
  });
  var k = 0;
  return {
    'holdId': holdId,
    'passengers': [
      for (final p in pasajeros)
        () {
          final asientos = p.passengerType == 'INFANT' ? const <Map<String, String>>[] : reparto[k++];
          return <String, dynamic>{
            'passengerId': p.passengerId,
            'passengerType': p.passengerType,
            if (p.passengerType == 'INFANT') 'associatedAdultId': p.associatedAdultId,
            'firstName': p.firstName.trim(),
            'lastName': p.lastName.trim(),
            'documentType': p.documentType,
            'documentNumber': p.documentNumber.trim().toUpperCase(),
            if (p.documentType == 'PASSPORT' && p.documentExpiryDate.isNotEmpty) 'documentExpiryDate': p.documentExpiryDate,
            'nationality': p.nationality.trim(),
            'birthDate': p.birthDate,
            'gender': p.gender,
            'contact': {'email': p.email.trim(), 'phone': telefonoE164(p.phoneCountry, p.phone)},
            if (asientos.isNotEmpty) 'assignedSeats': asientos,
          };
        }(),
    ],
    // El núcleo reemplaza esta referencia por la del cobro real antes de ir a la aerolínea.
    'payment': {'paymentReference': paymentReference ?? 'pay_${DateTime.now().microsecondsSinceEpoch}'},
  };
}

/// Mensaje claro cuando la reserva falla: sin la lista técnica en inglés de la aerolínea.
String mensajeFalloReservaVuelo(ApiException e) {
  var mensaje = e.userMessage;
  final esValidacionTecnica = e.invalidParams.isNotEmpty &&
      RegExp(r'should not exist|must be|must match|must have|regular expression|valid calendar|does not match|no válida', caseSensitive: false)
          .hasMatch(mensaje);
  if (esValidacionTecnica) {
    final campos = e.invalidParams.map((p) => p.name).join(' ');
    final motivo = campos.contains('birthDate')
        ? 'La fecha de nacimiento no corresponde al tipo de pasajero o no es válida.'
        : campos.contains('document')
            ? 'Revisa el documento del pasajero.'
            : 'Revisa los datos de los pasajeros.';
    final reembolso = RegExp(r'(Se reembolsó el cobro\.|El reembolso automático falló[^.]*\.)').firstMatch(e.detail)?.group(0);
    mensaje = 'La aerolínea no aceptó los datos. $motivo ${reembolso ?? 'La compra no se completó.'}';
  }
  final c = e.correlationId;
  return (c == null || c.isEmpty) ? mensaje : '$mensaje\nCódigo de soporte: $c';
}
