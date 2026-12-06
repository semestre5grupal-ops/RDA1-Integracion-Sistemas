import 'package:flutter/material.dart';
import '../../widgets/formulario_tarjeta.dart';
import 'package:provider/provider.dart';
import '../../models/reserva.dart';
import '../../models/vuelo.dart';
import '../../providers/auth_provider.dart';
import '../../services/api_client.dart';
import '../../services/booking_services.dart';
import '../../theme/booking_colors.dart';
import '../../offline/cola_reservas.dart';
import '../../services/telemetria.dart';
import '../../utils/clave_compra.dart';
import '../../utils/mapa_asientos.dart';
import '../../utils/reserva_vuelo_v2.dart';
import '../../widgets/mapa_asientos_view.dart';
import '../../utils/destinos_catalog.dart';
import '../../widgets/auth_guard_dialog.dart';
import '../../widgets/vuelo_passengers_sheet.dart';
import '../reservas/voucher_qr_screen.dart';
import '../../utils/cedula_ecuador.dart';
import '../../widgets/modal_bloqueo_cupo.dart';

class _PassengerFormControllers {
  final String passengerType; // ADULT, YOUTH, CHILD, INFANT
  final String label;
  final TextEditingController firstName = TextEditingController();
  final TextEditingController lastName = TextEditingController();
  String docType = 'CEDULA';
  // Contrato v2 (PassengerItem): nacionalidad ISO alfa-2 y género M / F / X obligatorios.
  String nationality = 'EC';
  String gender = '';
  final TextEditingController docNumber = TextEditingController();
  final TextEditingController birthDate = TextEditingController();

  _PassengerFormControllers({required this.passengerType, required this.label});

  void dispose() {
    firstName.dispose();
    lastName.dispose();
    docNumber.dispose();
    birthDate.dispose();
  }
}

/// Nacionalidades frecuentes (ISO alfa-2, como pide el contrato de vuelos v2).
const Map<String, String> _nacionalidades = {
  'EC': 'Ecuador', 'CO': 'Colombia', 'PE': 'Perú', 'VE': 'Venezuela', 'AR': 'Argentina',
  'CL': 'Chile', 'BO': 'Bolivia', 'MX': 'México', 'US': 'Estados Unidos', 'ES': 'España',
  'BR': 'Brasil', 'CA': 'Canadá', 'FR': 'Francia', 'DE': 'Alemania', 'IT': 'Italia', 'GB': 'Reino Unido',
};

class VueloDetailScreen extends StatefulWidget {
  final Vuelo oferta;
  final VueloCabinOption? tarifaSeleccionada;
  final VueloPassengersSelection? pasajeros;
  final List<Vuelo>? ofertasGrupo;

  const VueloDetailScreen({
    super.key,
    required this.oferta,
    this.tarifaSeleccionada,
    this.pasajeros,
    this.ofertasGrupo,
  });

  @override
  State<VueloDetailScreen> createState() => _VueloDetailScreenState();
}

class _VueloDetailScreenState extends State<VueloDetailScreen> {
  late Vuelo _activeOffer;
  late VueloCabinOption _activeOption;
  late VueloPassengersSelection _pax;

  int _step = 0; // 0: Resumen + Hold + Asientos | 1: Pasajeros + Pago + Emisión
  bool _creatingHold = false;
  bool _loadingSeats = false;
  bool _submittingBooking = false;
  String? _errorMsg;

  String? _holdId;
  // Una sola Idempotency-Key y un solo X-Correlation-Id por compra: un reintento tras un
  // corte de red NO puede crear otra compra (y otro cobro).
  final ClaveCompra _claveCompra = ClaveCompra();
  String? _holdExpiresAt;
  bool _bookingCompleted = false;

  // Mapa de asientos, uno por tramo (ida, regreso y escalas): cada tramo tiene su avión.
  final Map<String, MapaAsientos> _mapas = {};
  final Map<String, Set<String>> _elegidos = {};
  int _tramo = 0;

  List<({String segmentId, String etiqueta})> get _tramos {
    final out = <({String segmentId, String etiqueta})>[];
    final its = _activeOffer.itineraries;
    for (var i = 0; i < its.length; i++) {
      final segs = its[i].segments.where((s) => s.segmentId.isNotEmpty).toList();
      final base = its.length == 1 ? 'Ida' : (i == 0 ? 'Ida' : (i == 1 ? 'Regreso' : 'Tramo ${i + 1}'));
      for (var k = 0; k < segs.length; k++) {
        final s = segs[k];
        final escala = segs.length > 1 ? ' ${k + 1}' : '';
        out.add((segmentId: s.segmentId, etiqueta: '$base$escala · ${s.originIata} → ${s.destinationIata}'));
      }
    }
    return out;
  }

  String get _segActual {
    final t = _tramos;
    if (t.isEmpty) return '';
    return t[_tramo.clamp(0, t.length - 1)].segmentId;
  }

  String? _tokenAlAbrir; // para soltar el hold al cerrar (en dispose ya no hay contexto)
  String? get _tokenSesion => Provider.of<AuthProvider>(context, listen: false).token;

  MapaAsientos get _mapa => _mapas[_segActual] ?? const MapaAsientos('', []);
  Set<String> get _selectedSeatNumbers => _elegidos.putIfAbsent(_segActual, () => <String>{});

  /// Asientos elegidos de todos los tramos, en el formato de seat-locks y assignedSeats.
  List<Map<String, String>> get _asientosTodos => [
        for (final e in _elegidos.entries)
          for (final n in e.value) {'segmentId': e.key, 'seatNumber': n},
      ];

  // Pasajeros & Contacto
  late List<_PassengerFormControllers> _paxControllers;
  late TextEditingController _contactEmailCtrl;
  late TextEditingController _contactPhoneCtrl;
  final TextEditingController _cardNumCtrl = TextEditingController(text: '4532 8900 1234 5678');
  final TextEditingController _cardExpCtrl = TextEditingController(text: '09/29');
  final TextEditingController _cardCvvCtrl = TextEditingController(text: '842');

  @override
  void initState() {
    super.initState();
    _activeOffer = widget.oferta;
    _pax = widget.pasajeros ?? const VueloPassengersSelection(adults: 1);
    _activeOption = widget.tarifaSeleccionada ??
        (_activeOffer.itineraries.isNotEmpty && _activeOffer.itineraries.first.pricingOptions.isNotEmpty
            ? _activeOffer.itineraries.first.pricingOptions.first
            : VueloCabinOption(
                cabinClass: 'ECONOMY',
                fareBrand: 'STANDARD',
                availableSeats: _activeOffer.availableSeats,
              ));

    final auth = Provider.of<AuthProvider>(context, listen: false);
    final user = auth.user;
    _tokenAlAbrir = auth.token;
    _contactEmailCtrl = TextEditingController(text: user?.email ?? '');
    _contactPhoneCtrl = TextEditingController(text: user?.telefono.isNotEmpty == true ? user!.telefono : '+593990000000');

    _paxControllers = [];
    for (int i = 0; i < _pax.adults; i++) {
      final c = _PassengerFormControllers(passengerType: 'ADULT', label: 'Adulto ${i + 1} (15+ años)');
      if (i == 0 && user != null) {
        c.firstName.text = user.nombre;
        c.lastName.text = user.apellido;
        c.docNumber.text = user.cedula;
        c.docType = user.tipoDocumento == 'PASAPORTE' ? 'PASSPORT' : 'CEDULA';
      }
      c.birthDate.text = '1994-05-15';
      _paxControllers.add(c);
    }
    for (int i = 0; i < _pax.youths; i++) {
      final c = _PassengerFormControllers(passengerType: 'YOUTH', label: 'Joven ${i + 1} (12-14 años)');
      c.birthDate.text = '2013-04-10';
      _paxControllers.add(c);
    }
    for (int i = 0; i < _pax.children; i++) {
      final c = _PassengerFormControllers(passengerType: 'CHILD', label: 'Niño ${i + 1} (2-11 años)');
      c.birthDate.text = '2019-06-20';
      _paxControllers.add(c);
    }
    for (int i = 0; i < _pax.infants; i++) {
      final c = _PassengerFormControllers(passengerType: 'INFANT', label: 'Bebé ${i + 1} (<2 años)');
      c.birthDate.text = '2025-03-01';
      _paxControllers.add(c);
    }
  }

  @override
  void dispose() {
    if (_holdId != null && !_bookingCompleted) {
      BookingServices.liberarHoldVuelo(_holdId!, token: _tokenAlAbrir);
    }
    for (final c in _paxControllers) {
      c.dispose();
    }
    _contactEmailCtrl.dispose();
    _contactPhoneCtrl.dispose();
    _cardNumCtrl.dispose();
    _cardExpCtrl.dispose();
    _cardCvvCtrl.dispose();
    super.dispose();
  }

  double get _computedTotal {
    final map = _activeOption.pricePerPassengerType;
    if (map.isEmpty) return _activeOffer.totalPrice;
    final pAdult = map['ADULT'] ?? _activeOffer.totalPrice / (_pax.seatedTotal > 0 ? _pax.seatedTotal : 1);
    final pYouth = map['YOUTH'] ?? pAdult;
    final pChild = map['CHILD'] ?? pAdult;
    final pInfant = map['INFANT'] ?? 0.0;
    final sum = (_pax.adults * pAdult) + (_pax.youths * pYouth) + (_pax.children * pChild) + (_pax.infants * pInfant);
    return sum > 0 ? sum : _activeOffer.totalPrice;
  }

  bool get _esInternacional => DestinosCatalog.esViajeInternacional(_activeOffer.origen, _activeOffer.destino);

  /// Módulo 10 compartido (utils/cedula_ecuador.dart).
  bool _validarCedulaEC(String c) => cedulaValida(c);

  Future<void> _crearHoldYCargarAsientos() async {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    final ok = await AuthGuardDialog.ensureAuthenticated(context, isAuthenticated: auth.isAuthenticated);
    if (!ok || !mounted) return;
    if (!Provider.of<AuthProvider>(context, listen: false).isAuthenticated) return;

    Telemetria.registrar('checkout_started', 'vuelos');
    // ModalBloqueoCupo.jsx: cabina + mapa referencial + hold con Idempotency-Key
    // generada al abrir (un doble clic ya no crea dos holds). Si el usuario cierra
    // sin bloquear, no se avanza.
    final hold = await ModalBloqueoCupo.show(
      context,
      oferta: _activeOffer,
      pasajeros: _pax.toApiMap(),
      cabinaInicial: _activeOption.cabinClass,
      token: Provider.of<AuthProvider>(context, listen: false).token,
    );
    if (hold == null || !mounted) return;

    setState(() {
      _creatingHold = true;
      _errorMsg = null;
    });

    try {
      _activeOption = hold.cabina;
      _holdId = hold.holdId;
      _holdExpiresAt = hold.expiresAt;

      setState(() {
        _creatingHold = false;
        _step = 1;
        _loadingSeats = true;
      });

      await _cargarMapaAsientos();
    } catch (e) {
      if (mounted) {
        setState(() {
          _creatingHold = false;
          _loadingSeats = false;
          _errorMsg = e is ApiException ? e.userMessageConCodigo : 'No se pudo bloquear la tarifa: $e';
        });
      }
    }
  }

  /// Mapas de asientos de la cabina pagada, uno por tramo (contrato v2: cabins → rows → seats).
  Future<void> _cargarMapaAsientos() async {
    final tramos = _tramos;
    if (tramos.isEmpty) {
      if (mounted) setState(() => _loadingSeats = false);
      return;
    }
    if (mounted) setState(() => _loadingSeats = true);
    final respuestas = await Future.wait(tramos.map(
      (t) => BookingServices.obtenerMapaAsientos(_activeOffer.offerId, t.segmentId, holdId: _holdId, token: _tokenSesion),
    ));
    if (!mounted) return;
    setState(() {
      for (var i = 0; i < tramos.length; i++) {
        final seg = tramos[i].segmentId;
        final mapa = leerMapaAsientos(respuestas[i], cabinClass: _activeOption.cabinClass);
        _mapas[seg] = mapa;
        // Si algún asiento elegido ya no está libre, se quita de la selección.
        final libres = {for (final f in mapa.filas) for (final a in f.asientos) if (a.libre) a.numero};
        _elegidos[seg]?.removeWhere((n) => !libres.contains(n));
      }
      _loadingSeats = false;
    });
  }

  Future<void> _confirmarReservaFinal() async {
    for (final p in _paxControllers) {
      if (p.firstName.text.trim().length < 2 || p.lastName.text.trim().length < 2) {
        setState(() => _errorMsg = 'Completa nombre y apellido válido para ${p.label}.');
        return;
      }
      final doc = p.docNumber.text.trim();
      if (_esInternacional || p.docType == 'PASSPORT') {
        if (doc.length < 6) {
          setState(() => _errorMsg = 'El pasaporte de ${p.label} debe tener al menos 6 caracteres.');
          return;
        }
      } else if (p.docType == 'CEDULA') {
        if (!_validarCedulaEC(doc)) {
          setState(() => _errorMsg = 'La cédula ecuatoriana de ${p.label} no es válida (dígito verificador).');
          return;
        }
      } else if (doc.length < 5) {
        setState(() => _errorMsg = 'Ingresa un documento válido para ${p.label}.');
        return;
      }
      if (p.gender.isEmpty) {
        setState(() => _errorMsg = 'Selecciona el género de ${p.label}.');
        return;
      }
    }
    if (!RegExp(r'^\+?\d{7,15}$').hasMatch(_contactPhoneCtrl.text.replaceAll(RegExp(r'[\s().-]'), ''))) {
      setState(() => _errorMsg = 'Ingresa un teléfono de contacto válido (ej. +593990000000).');
      return;
    }

    if (!_contactEmailCtrl.text.contains('@')) {
      setState(() => _errorMsg = 'Ingresa un correo de contacto válido.');
      return;
    }

    Telemetria.registrar('payment_started', 'vuelos');
    setState(() {
      _submittingBooking = true;
      _errorMsg = null;
    });

    try {
      final token = Provider.of<AuthProvider>(context, listen: false).token;

      if (_asientosTodos.isNotEmpty && _holdId != null) {
        final seatsPayload = _asientosTodos;
        try {
          final lock = await BookingServices.bloquearAsientos(
            _activeOffer.offerId,
            _holdId!,
            seatsPayload,
            expiresAt: _holdExpiresAt,
            token: token,
          );
          // Si la aerolínea apartó el asiento, Booking rehace el bloqueo con un hold nuevo:
          // la compra debe ir con ese hold (con el viejo el servidor responde 410 RELEASED).
          final nuevoHold = lock?['holdId']?.toString();
          if (nuevoHold != null && nuevoHold.isNotEmpty && nuevoHold != _holdId) {
            _holdId = nuevoHold;
            _holdExpiresAt = lock?['expiresAt']?.toString() ?? _holdExpiresAt;
          }
        } on ApiException catch (e) {
          if (e.statusCode == 409) {
            // Otra persona lo tomó primero: se recarga el mapa y se pide elegir otro.
            await _cargarMapaAsientos();
            if (mounted) {
              setState(() {
                _submittingBooking = false;
                _errorMsg = 'Uno de los asientos que elegiste lo acaba de tomar otra persona. Elige otro asiento; no se realizó ningún cobro.';
              });
            }
            return;
          }
          rethrow;
        }
      }

      final payload = cuerpoReservaVueloV2(
        holdId: _holdId!,
        asientosPorTramo: {for (final e in _elegidos.entries) if (e.value.isNotEmpty) e.key: e.value.toList()},
        email: _contactEmailCtrl.text,
        telefono: _contactPhoneCtrl.text,
        pasajeros: [
          for (final p in _paxControllers)
            PasajeroVuelo(
              tipo: p.passengerType,
              nombres: p.firstName.text,
              apellidos: p.lastName.text,
              tipoDocumento: _esInternacional ? 'PASSPORT' : p.docType,
              numeroDocumento: p.docNumber.text,
              nacionalidad: p.nationality,
              fechaNacimiento: p.birthDate.text,
              genero: p.gender,
            ),
        ],
      );

      final claveReserva = _claveCompra.idempotencia(_holdId!);
      final Map<String, dynamic> resData;
      try {
        resData = await BookingServices.crearReservaVuelo(
          payload,
          claveReserva,
          token: token,
          correlationId: _claveCompra.correlacion(_holdId!),
        );
      } catch (e) {
        if (!esErrorDeRed(e) || !mounted) rethrow;
        // Sin red: la reserva se guarda con la MISMA clave y se envía sola al volver. Si el
        // precio bloqueado ya venció para entonces, el servidor la rechaza y se avisa con el motivo.
        await Provider.of<ColaReservas>(context, listen: false).encolar(
          tipo: 'vuelo',
          payload: payload,
          idempotencyKey: claveReserva,
          titulo: 'Vuelo ${_activeOffer.origen} ➔ ${_activeOffer.destino}',
        );
        setState(() {
          _submittingBooking = false;
          _errorMsg = 'Sin conexión estable. Guardamos tu reserva y se enviará sola al volver la red (no se cobrará dos veces). Si tu precio bloqueado vence antes, te avisaremos.';
        });
        return;
      }
      _claveCompra.reiniciar();

      _bookingCompleted = true;
      Telemetria.registrar('payment_succeeded', 'vuelos');
      Telemetria.registrar('booking_confirmed', 'vuelos');

      final dataObj = resData['data'] is Map ? Map<String, dynamic>.from(resData['data']) : resData;
      final resId = dataObj['bookingId']?.toString() ?? dataObj['id']?.toString() ?? 'VUE-${DateTime.now().millisecondsSinceEpoch}';
      final pnr = dataObj['pnr']?.toString() ?? dataObj['recordLocator']?.toString() ?? resId;

      final nuevaReserva = Reserva(
        id: resId,
        vertical: 'vuelos',
        servicioNombre: 'Vuelo ${_activeOffer.origen} ➔ ${_activeOffer.destino} (${_activeOffer.numeroVuelo})',
        proveedor: _activeOffer.airlineName,
        fecha: _activeOffer.fechaSalida,
        hora: _activeOffer.horaSalida,
        total: _computedTotal,
        estado: (dataObj['status'] ?? 'CONFIRMED').toString().toUpperCase(),
        voucherQr: 'BOOKING-VUELO-$pnr',
        pnr: pnr,
        fechaCreacion: DateTime.now(),
        fechaServicio: DateTime.tryParse(_activeOffer.fechaSalida) ?? DateTime.now().add(const Duration(days: 5)),
      );

      BookingServices.agregarReservaDirecta(nuevaReserva);

      if (!mounted) return;
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => VoucherQrScreen(reserva: nuevaReserva)),
      );
    } catch (e) {
      Telemetria.registrar('payment_failed', 'vuelos', {'error': e is ApiException ? '${e.statusCode} ${e.userMessage}' : 'error de conexión'});
      if (mounted) {
        setState(() {
          _submittingBooking = false;
          _errorMsg = e is ApiException ? mensajeFalloReservaVuelo(e) : 'No se pudo emitir la reserva de vuelo: $e';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final totalFinal = _computedTotal;

    return Scaffold(
      backgroundColor: BookingColors.backgroundLight,
      appBar: AppBar(
        backgroundColor: BookingColors.primaryBlue,
        iconTheme: const IconThemeData(color: Colors.white),
        title: Text(
          _step == 0 ? 'Resumen de vuelo (${_activeOffer.origen} ➔ ${_activeOffer.destino})' : 'Pasajeros y pago',
          style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 110),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (_errorMsg != null)
              Container(
                width: double.infinity,
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFFCE8E8),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: BookingColors.errorRed),
                ),
                child: Text(_errorMsg!, style: const TextStyle(color: BookingColors.errorRed, fontSize: 12)),
              ),
            if (_step == 0) ...[
              // Resumen del itinerario (ResumenViaje.jsx parity)
              Card(
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(_activeOffer.airlineName, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: BookingColors.primaryBlue)),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(color: const Color(0xFFE7F6EC), borderRadius: BorderRadius.circular(4)),
                            child: Text(_activeOption.fareBrand,
                                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: BookingColors.successGreen)),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Cabina ${_activeOption.cabinLabelEs} · ${_pax.resumenTexto}',
                        style: const TextStyle(fontSize: 12, color: BookingColors.textMuted),
                      ),
                      const Divider(height: 18),
                      if (_activeOffer.itineraries.isNotEmpty)
                        ..._activeOffer.itineraries.asMap().entries.map((entry) {
                          final idx = entry.key;
                          final it = entry.value;
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  idx == 0 ? 'Vuelo de Ida' : 'Vuelo de Regreso',
                                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: BookingColors.actionBlue),
                                ),
                                const SizedBox(height: 6),
                                ...it.segments.map((seg) => ListTile(
                                      dense: true,
                                      contentPadding: EdgeInsets.zero,
                                      leading: const Icon(Icons.flight, color: BookingColors.primaryBlue),
                                      title: Text(
                                          '${seg.originIata} (${extraerHoraIso(seg.departureAt)}) → ${seg.destinationIata} (${extraerHoraIso(seg.arrivalAt)})',
                                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                                      subtitle: Text(
                                        'Vuelo ${seg.flightNumber} · ${extraerFechaIso(seg.departureAt)} · ${seg.aircraft ?? "Jet comercial"}',
                                        style: const TextStyle(fontSize: 11),
                                      ),
                                    )),
                              ],
                            ),
                          );
                        })
                      else
                        Text(
                            '${_activeOffer.origen} (${_activeOffer.horaSalida}) → ${_activeOffer.destino} (${_activeOffer.horaLlegada}) · Vuelo ${_activeOffer.numeroVuelo}'),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),

              // Equipaje y reglas de tarifa
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Equipaje y condiciones de tarifa', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                      const SizedBox(height: 8),
                      Text('• Artículo personal debajo del asiento: ${_activeOption.personalItemIncluded ? "Incluido" : "No incluido"}'),
                      Text('• Equipaje de mano en cabina: ${_activeOption.carryOnIncluded} pieza(s)'),
                      Text('• Equipaje facturado en bodega: ${_activeOption.checkedBaggageIncluded} maleta(s)'),
                      Text('• Cambios: ${_activeOption.isChangeable ? "Permitidos" : "Con restricción"}'),
                      Text('• Reembolso: ${_activeOption.isRefundable ? "Reembolsable" : "No reembolsable"}'),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),

              if (_esInternacional)
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                      color: const Color(0xFFFFF8E1), borderRadius: BorderRadius.circular(8), border: Border.all(color: BookingColors.accentYellow)),
                  child: const Row(
                    children: [
                      Icon(Icons.public, color: Colors.orange),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Ruta internacional: todos los pasajeros requerirán Pasaporte vigente.',
                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                        ),
                      ),
                    ],
                  ),
                ),
            ] else ...[
              // Banner de Hold Activo
              Container(
                padding: const EdgeInsets.all(10),
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(
                  color: const Color(0xFFE7F6EC),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: BookingColors.successGreen),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.lock_clock, color: BookingColors.successGreen),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Tarifa bloqueada (Hold: $_holdId). Completa tus pasajeros para emitir tu PNR.',
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF0A5C2B)),
                      ),
                    ),
                  ],
                ),
              ),

              // Selección de Asientos (Seatmap)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text('Selección de asientos (Opcional)', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                          Text('${_selectedSeatNumbers.length} / ${_pax.seatedTotal}',
                              style: const TextStyle(color: BookingColors.actionBlue, fontWeight: FontWeight.bold)),
                        ],
                      ),
                      if (_tramos.length > 1) ...[
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          children: [
                            for (var i = 0; i < _tramos.length; i++)
                              ChoiceChip(
                                label: Text(
                                  '${_tramos[i].etiqueta}  (${_elegidos[_tramos[i].segmentId]?.length ?? 0}/${_pax.seatedTotal})',
                                  style: const TextStyle(fontSize: 12),
                                ),
                                selected: i == _tramo,
                                onSelected: (_) => setState(() => _tramo = i),
                              ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        const Text(
                          'Elige tu asiento en cada tramo: cada vuelo es un avión distinto.',
                          style: TextStyle(fontSize: 11.5, color: BookingColors.textMuted),
                        ),
                      ],
                      const SizedBox(height: 8),
                      if (_loadingSeats)
                        const Center(child: Padding(padding: EdgeInsets.all(12), child: CircularProgressIndicator()))
                      else if (_mapa.vacio)
                        const Text(
                          'La aerolínea asignará tus asientos automáticamente en check-in.',
                          style: TextStyle(fontSize: 12, color: BookingColors.textMuted),
                        )
                      else
                        MapaAsientosView(
                          mapa: _mapa,
                          seleccionados: _selectedSeatNumbers,
                          maximo: _pax.seatedTotal,
                          onToggle: (n) => setState(() {
                            if (_selectedSeatNumbers.contains(n)) {
                              _selectedSeatNumbers.remove(n);
                            } else if (_selectedSeatNumbers.length < _pax.seatedTotal) {
                              _selectedSeatNumbers.add(n);
                            } else if (_pax.seatedTotal == 1) {
                              // Con un solo pasajero, tocar otro asiento lo cambia.
                              _selectedSeatNumbers
                                ..clear()
                                ..add(n);
                            }
                          }),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),

              // Formulario de Pasajeros
              ..._paxControllers.map((p) => Card(
                    margin: const EdgeInsets.only(bottom: 12),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(p.label, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: BookingColors.primaryBlue)),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  controller: p.firstName,
                                  decoration: const InputDecoration(labelText: 'Nombres*', border: OutlineInputBorder(), isDense: true),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: TextField(
                                  controller: p.lastName,
                                  decoration: const InputDecoration(labelText: 'Apellidos*', border: OutlineInputBorder(), isDense: true),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Expanded(
                                flex: 2,
                                child: DropdownButtonFormField<String>(
                                  value: _esInternacional ? 'PASSPORT' : p.docType,
                                  decoration: const InputDecoration(labelText: 'Tipo Doc.', border: OutlineInputBorder(), isDense: true),
                                  items: [
                                    if (!_esInternacional) const DropdownMenuItem(value: 'CEDULA', child: Text('Cédula EC')),
                                    const DropdownMenuItem(value: 'PASSPORT', child: Text('Pasaporte')),
                                    if (!_esInternacional) const DropdownMenuItem(value: 'ID_CARD', child: Text('Otro ID')),
                                  ],
                                  onChanged: (v) {
                                    if (v != null) setState(() => p.docType = v);
                                  },
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                flex: 3,
                                child: TextField(
                                  controller: p.docNumber,
                                  decoration: const InputDecoration(labelText: 'Número documento*', border: OutlineInputBorder(), isDense: true),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          TextField(
                            controller: p.birthDate,
                            decoration: const InputDecoration(labelText: 'Fecha nacimiento (AAAA-MM-DD)*', border: OutlineInputBorder(), isDense: true),
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Expanded(
                                child: DropdownButtonFormField<String>(
                                  value: p.nationality,
                                  isExpanded: true,
                                  decoration: const InputDecoration(labelText: 'Nacionalidad*', border: OutlineInputBorder(), isDense: true),
                                  items: [
                                    for (final n in _nacionalidades.entries) DropdownMenuItem(value: n.key, child: Text(n.value, overflow: TextOverflow.ellipsis)),
                                  ],
                                  onChanged: (v) {
                                    if (v != null) setState(() => p.nationality = v);
                                  },
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: DropdownButtonFormField<String>(
                                  value: p.gender.isEmpty ? null : p.gender,
                                  isExpanded: true,
                                  hint: const Text('Elegir'),
                                  decoration: const InputDecoration(labelText: 'Género*', border: OutlineInputBorder(), isDense: true),
                                  items: const [
                                    DropdownMenuItem(value: 'F', child: Text('Femenino')),
                                    DropdownMenuItem(value: 'M', child: Text('Masculino')),
                                    DropdownMenuItem(value: 'X', child: Text('Otro')),
                                  ],
                                  onChanged: (v) {
                                    if (v != null) setState(() => p.gender = v);
                                  },
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  )),

              // Contacto y Pago
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Contacto y pago', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                      const SizedBox(height: 10),
                      TextField(
                        controller: _contactEmailCtrl,
                        keyboardType: TextInputType.emailAddress,
                        decoration: const InputDecoration(labelText: 'Correo electrónico para e-ticket*', border: OutlineInputBorder(), isDense: true),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: _contactPhoneCtrl,
                        keyboardType: TextInputType.phone,
                        decoration: const InputDecoration(labelText: 'Teléfono E.164 (ej. +593990000000)*', border: OutlineInputBorder(), isDense: true),
                      ),
                      const SizedBox(height: 12),
                      FormularioTarjeta(
                        numero: _cardNumCtrl,
                        vencimiento: _cardExpCtrl,
                        cvv: _cardCvvCtrl,
                        titularInicial: _paxControllers.isNotEmpty
                            ? '${_paxControllers.first.firstName.text} ${_paxControllers.first.lastName.text}'.trim()
                            : '',
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
      bottomSheet: Container(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        decoration: const BoxDecoration(
          color: Colors.white,
          boxShadow: [BoxShadow(color: Colors.black12, blurRadius: 8, offset: Offset(0, -2))],
        ),
        child: SafeArea(
          child: Row(
            children: [
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${_activeOption.fareBrand} · ${_pax.resumenTexto}', style: const TextStyle(fontSize: 11, color: BookingColors.textMuted)),
                    Text(
                      'US\$ ${totalFinal.toStringAsFixed(2)}',
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: BookingColors.primaryBlue),
                    ),
                    const Text('Tarifa total con tasas incluidas', style: TextStyle(fontSize: 10, color: BookingColors.successGreen)),
                  ],
                ),
              ),
              if (_step == 0)
                ElevatedButton(
                  onPressed: _creatingHold ? null : _crearHoldYCargarAsientos,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: BookingColors.actionBlue,
                    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                  ),
                  child: _creatingHold
                      ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                      : const Text('Continuar a reserva', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                )
              else
                ElevatedButton(
                  onPressed: _submittingBooking ? null : _confirmarReservaFinal,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: BookingColors.successGreen,
                    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                  ),
                  child: _submittingBooking
                      ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                      : const Text('Pagar y emitir PNR', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
