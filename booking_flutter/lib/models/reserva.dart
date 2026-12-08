import '../utils/json_parse.dart';

double _resParseDouble(dynamic val, [double fallback = 0.0]) => parseDouble(val, fallback);

class Reserva {
  final String id;
  final String vertical; // atracciones, autos, alojamientos, vuelos
  final String servicioNombre;
  final String? proveedor;
  final String fecha;
  final String? hora;
  final String? checkin;
  final String? checkout;
  final double total;
  final String estado; // CONFIRMADA, CONFIRMED, CANCELADA, CANCELLED, CHECKED_IN, etc.
  final String? voucherQr;
  final String? pnr;
  final String? imagenUrl;
  final String? detalleExtra;
  final DateTime fechaCreacion;
  final DateTime fechaServicio;
  final String? _conceptoOriginal;

  String get itemNombre => servicioNombre;
  String get tipo => vertical;

  /// Concepto para `POST /facturas/enviar`: exactamente el mismo texto que se
  /// enviaba antes. El título de hotel armado en [Reserva.fromJson] es solo para
  /// mostrar en pantalla y no cambia lo que recibe el backend.
  String get conceptoFactura => _conceptoOriginal ?? servicioNombre;
  bool get esCancelada =>
      estado.toUpperCase() == 'CANCELADA' ||
      estado.toUpperCase() == 'CANCELLED' ||
      // Los hoteles de socios devuelven `CANCELADO` (alojamientos-socios-reservas.service.ts).
      (estado.toUpperCase() == 'CANCELADO' && vertical.toLowerCase().contains('alojamiento'));
  bool get esAsistido => const [
        'CONFIRMADO_ASISTIDO',
        'CHECKED_IN',
        'ASISTIDO',
        'PICKED_UP',
        'ENTREGADO',
        'COMPLETED',
      ].contains(estado.toUpperCase());

  /// Hospedaje con check-out hecho (estado propio de alojamientos).
  bool get esCheckOut => estado.toUpperCase() == 'CHECKED_OUT' && vertical.toLowerCase().contains('alojamiento');
  bool get esConfirmada => estado.toUpperCase() == 'CONFIRMED' || estado.toUpperCase() == 'CONFIRMADA';

  String get estadoDisplay {
    if (esCancelada) return 'Cancelada';
    if (esAsistido) return 'Check-in Realizado (Sí asistió)';
    if (esCheckOut) return 'Check-out completado';
    if (esConfirmada) return 'Confirmada';
    if (estado.toUpperCase() == 'PENDING') return 'Pendiente';
    return estado;
  }

  Reserva({
    required this.id,
    required this.vertical,
    required this.servicioNombre,
    this.proveedor,
    required this.fecha,
    this.hora,
    this.checkin,
    this.checkout,
    required this.total,
    required this.estado,
    this.voucherQr,
    this.pnr,
    this.imagenUrl,
    this.detalleExtra,
    required this.fechaCreacion,
    required this.fechaServicio,
    String? conceptoOriginal,
  }) : _conceptoOriginal = conceptoOriginal;

  factory Reserva.fromJson(Map<String, dynamic> json, {String? forcedVertical}) {
    final vert = forcedVertical ??
        json['vertical']?.toString() ??
        json['tipo_servicio']?.toString() ??
        json['tipo']?.toString() ??
        'atracciones';

    final resId = json['bookingId']?.toString() ??
        json['reservation_id']?.toString() ??
        json['reservationId']?.toString() ??
        json['id_reserva']?.toString() ??
        json['reserva_id']?.toString() ??
        json['idReserva']?.toString() ??
        json['order_id']?.toString() ??
        json['orderId']?.toString() ??
        json['id']?.toString() ??
        json['_id']?.toString() ??
        '';

    final pnrVal = json['pnr']?.toString() ??
        json['codigo_reserva']?.toString() ??
        json['codigoReserva']?.toString() ??
        json['reservation_code']?.toString() ??
        json['external_order_id']?.toString() ??
        json['code']?.toString() ??
        resId;

    // Solo alojamientos: el backend envía `nombre_alojamiento` (+ tipo de
    // habitación y huéspedes); se arma el título como en MisReservasPage de React.
    final esAloj = vert.toLowerCase().contains('alojamiento');
    String? tituloAlojamiento;
    final nombreHotel = esAloj ? json['nombre_alojamiento']?.toString().trim() : null;
    if (nombreHotel != null && nombreHotel.isNotEmpty) {
      final tipo = json['tipo_habitacion'] is Map ? json['tipo_habitacion']['nombre']?.toString() : null;
      final habNum = parseInt(json['habitaciones_count'] ?? json['habitaciones'] ?? json['number_of_rooms'], 1);
      final adultos = parseIntOrNull(json['adultos']);
      final huespedes = parseIntOrNull(json['huespedes'] ?? json['personas']) ?? (adultos != null ? adultos + parseInt(json['ninos'], 0) : 1);
      tituloAlojamiento = '$nombreHotel'
          '${tipo != null && tipo.isNotEmpty ? ' · ${habNum > 1 ? '$habNum × ' : ''}$tipo' : ''}'
          ' ($huespedes persona${huespedes > 1 ? 's' : ''})';
    }

    String nombre = json['servicio_nombre']?.toString() ??
        json['nombreAlojamiento']?.toString() ??
        json['titulo']?.toString() ??
        json['nombre']?.toString() ??
        '';

    if (nombre.isEmpty && json['vehiculo'] is Map) {
      final v = Map<String, dynamic>.from(json['vehiculo']);
      nombre = 'Renta: ${v['marca'] ?? ''} ${v['modelo'] ?? ''}'.trim();
    }
    if (nombre.isEmpty && json['origin'] != null && json['destination'] != null) {
      nombre = 'Vuelo ${json['origin']} ➔ ${json['destination']}';
    }
    if (nombre.isEmpty) {
      nombre = vert == 'vuelos'
          ? 'Reserva de Vuelo'
          : vert == 'autos'
              ? 'Alquiler de Vehículo'
              : vert == 'alojamientos'
                  ? 'Reserva de Alojamiento'
                  : 'Actividad Turística';
    }

    // [nombre] es el de siempre (y el que va en la factura); el título de hotel
    // solo reemplaza lo que se muestra cuando no llega `servicio_nombre`.
    final nombreMostrado = json['servicio_nombre'] == null && tituloAlojamiento != null ? tituloAlojamiento : nombre;

    final checkinStr = json['checkin'] is String ? json['checkin'].toString() : null;
    final checkoutStr = json['checkout'] is String ? json['checkout'].toString() : null;
    final fechaStr = (checkinStr ??
            json['pickup_date'] ??
            json['fecha_inicio'] ??
            json['departureDate'] ??
            json['fecha'] ??
            json['date'] ??
            '')
        .toString()
        .split('T')
        .first;

    final totalVal = _resParseDouble(
      json['grandTotal'] ??
          json['totalPrice'] ??
          json['total_price'] ??
          json['total'] ??
          json['precio_total'] ??
          json['precio'],
      0.0,
    );

    final created = DateTime.tryParse(json['createdAt']?.toString() ?? json['created_at']?.toString() ?? '') ??
        DateTime.now();
    var estadoVal = (json['status'] ?? json['estado'] ?? 'CONFIRMADA').toString().toUpperCase();
    // Como la web: en alojamientos, `checkin_at`/`checkin_admin` significa que el
    // huésped ya hizo check-in aunque el estado aún no lo diga.
    final conCheckin = (json['checkin_at'] != null && '${json['checkin_at']}'.isNotEmpty) ||
        (json['checkin_admin'] != null && '${json['checkin_admin']}'.isNotEmpty);
    if (esAloj && conCheckin && !const ['CANCELADA', 'CANCELLED', 'CANCELADO', 'CHECKED_OUT'].contains(estadoVal)) {
      estadoVal = 'CONFIRMADO_ASISTIDO';
    }
    final serviceDate = DateTime.tryParse(fechaStr) ?? DateTime.now().add(const Duration(days: 3));

    return Reserva(
      id: resId.isNotEmpty ? resId : pnrVal,
      vertical: vert,
      servicioNombre: nombreMostrado,
      proveedor: json['proveedor']?.toString() ?? json['proveedor_codigo']?.toString() ?? json['destino']?.toString(),
      fecha: fechaStr.isNotEmpty ? fechaStr : created.toIso8601String().split('T').first,
      hora: json['hora']?.toString() ?? json['pickup_time']?.toString() ?? json['time']?.toString(),
      checkin: checkinStr ?? json['pickup_date']?.toString() ?? json['fecha_inicio']?.toString(),
      checkout: checkoutStr ?? json['dropoff_date']?.toString() ?? json['fecha_fin']?.toString(),
      total: totalVal,
      estado: estadoVal,
      voucherQr: json['voucher_qr']?.toString() ??
          json['voucher_qr_data']?.toString() ??
          json['qr_code']?.toString() ??
          json['qr_data']?.toString() ??
          'BOOKING-${pnrVal.isNotEmpty ? pnrVal : resId}',
      pnr: pnrVal,
      imagenUrl: json['photoUrl']?.toString() ?? (esAloj ? json['photo_url']?.toString() : null) ?? json['foto_url']?.toString(),
      fechaCreacion: created,
      fechaServicio: serviceDate,
      conceptoOriginal: nombreMostrado == nombre ? null : nombre,
    );
  }

  /// Regla estricta de cancelación:
  /// - Si ya fue cancelada o ya se realizó el check-in / asistencia, NO es cancelable.
  /// - 48 horas para alojamientos, 24 horas para el resto.
  bool get cancelable {
    if (esCancelada || esAsistido || esCheckOut) return false;
    final horasRestantes = fechaServicio.difference(DateTime.now()).inHours;
    final horasLimite = vertical.toLowerCase().contains('alojamiento') ? 48 : 24;
    return horasRestantes >= horasLimite;
  }

  Reserva copyWithEstado(String nuevoEstado) {
    return Reserva(
      id: id,
      vertical: vertical,
      servicioNombre: servicioNombre,
      proveedor: proveedor,
      fecha: fecha,
      hora: hora,
      checkin: checkin,
      checkout: checkout,
      total: total,
      estado: nuevoEstado,
      voucherQr: voucherQr,
      pnr: pnr,
      imagenUrl: imagenUrl,
      detalleExtra: detalleExtra,
      fechaCreacion: fechaCreacion,
      fechaServicio: fechaServicio,
      conceptoOriginal: _conceptoOriginal,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'vertical': vertical,
    'servicio_nombre': servicioNombre,
    'proveedor': proveedor,
    'fecha': fecha,
    'hora': hora,
    'checkin': checkin,
    'checkout': checkout,
    'total': total,
    'estado': estado,
    'status': estado,
    'voucher_qr': voucherQr,
    'pnr': pnr,
    'imagenUrl': imagenUrl,
    'detalleExtra': detalleExtra,
    'createdAt': fechaCreacion.toIso8601String(),
    'fechaServicio': fechaServicio.toIso8601String(),
  };
}
