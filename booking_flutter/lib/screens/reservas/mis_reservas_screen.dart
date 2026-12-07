import 'dart:async';
import 'package:flutter/material.dart';
import '../../widgets/booking_search_loading_view.dart';
import 'package:provider/provider.dart';
import '../../models/reserva.dart';
import '../../providers/auth_provider.dart';
import '../../services/booking_services.dart';
import '../../theme/booking_colors.dart';
import '../auth/login_screen.dart';
import 'detalle_reserva_vuelo_screen.dart';
import '../../widgets/booking_footer.dart';
import '../../widgets/modal_cambio_fecha.dart';
import '../../widgets/modal_postventa.dart';

class MisReservasScreen extends StatefulWidget {
  const MisReservasScreen({super.key});

  @override
  State<MisReservasScreen> createState() => _MisReservasScreenState();
}

/// Botones «Cambiar fecha» y «Añadir equipaje» de vuelos: ocultos por ahora.
const bool _postventaExtraVisible = bool.fromEnvironment('POSTVENTA_EXTRA');

class _MisReservasScreenState extends State<MisReservasScreen> with WidgetsBindingObserver {
  bool _loading = true;

  /// Hay reservas en pantalla pero se están actualizando con el servidor.
  bool _actualizando = false;
  List<Reserva> _reservas = [];
  String _selectedVertical = 'todos'; // todos, alojamientos, vuelos, autos, atracciones
  String? _lastAuthKey;
  Timer? _pollTimer;
  bool _isPolling = false;
  final Set<String> _cancellingIds = {};

  // Filtros: texto (PNR, número de vuelo, ciudad o nombre) y estado.
  final TextEditingController _busquedaCtrl = TextEditingController();
  String _busqueda = '';
  String _estadoFiltro = 'todas'; // todas, proximas, pasadas, canceladas
  Map<String, List<String>> _numerosVuelo = {};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _startSilentPolling();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _pollTimer?.cancel();
    _busquedaCtrl.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      // Al volver a la app, sincronizar de inmediato
      _pollReservasSilencioso();
    }
  }

  void _startSilentPolling() {
    _pollTimer?.cancel();
    // Sondeo periódico cada 3.0s con mutex (_isPolling) para evitar sobreposición y carreras
    // Cada 20 s (antes 3 s): cada vuelta consulta las 4 verticales y el estado de cada
    // reserva activa; cada 3 s saturaba el servidor y gastaba la cuota de la base de datos.
    _pollTimer = Timer.periodic(const Duration(seconds: 20), (_) => _pollReservasSilencioso());
  }

  Future<void> _pollReservasSilencioso() async {
    if (_isPolling || !mounted) return;
    _isPolling = true;
    try {
      final auth = Provider.of<AuthProvider>(context, listen: false);
      final list = await BookingServices.getMisReservas(
        token: auth.token,
        email: auth.user?.email,
        cedula: auth.user?.cedula,
      );
      if (!mounted) return;

      // Reactividad tipo Composable (Android / React MisReservasPage.jsx):
      // Si la respuesta de red viene parcial o con menos reservas debido a latencia celular,
      // NUNCA eliminar ni hacer desaparecer las tarjetas ya mostradas en pantalla.
      // Se actualiza ÚNICAMENTE el estado de cada tarjeta in-place por su PNR/ID,
      // dejando las demás tarjetas 100% intactas, sin parpadeo ni recargas visuales.
      bool hayCambios = false;
      final actualizadas = List<Reserva>.from(_reservas);

      for (final incoming in list) {
        final idx = actualizadas.indexWhere((r) =>
            r.id == incoming.id ||
            (r.pnr != null && incoming.pnr != null && r.pnr == incoming.pnr) ||
            (incoming.pnr != null && r.id == incoming.pnr) ||
            (r.pnr != null && incoming.id == r.pnr));

        if (idx != -1) {
          final existing = actualizadas[idx];

          // Regla de Preservación Monotónica (Paridad frontend/MisReservasPage.jsx):
          // Si una reserva ya se encuentra CANCELLED o CONFIRMADO_ASISTIDO,
          // NUNCA se degrada a CONFIRMED por respuestas transitorias desfasadas.
          String finalStatus = incoming.estado;
          if (existing.esCancelada && !incoming.esCancelada) {
            finalStatus = 'CANCELLED';
          } else if (existing.esAsistido && !incoming.esAsistido) {
            finalStatus = existing.estado;
          }

          if (_esAloj(incoming)) {
            // Alojamientos: nombre, fechas y total salen del servidor, no de la copia local.
            final nueva = incoming.copyWithEstado(finalStatus);
            if (_distinta(existing, nueva)) {
              actualizadas[idx] = nueva;
              hayCambios = true;
            }
          } else if (existing.estado.toUpperCase() != finalStatus.toUpperCase()) {
            actualizadas[idx] = (_esAloj(incoming) ? incoming : existing).copyWithEstado(finalStatus);
            hayCambios = true;
          }
        } else {
          // Nueva reserva que no estaba previamente en la lista:
          actualizadas.insert(0, incoming);
          hayCambios = true;
        }
      }

      // Alojamientos que ya no vienen en la lista (de otra cuenta o inexistentes): fuera.
      final antes = actualizadas.length;
      actualizadas.removeWhere((r) => _esAloj(r) && !list.any((i) => _misma(r, i)));
      if (actualizadas.length != antes) hayCambios = true;

      // Si no hubo cambios de estado visibles, no disparamos setState (0 parpadeos)
      if (hayCambios && mounted) {
        setState(() {
          _reservas = actualizadas;
        });
      }
    } catch (_) {
      // Ignorar errores transitorios de red en el sondeo en segundo plano
    } finally {
      _isPolling = false;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final auth = Provider.of<AuthProvider>(context);
    final authKey = '${auth.isAuthenticated}|${auth.user?.email ?? ''}';
    if (_lastAuthKey != authKey) {
      _lastAuthKey = authKey;
      _loadReservas();
    }
  }

  Future<void> _loadReservas() async {
    if (!mounted) return;
    final auth = Provider.of<AuthProvider>(context, listen: false);
    // Sin sesión no hay nada que pedir: antes se quedaba cargando para siempre.
    if (!auth.isAuthenticated) {
      setState(() {
        _reservas = [];
        _loading = false;
      });
      return;
    }
    // Primero lo que este teléfono ya conoce (aparece al instante); luego se actualiza.
    final locales = await BookingServices.reservasConocidas();
    if (!mounted) return;
    setState(() {
      if (_reservas.isEmpty && locales.isNotEmpty) _reservas = locales;
      _loading = _reservas.isEmpty;
      _actualizando = true;
    });
    List<Reserva> list;
    try {
      list = await BookingServices.getMisReservas(
        token: auth.token,
        email: auth.user?.email,
        cedula: auth.user?.cedula,
        // Cada fuente aparece apenas responde: vuelos en ~1 s aunque autos tarde ~30 s.
        alAvanzar: (parcial) {
          if (!mounted) return;
          setState(() {
            _fusionar(parcial);
            if (_reservas.isNotEmpty) _loading = false;
          });
        },
      );
    } catch (_) {
      if (mounted) {
        setState(() {
          _loading = false;
          _actualizando = false;
        });
      }
      return;
    }
    if (mounted) {
      setState(() {
        _fusionar(list, completa: true);
        _loading = false;
        _actualizando = false;
      });
      _cargarNumerosVuelo(auth.token);
    }
  }

  /// Fusión: preserva las tarjetas visibles y nunca degrada cancelada/asistida.
  /// [completa]: la lista final (todas las fuentes respondieron); solo entonces se
  /// quitan los alojamientos que el servidor ya no tiene.
  void _fusionar(List<Reserva> list, {bool completa = false}) {
    final actualizadas = List<Reserva>.from(_reservas);
    for (final incoming in list) {
      final idx = actualizadas.indexWhere((r) =>
          r.id == incoming.id ||
          (r.pnr != null && incoming.pnr != null && r.pnr == incoming.pnr) ||
          (incoming.pnr != null && r.id == incoming.pnr) ||
          (r.pnr != null && incoming.id == r.pnr));
      if (idx != -1) {
        final existing = actualizadas[idx];
        String finalStatus = incoming.estado;
        if (existing.esCancelada && !incoming.esCancelada) {
          finalStatus = 'CANCELLED';
        } else if (existing.esAsistido && !incoming.esAsistido) {
          finalStatus = existing.estado;
        }
        actualizadas[idx] = (_esAloj(incoming) ? incoming : existing).copyWithEstado(finalStatus);
      } else {
        actualizadas.add(incoming);
      }
    }
    if (completa) actualizadas.removeWhere((r) => _esAloj(r) && !list.any((i) => _misma(r, i)));
    actualizadas.sort((a, b) => b.fechaCreacion.compareTo(a.fechaCreacion));
    _reservas = actualizadas.isNotEmpty ? actualizadas : list;
  }

  /// Números de vuelo (la lista no los trae): se piden en segundo plano para buscar por ellos.
  Future<void> _cargarNumerosVuelo(String? token) async {
    final mapa = await BookingServices.numerosDeVuelo(_reservas, token: token);
    if (mounted && mapa.length != _numerosVuelo.length) setState(() => _numerosVuelo = mapa);
  }

  static String _normalizar(String t) => t.toUpperCase().replaceAll(RegExp(r'[\s\-_./]'), '');

  bool _coincideBusqueda(Reserva r) {
    final q = _normalizar(_busqueda);
    if (q.isEmpty) return true;
    final campos = [r.pnr ?? '', r.id, r.servicioNombre, r.proveedor ?? '', ...?_numerosVuelo[r.id]];
    return campos.any((c) => _normalizar(c).contains(q));
  }

  bool _coincideEstado(Reserva r) {
    final hoy = DateTime.now();
    switch (_estadoFiltro) {
      case 'proximas':
        return !r.esCancelada && !r.fechaServicio.isBefore(DateTime(hoy.year, hoy.month, hoy.day));
      case 'pasadas':
        return !r.esCancelada && r.fechaServicio.isBefore(DateTime(hoy.year, hoy.month, hoy.day));
      case 'canceladas':
        return r.esCancelada;
      default:
        return true;
    }
  }

  void _avisar(String mensaje, {bool ok = true}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(mensaje), backgroundColor: ok ? BookingColors.successGreen : BookingColors.errorRed),
    );
  }

  /// Postventa de vuelos (ModalPostventa.jsx): check-in, equipaje o cancelación
  /// con cotización. Tras el éxito se recarga la lista, igual que React recarga
  /// la reserva en vez de parchear el estado a mano.
  Future<void> _postventaVuelo(Reserva r, TipoPostventa tipo) async {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    final res = await ModalPostventa.show(context, tipo: tipo, bookingId: r.id, pnr: r.pnr ?? r.id, token: auth.token);
    if (res == null || !mounted) return;
    _avisar(res.mensaje);
    _loadReservas();
  }

  Future<void> _cambiarFechaVuelo(Reserva r) async {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    final res = await ModalCambioFecha.show(context, bookingId: r.id, pnr: r.pnr ?? r.id, token: auth.token);
    if (res == null || !mounted) return;
    _avisar(res.mensaje);
    _loadReservas();
  }

  Future<void> _confirmarCancelacion(Reserva r) async {
    final cancelKey = (r.pnr != null && r.pnr!.isNotEmpty) ? r.pnr! : r.id;
    // Si ya está cancelándose, evitar doble invocación
    if (_cancellingIds.contains(r.id) || _cancellingIds.contains(cancelKey)) return;

    // Vuelos: el backend exige el quoteId de /cancellation-quote (CancelBookingRequestDto).
    if (r.vertical.toLowerCase().contains('vuelo')) {
      return _postventaVuelo(r, TipoPostventa.cancelar);
    }
    final reasonCtrl = TextEditingController(text: 'Cambio de planes de viaje');
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Cancelar reserva', style: TextStyle(fontWeight: FontWeight.bold)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('¿Seguro que deseas cancelar "${r.servicioNombre}" (PNR: ${r.pnr ?? r.id})?'),
            const SizedBox(height: 10),
            TextField(
              controller: reasonCtrl,
              decoration: const InputDecoration(
                labelText: 'Motivo de cancelación',
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Mantener reserva')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: BookingColors.errorRed),
            child: const Text('Sí, cancelar', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );

    if (confirm != true || !mounted) return;

    // Desactivar inmediatamente el botón y actualizar estado optimista a CANCELLED
    setState(() {
      _cancellingIds.add(r.id);
      _cancellingIds.add(cancelKey);
      final idx = _reservas.indexWhere((item) =>
          item.id == r.id ||
          item.id == cancelKey ||
          (item.pnr != null && item.pnr == cancelKey) ||
          (r.pnr != null && item.pnr == r.pnr));
      if (idx != -1) {
        _reservas[idx] = _reservas[idx].copyWithEstado('CANCELLED');
      }
    });

    final auth = Provider.of<AuthProvider>(context, listen: false);
    bool ok = false;
    try {
      ok = await BookingServices.cancelarReserva(
        r.id,
        r.vertical,
        pnr: r.pnr,
        token: auth.token,
        reason: reasonCtrl.text.trim().isNotEmpty ? reasonCtrl.text.trim() : 'Cancelación cliente',
      );
    } catch (_) {
      ok = false;
    } finally {
      if (mounted) {
        setState(() {
          _cancellingIds.remove(r.id);
          _cancellingIds.remove(cancelKey);
        });
      }
    }

    if (!mounted) return;
    if (!ok) {
      // No se canceló: se devuelve la tarjeta a su estado real (no se muestra "cancelada").
      setState(() {
        final idx = _reservas.indexWhere((item) => item.id == r.id);
        if (idx != -1) _reservas[idx] = _reservas[idx].copyWithEstado(r.estado);
      });
    }
    ScaffoldMessenger.of(context).clearSnackBars();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(ok ? 'Reserva cancelada correctamente.' : 'No se pudo cancelar. Tu reserva sigue activa; intenta de nuevo en unos minutos.'),
        backgroundColor: ok ? BookingColors.successGreen : BookingColors.errorRed,
      ),
    );
    _pollReservasSilencioso();
  }

  /// Orden por fecha del viaje: la más lejana en el futuro primero y las pasadas al final.
  List<Reserva> get _filteredReservas => _reservas
      .where((r) => _selectedVertical == 'todos' || r.vertical.toLowerCase().contains(_selectedVertical))
      .where(_coincideEstado)
      .where(_coincideBusqueda)
      .toList()
    ..sort((a, b) {
      final f = b.fechaServicio.compareTo(a.fechaServicio);
      return f != 0 ? f : b.fechaCreacion.compareTo(a.fechaCreacion);
    });

  bool get _hayFiltros => _busqueda.trim().isNotEmpty || _estadoFiltro != 'todas';

  IconData _verticalIcon(String v) {
    final l = v.toLowerCase();
    if (l.contains('vuelo')) return Icons.flight;
    if (l.contains('auto')) return Icons.directions_car;
    if (l.contains('alojamiento')) return Icons.hotel;
    return Icons.attractions;
  }

  String _verticalLabel(String v) {
    final l = v.toLowerCase();
    if (l.contains('vuelo')) return 'Vuelo';
    if (l.contains('auto')) return 'Auto';
    if (l.contains('alojamiento')) return 'Alojamiento';
    return 'Atracción';
  }

  @override
  Widget build(BuildContext context) {
    final auth = Provider.of<AuthProvider>(context);
    final list = _filteredReservas;

    return Scaffold(
      backgroundColor: BookingColors.backgroundLight,
      appBar: AppBar(
        backgroundColor: BookingColors.primaryBlue,
        iconTheme: const IconThemeData(color: Colors.white),
        title: const Text('Mis Reservas y Viajes', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 17)),
        actions: [
          IconButton(
            tooltip: 'Actualizar',
            icon: const Icon(Icons.refresh),
            onPressed: _loadReservas,
          ),
        ],
      ),
      body: Column(
        children: [
          if (!auth.isAuthenticated)
            Container(
              width: double.infinity,
              color: const Color(0xFFFFF8E1),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Row(
                children: [
                  const Icon(Icons.info_outline, color: BookingColors.primaryBlue, size: 20),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'Inicia sesión para sincronizar tus reservas de alojamientos y historial completo.',
                      style: TextStyle(fontSize: 12),
                    ),
                  ),
                  TextButton(
                    onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const LoginScreen())),
                    child: const Text('Entrar'),
                  ),
                ],
              ),
            ),

          // Filtros por categoría vertical
          Container(
            color: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  ...[
                    {'key': 'todos', 'label': 'Todos'},
                    {'key': 'alojamientos', 'label': 'Alojamientos'},
                    {'key': 'vuelos', 'label': 'Vuelos'},
                    {'key': 'autos', 'label': 'Autos'},
                    {'key': 'atracciones', 'label': 'Atracciones'},
                  ].map((item) {
                    final sel = _selectedVertical == item['key'];
                    return Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ChoiceChip(
                        label: Text(item['label']!, style: TextStyle(fontSize: 12, color: sel ? Colors.white : BookingColors.textDark)),
                        selected: sel,
                        selectedColor: BookingColors.actionBlue,
                        onSelected: (_) => setState(() => _selectedVertical = item['key']!),
                      ),
                    );
                  }),
                ],
              ),
            ),
          ),

          // Búsqueda y estado
          Container(
            color: Colors.white,
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
            child: Column(
              children: [
                TextField(
                  key: const Key('buscar-reserva'),
                  controller: _busquedaCtrl,
                  textInputAction: TextInputAction.search,
                  decoration: InputDecoration(
                    isDense: true,
                    prefixIcon: const Icon(Icons.search, size: 20),
                    hintText: _selectedVertical == 'vuelos' ? 'Nº de vuelo (AC-1401), PNR o ciudad' : 'Buscar por PNR, nº de vuelo o nombre',
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                    suffixIcon: _busqueda.isEmpty
                        ? null
                        : IconButton(
                            tooltip: 'Borrar',
                            icon: const Icon(Icons.close, size: 18),
                            onPressed: () => setState(() {
                              _busquedaCtrl.clear();
                              _busqueda = '';
                            }),
                          ),
                  ),
                  onChanged: (v) => setState(() => _busqueda = v),
                ),
                const SizedBox(height: 6),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final e in const [('todas', 'Todas'), ('proximas', 'Próximas'), ('pasadas', 'Pasadas'), ('canceladas', 'Canceladas')])
                        Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: FilterChip(
                            key: Key('estado-${e.$1}'),
                            label: Text(e.$2, style: const TextStyle(fontSize: 12)),
                            selected: _estadoFiltro == e.$1,
                            showCheckmark: false,
                            visualDensity: VisualDensity.compact,
                            onSelected: (_) => setState(() => _estadoFiltro = e.$1),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          if (_actualizando && !_loading) const LinearProgressIndicator(minHeight: 2),
          Expanded(
            child: _loading
                // En vez de solo un círculo girando: mensajes que cambian por vertical,
                // para que se note que está trabajando mientras responden los socios.
                ? const BookingSearchLoadingView(
                    frases: [
                      'Cargando tus destinos…',
                      'Revisando tus hospedajes…',
                      'Consultando tus vuelos con las aerolíneas…',
                      'Buscando tus autos reservados…',
                      'Reuniendo tus entradas a atracciones…',
                      'Casi listo, ordenando tus viajes…',
                    ],
                    subtitulo: 'Estamos reuniendo tus reservas de alojamientos, vuelos, autos y atracciones',
                  )
                : RefreshIndicator(
                    onRefresh: _loadReservas,
                    child: list.isEmpty
                        ? ListView(
                            children: [
                              const SizedBox(height: 90),
                              const Icon(Icons.confirmation_number_outlined, size: 60, color: BookingColors.textMuted),
                              const SizedBox(height: 12),
                              Center(
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 24),
                                  child: Text(
                                    _hayFiltros ? 'Ninguna reserva coincide con la búsqueda o el filtro.' : 'No tienes reservas en esta categoría.',
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: BookingColors.textMuted),
                                  ),
                                ),
                              ),
                              if (_hayFiltros)
                                Center(
                                  child: TextButton(
                                    onPressed: () => setState(() {
                                      _busquedaCtrl.clear();
                                      _busqueda = '';
                                      _estadoFiltro = 'todas';
                                    }),
                                    child: const Text('Quitar filtros'),
                                  ),
                                ),
                              const SizedBox(height: 80),
                              const BookingFooter(),
                            ],
                          )
                        : ListView.builder(
                            padding: const EdgeInsets.all(14),
                            itemCount: list.length + 1,
                            itemBuilder: (_, i) {
                              if (i == list.length) {
                                return const Padding(
                                  padding: EdgeInsets.only(top: 20),
                                  child: BookingFooter(),
                                );
                              }
                              return _buildReservaCard(list[i]);
                            },
                          ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildReservaCard(Reserva r) {
    final isVuelo = r.vertical.toLowerCase().contains('vuelo');
    final canCheckIn = isVuelo && !r.esCancelada && !r.esAsistido;
    // Ajustes de textos largos SOLO en tarjetas de alojamiento; las demás
    // verticales conservan exactamente su diseño original.
    final aloj = r.vertical.toLowerCase().contains('alojamiento');
    final statusColor = r.esCancelada
        ? BookingColors.errorRed
        : (r.esAsistido ? const Color(0xFF15803D) : BookingColors.successGreen);
    final statusBg = r.esCancelada
        ? BookingColors.errorRed.withValues(alpha: 0.12)
        : (r.esAsistido ? const Color(0xFFDCFCE7) : BookingColors.successGreen.withValues(alpha: 0.12));

    return Card(
      margin: const EdgeInsets.only(bottom: 14),
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10), side: BorderSide(color: Colors.grey.shade200)),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                _ajustable(
                  aloj,
                  Row(
                    children: [
                      Icon(_verticalIcon(r.vertical), size: 18, color: BookingColors.primaryBlue),
                      const SizedBox(width: 6),
                      _ajustable(
                        aloj,
                        Text(
                          _verticalLabel(r.vertical).toUpperCase(),
                          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: BookingColors.primaryBlue),
                        ),
                      ),
                    ],
                  ),
                ),
                if (aloj) const SizedBox(width: 8),
                // En alojamiento, estados largos ("Check-in Realizado (Sí asistió)") se
                // parten en dos líneas dentro del chip en vez de salirse de la tarjeta.
                _ajustable(
                  aloj,
                  Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                  decoration: BoxDecoration(
                    color: statusBg,
                    borderRadius: BorderRadius.circular(5),
                    border: Border.all(color: statusColor.withValues(alpha: 0.35)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (r.esAsistido) ...[
                        const Icon(Icons.check_circle_rounded, size: 13, color: Color(0xFF15803D)),
                        const SizedBox(width: 4),
                      ],
                      _ajustable(
                        aloj,
                        Text(
                          r.estadoDisplay,
                          style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: statusColor),
                        ),
                      ),
                    ],
                  ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(r.servicioNombre, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: BookingColors.textDark)),
            if (r.esAsistido) ...[
              const SizedBox(height: 3),
              Row(
                children: [
                  const Icon(Icons.verified, size: 13, color: Color(0xFF15803D)),
                  const SizedBox(width: 4),
                  _ajustable(
                    aloj,
                    expandir: true,
                    Text(
                      r.vertical.contains('auto')
                          ? '• Llaves entregadas (Servicio en curso)'
                          : '• Asistencia confirmada (Sí asistió)',
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF15803D)),
                    ),
                  ),
                ],
              ),
            ],
            if (r.proveedor != null && r.proveedor!.isNotEmpty) Text(r.proveedor!, style: const TextStyle(fontSize: 12, color: BookingColors.textMuted)),
            const SizedBox(height: 6),
            Row(
              children: [
                const Icon(Icons.confirmation_number_outlined, size: 14, color: BookingColors.actionBlue),
                const SizedBox(width: 4),
                _ajustable(
                  aloj,
                  expandir: true,
                  Text('PNR / Código: ${r.pnr ?? r.id}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, fontFamily: 'monospace')),
                ),
              ],
            ),
            if (isVuelo && (_numerosVuelo[r.id]?.isNotEmpty ?? false)) ...[
              const SizedBox(height: 3),
              Row(
                children: [
                  const Icon(Icons.flight_takeoff, size: 14, color: BookingColors.actionBlue),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text('Vuelo ${_numerosVuelo[r.id]!.join(' · ')}',
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600), overflow: TextOverflow.ellipsis),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 4),
            Text(
              r.checkin != null && r.checkout != null
                  ? 'Del ${r.checkin} al ${r.checkout}'
                  : 'Fecha: ${r.fecha}${r.hora != null && r.hora!.isNotEmpty ? " · ${r.hora}" : ""}',
              style: const TextStyle(fontSize: 12, color: BookingColors.textMuted),
            ),
            const Divider(height: 18),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Total pagado (incl. IVA)', style: TextStyle(fontSize: 10, color: BookingColors.textMuted)),
                    Text(
                      'US\$ ${r.total.toStringAsFixed(2)}',
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: BookingColors.primaryBlue),
                    ),
                  ],
                ),
                const SizedBox(width: 12),
                Flexible(
                  child: Wrap(
                    alignment: WrapAlignment.end,
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      if (isVuelo)
                        OutlinedButton.icon(
                          onPressed: () {
                            Navigator.push(context, MaterialPageRoute(builder: (_) => DetalleReservaVueloScreen(reserva: r)));
                          },
                          icon: const Icon(Icons.airplane_ticket_outlined, size: 16),
                          label: const Text('Boletos / Pase', style: TextStyle(fontSize: 12)),
                        ),
                      // Cambiar fecha y añadir equipaje quedan ocultos hasta probarlos con las 5 aerolíneas.
                      if (_postventaExtraVisible && isVuelo && !r.esCancelada && !r.esAsistido) ...[
                        OutlinedButton.icon(
                          onPressed: () => _cambiarFechaVuelo(r),
                          icon: const Icon(Icons.event_repeat, size: 16),
                          label: const Text('Cambiar fecha', style: TextStyle(fontSize: 12)),
                        ),
                        OutlinedButton.icon(
                          onPressed: () => _postventaVuelo(r, TipoPostventa.equipaje),
                          icon: const Icon(Icons.luggage_outlined, size: 16),
                          label: const Text('Añadir equipaje', style: TextStyle(fontSize: 12)),
                        ),
                      ],
                      if (canCheckIn)
                        ElevatedButton(
                          onPressed: () => _postventaVuelo(r, TipoPostventa.checkin),
                          style: ElevatedButton.styleFrom(backgroundColor: BookingColors.actionBlue),
                          child: const Text('Check-in', style: TextStyle(color: Colors.white, fontSize: 12)),
                        ),
                    ],
                  ),
                ),
              ],
            ),
            if (r.esCancelada) ...[
              Container(
                margin: const EdgeInsets.only(top: 8),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: const Color(0xFFFEF2F2),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: const Color(0xFFFECACA)),
                ),
                child: const Row(
                  children: [
                    Icon(Icons.cancel_outlined, size: 16, color: BookingColors.errorRed),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Esta reserva se encuentra cancelada.',
                        style: TextStyle(fontSize: 11, color: BookingColors.errorRed, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
              ),
            ] else if (r.esAsistido) ...[
              Container(
                margin: const EdgeInsets.only(top: 8),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: const Color(0xFFF0FDF4),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: const Color(0xFFBBF7D0)),
                ),
                child: const Row(
                  children: [
                    Icon(Icons.check_circle_outline, size: 16, color: Color(0xFF15803D)),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Check-in realizado / Asistencia confirmada. Servicio en curso. La cancelación no aplica una vez iniciado o completado el servicio.',
                        style: TextStyle(fontSize: 11, color: Color(0xFF15803D), fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
              ),
            ] else ...[
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      r.cancelable
                          ? 'Elegible para cancelación gratuita.'
                          : 'Ventana de cancelación expirada (${r.vertical.contains("alojamiento") ? "48h" : "24h"} previas).',
                      style: TextStyle(fontSize: 11, color: r.cancelable ? BookingColors.successGreen : BookingColors.textMuted),
                    ),
                  ),
                  if (r.cancelable)
                    TextButton(
                      onPressed: () => _confirmarCancelacion(r),
                      child: const Text('Cancelar reserva', style: TextStyle(color: BookingColors.errorRed, fontSize: 12, fontWeight: FontWeight.bold)),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// En tarjetas de alojamiento envuelve [child] en Flexible/Expanded para que el
  /// texto se parta en líneas; en las demás verticales devuelve [child] intacto.
  Widget _ajustable(bool aloj, Widget child, {bool expandir = false}) {
    if (!aloj) return child;
    return expandir ? Expanded(child: child) : Flexible(child: child);
  }

  bool _esAloj(Reserva r) => r.vertical.toLowerCase().contains('alojamiento');

  /// Misma reserva por id o código (mismo criterio que la fusión de arriba).
  bool _misma(Reserva r, Reserva i) =>
      r.id == i.id || (r.pnr != null && i.pnr != null && r.pnr == i.pnr) || (i.pnr != null && r.id == i.pnr) || (r.pnr != null && i.id == r.pnr);

  bool _distinta(Reserva a, Reserva b) =>
      a.estado.toUpperCase() != b.estado.toUpperCase() ||
      a.servicioNombre != b.servicioNombre ||
      a.total != b.total ||
      a.fecha != b.fecha ||
      a.checkout != b.checkout ||
      a.proveedor != b.proveedor;
}
