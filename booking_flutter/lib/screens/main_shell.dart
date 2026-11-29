import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollDirection;
import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:provider/provider.dart';
import '../providers/auth_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../theme/booking_colors.dart';
import '../services/actualizacion.dart';
import '../utils/pantalla.dart';
import '../widgets/aviso_actualizacion.dart';
import '../widgets/booking_footer.dart';
import '../widgets/chatbot_flotante.dart';
import 'catalogo/home_screen.dart';
import 'perfil/perfil_screen.dart';
import 'reservas/mis_reservas_screen.dart';
import 'perfil/facturas_screen.dart';

class MainShell extends StatefulWidget {
  final int initialIndex;
  const MainShell({super.key, this.initialIndex = 0});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> with WidgetsBindingObserver {
  bool _showCookieBanner = false;

  /// El chat se esconde mientras se baja por la página y vuelve al subir,
  /// para no tapar precios ni textos (patrón habitual de botón flotante en Android).
  bool _chatVisible = true;

  /// Pestaña activa de la barra inferior (solo en celular). Son de toda la app,
  /// no de una vertical: 0 Inicio · 1 Reservas · 2 Facturas · 3 Cuenta.
  /// (Estado de vuelo sigue en Cuenta y en el detalle de cada reserva de vuelo.)
  late int _tab = widget.initialIndex.clamp(0, 3);

  @override
  void initState() {
    super.initState();
    _checkCookies();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _revisarActualizacion());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Al volver a la app (estaba en segundo plano) se revisa otra vez.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _revisarActualizacion();
  }

  DateTime? _ultimaRevision;
  bool _avisoAbierto = false;

  /// Busca un APK más nuevo al abrir la app y al volver a ella (como mucho cada
  /// 15 minutos, salvo que la última fuera obligatoria y siga pendiente).
  Future<void> _revisarActualizacion() async {
    final ahora = DateTime.now();
    if (_avisoAbierto) return;
    if (_ultimaRevision != null && ahora.difference(_ultimaRevision!) < const Duration(minutes: 15)) return;
    _ultimaRevision = ahora;
    final nueva = await buscarActualizacion();
    if (nueva == null || !mounted) return;
    _avisoAbierto = true;
    await mostrarAvisoActualizacion(context, nueva);
    _avisoAbierto = false;
    // Si era obligatoria y vuelve sin haber instalado, se le pedirá de nuevo al regresar.
    if (nueva.obligatoria) _ultimaRevision = null;
  }

  /// Las pestañas que no son Inicio se crean al entrar y se destruyen al salir:
  /// así "Mis reservas" no sigue consultando al servidor en segundo plano.
  Widget _pestanaActual() {
    final conSesion = context.watch<AuthProvider>().isAuthenticated;
    switch (_tab) {
      case 1:
        return conSesion
            ? const MisReservasScreen(key: ValueKey('tab-reservas'))
            : const _PideSesion(titulo: 'Mis reservas', texto: 'Inicia sesión para ver tus reservas de alojamientos, vuelos, autos y atracciones.', icono: Icons.confirmation_number_outlined);
      case 2:
        return conSesion
            ? const FacturasScreen(key: ValueKey('tab-facturas'))
            : const _PideSesion(titulo: 'Facturas', texto: 'Inicia sesión para ver y descargar las facturas de tus compras.', icono: Icons.receipt_long_outlined);
      case 3:
        return const PerfilScreen(key: ValueKey('tab-perfil'));
      default:
        return const SizedBox.shrink();
    }
  }

  Future<void> _checkCookies() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!prefs.containsKey('booking_cookie_decision') && mounted) {
        await Future.delayed(const Duration(milliseconds: 500));
        if (mounted) setState(() => _showCookieBanner = true);
      }
    } catch (_) {}
  }

  Future<void> _saveCookieDecision(String value) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('booking_cookie_decision', value);
    } catch (_) {}
    if (mounted) setState(() => _showCookieBanner = false);
  }

  @override
  Widget build(BuildContext context) {
    final compacto = esCompacto(context);
    final enInicio = !compacto || _tab == 0;

    // fit: expand — sin esto, cuando Inicio está oculto la pila mide 0×0 y las otras
    // pestañas salían en blanco en el celular.
    final cuerpo = Stack(
      fit: StackFit.expand,
      children: [
        // Inicio se mantiene vivo (conserva búsqueda y desplazamiento al cambiar de pestaña).
        Offstage(
          offstage: !enInicio,
          child: TickerMode(
            enabled: enInicio,
            child: NotificationListener<UserScrollNotification>(
              onNotification: (n) {
                if (n.metrics.axis != Axis.vertical) return false;
                final mostrar = n.direction != ScrollDirection.reverse;
                if (compacto && mostrar != _chatVisible) setState(() => _chatVisible = mostrar);
                return false;
              },
              child: const HomeScreen(),
            ),
          ),
        ),
        if (!enInicio) Positioned.fill(child: _pestanaActual()),

        // Chat flotante: solo en Inicio, para no tapar reservas, formularios ni pagos.
        if (enInicio)
          AnimatedPositioned(
            duration: const Duration(milliseconds: 200),
            right: 16,
            bottom: (!compacto || _chatVisible) ? (_showCookieBanner ? (compacto ? 150 : 96) : 18) : -90,
            child: const ChatbotFlotante(),
          ),

        if (_showCookieBanner)
          Positioned(
            left: 12,
            right: 12,
            bottom: 12,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 780),
                child: _bannerCookies(compacto),
              ),
            ),
          ),
      ],
    );

    // Inicio no tiene AppBar: sin esto su cabecera se metía debajo de la barra de
    // estado del celular (hora, batería). Las otras pestañas tienen su propio AppBar.
    final cuerpoSeguro = AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: ColoredBox(
        color: BookingColors.primaryBlue,
        child: enInicio ? SafeArea(bottom: false, child: cuerpo) : cuerpo,
      ),
    );

    if (!compacto) return Scaffold(body: cuerpoSeguro);

    return Scaffold(
      body: cuerpoSeguro,
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        height: 64,
        backgroundColor: Colors.white,
        indicatorColor: BookingColors.actionBlue.withValues(alpha: 0.12),
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.search), selectedIcon: Icon(Icons.search, color: BookingColors.actionBlue), label: 'Inicio'),
          NavigationDestination(icon: Icon(Icons.confirmation_number_outlined), selectedIcon: Icon(Icons.confirmation_number, color: BookingColors.actionBlue), label: 'Reservas'),
          NavigationDestination(icon: Icon(Icons.receipt_long_outlined), selectedIcon: Icon(Icons.receipt_long, color: BookingColors.actionBlue), label: 'Facturas'),
          NavigationDestination(icon: Icon(Icons.person_outline), selectedIcon: Icon(Icons.person, color: BookingColors.actionBlue), label: 'Cuenta'),
        ],
      ),
    );
  }

  Widget _bannerCookies(bool compacto) {
    const texto = Text(
      'Usamos cookies esenciales para tu sesión y seguridad. Puedes configurar tus preferencias.',
      style: TextStyle(fontSize: 12, color: BookingColors.textDark),
    );
    final configurar = TextButton(
      onPressed: () => CookieConsentHelper.openPreferencesDialog(context).then((_) => _checkCookies()),
      child: const Text('Configurar', style: TextStyle(fontSize: 12)),
    );
    final esenciales = OutlinedButton(
      onPressed: () => _saveCookieDecision('essential'),
      child: const Text('Solo esenciales', style: TextStyle(fontSize: 12)),
    );
    final aceptar = ElevatedButton(
      onPressed: () => _saveCookieDecision('all'),
      style: ElevatedButton.styleFrom(backgroundColor: BookingColors.actionBlue),
      child: const Text('Aceptar todas', style: TextStyle(color: Colors.white, fontSize: 12)),
    );

    return Material(
      elevation: 10,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.grey.shade300),
        ),
        child: compacto
            ? Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.cookie_outlined, color: BookingColors.primaryBlue),
                      SizedBox(width: 8),
                      Expanded(child: texto),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(children: [
                    Expanded(child: esenciales),
                    const SizedBox(width: 8),
                    Expanded(child: aceptar),
                  ]),
                  Align(alignment: Alignment.centerLeft, child: configurar),
                ],
              )
            : Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                runSpacing: 8,
                children: [
                  const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.cookie_outlined, color: BookingColors.primaryBlue),
                      SizedBox(width: 8),
                      SizedBox(width: 320, child: texto),
                    ],
                  ),
                  Row(mainAxisSize: MainAxisSize.min, children: [configurar, esenciales, const SizedBox(width: 6), aceptar]),
                ],
              ),
      ),
    );
  }
}

/// Pestaña que necesita sesión, vista sin haber iniciado sesión.
class _PideSesion extends StatelessWidget {
  const _PideSesion({required this.titulo, required this.texto, required this.icono});
  final String titulo;
  final String texto;
  final IconData icono;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: BookingColors.backgroundLight,
      appBar: AppBar(
        automaticallyImplyLeading: false,
        backgroundColor: BookingColors.primaryBlue,
        foregroundColor: Colors.white,
        title: Text(titulo, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(icono, size: 56, color: BookingColors.textMuted),
            const SizedBox(height: 14),
            Text(texto, textAlign: TextAlign.center, style: const TextStyle(fontSize: 15)),
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              height: 48,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: BookingColors.actionBlue, foregroundColor: Colors.white),
                onPressed: () => Navigator.pushNamed(context, '/login'),
                child: const Text('Iniciar sesión', style: TextStyle(fontWeight: FontWeight.bold)),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}
