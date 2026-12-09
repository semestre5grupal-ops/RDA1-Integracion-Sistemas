import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'offline/cola_reservas.dart';
import 'offline/enviadores.dart';
import 'offline/estado_red.dart';
import 'providers/auth_provider.dart';
import 'services/api_client.dart';
import 'services/sesion_storage.dart';
import 'providers/currency_provider.dart';
import 'screens/admin/admin_screen.dart';
import 'screens/auth/login_screen.dart';
import 'screens/auth/register_screen.dart';
import 'screens/info/privacidad_screen.dart';
import 'screens/info/quiero_ser_proveedor_screen.dart';
import 'screens/info/terminos_screen.dart';
import 'screens/main_shell.dart';
import 'screens/perfil/facturas_screen.dart';
import 'screens/reservas/mis_reservas_screen.dart';
import 'screens/vuelos/estado_vuelo_screen.dart';
import 'theme/booking_theme.dart';
import 'widgets/banner_offline.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const BookingApp());
}

class BookingApp extends StatelessWidget {
  const BookingApp({super.key});

  static final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(
          create: (_) {
            final auth = AuthProvider()..initAuth();
            ApiClient.configureAuth(
              tokenProvider: () => auth.token,
              onRefreshToken: () => auth.renovarTokenSiAplica(),
              onUnauthorized: () async {
                await auth.purgarSesionPorExpiracion();
                // Se deja la pantalla principal debajo del login: al entrar de nuevo se vuelve a
                // ella (antes se borraba todo y al iniciar sesión quedaba la pantalla en negro).
                final nav = navigatorKey.currentState;
                if (nav == null || LoginScreen.abierto) return;
                nav.pushNamedAndRemoveUntil('/login', (r) => r.isFirst);
                final ctx = navigatorKey.currentContext;
                if (ctx != null) {
                  ScaffoldMessenger.maybeOf(ctx)?.showSnackBar(
                    const SnackBar(content: Text('Tu sesión expiró. Inicia sesión otra vez para continuar.')),
                  );
                }
              },
            );
            return auth;
          },
        ),
        ChangeNotifierProvider(create: (_) => CurrencyProvider()),
        // Reservas hechas sin conexión: se guardan cifradas y se envían al volver la red.
        ChangeNotifierProvider(
          create: (ctx) => ColaReservas(
            storage: SecureSesionStorage(),
            enviadores: enviadoresPorDefecto(),
            token: () => ctx.read<AuthProvider>().token,
          ),
        ),
        ChangeNotifierProvider(create: (ctx) => EstadoRed(cola: ctx.read<ColaReservas>())),
      ],
      child: MaterialApp(
        navigatorKey: navigatorKey,
        title: 'Booking.com | Viajes y Reservas',
        debugShowCheckedModeBanner: false,
        theme: BookingTheme.lightTheme,
        // El aviso de conexión queda arriba en todas las pantallas.
        builder: (context, child) => Column(children: [const BannerOffline(), Expanded(child: child ?? const SizedBox.shrink())]),
        home: const MainShell(),
        routes: {
          '/login': (context) => const LoginScreen(),
          '/register': (context) => const RegisterScreen(),
          '/reservas': (context) => const MisReservasScreen(),
          '/estado-vuelo': (context) => const EstadoVueloScreen(),
          '/facturas': (context) => const FacturasScreen(),
          '/privacidad': (context) => const PrivacidadScreen(),
          '/terminos': (context) => const TerminosScreen(),
          if (panelAdminVisible) '/admin': (context) => const AdminScreen(),
          '/ser-proveedor': (context) => const QuieroSerProveedorScreen(),
        },
      ),
    );
  }
}
