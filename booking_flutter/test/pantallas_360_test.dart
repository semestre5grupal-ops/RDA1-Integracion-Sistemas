import 'package:booking_flutter/providers/auth_provider.dart';
import 'package:booking_flutter/providers/currency_provider.dart';
import 'package:booking_flutter/screens/auth/login_screen.dart';
import 'package:booking_flutter/screens/auth/register_screen.dart';
import 'package:booking_flutter/screens/info/privacidad_screen.dart';
import 'package:booking_flutter/screens/info/quiero_ser_proveedor_screen.dart';
import 'package:booking_flutter/screens/info/terminos_screen.dart';
import 'package:booking_flutter/screens/search/alojamientos_search_screen.dart';
import 'package:booking_flutter/screens/search/atracciones_search_screen.dart';
import 'package:booking_flutter/screens/search/autos_search_screen.dart';
import 'package:booking_flutter/screens/search/vuelos_search_screen.dart';
import 'package:booking_flutter/screens/vuelos/estado_vuelo_screen.dart';
import 'package:booking_flutter/services/sesion_storage.dart';
import 'package:booking_flutter/widgets/formulario_tarjeta.dart';
import 'package:booking_flutter/widgets/booking_search_loading_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Abre cada pantalla en un celular de 360 px. La letra de pruebas es más ancha
/// que la real (parecido a tener la letra del sistema agrandada), así que si algo
/// se desborda aquí, en un celular con letra grande también se corta.
void main() {
  final hoy = DateTime(2026, 12, 2);
  final pantallas = <String, Widget Function()>{
    'Iniciar sesión': () => const LoginScreen(),
    'Registro': () => const RegisterScreen(),
    'Estado de vuelo': () => const EstadoVueloScreen(),
    'Ser proveedor': () => const QuieroSerProveedorScreen(),
    'Términos': () => const TerminosScreen(),
    'Privacidad': () => const PrivacidadScreen(),
    'Búsqueda de alojamientos': () => AlojamientosSearchScreen(initialDestino: 'Quito', initialCheckIn: hoy, initialCheckOut: hoy.add(const Duration(days: 2))),
    'Búsqueda de vuelos': () => VuelosSearchScreen(originIata: 'UIO', destinationIata: 'GYE', departureDate: hoy),
    'Búsqueda de autos': () => AutosSearchScreen(initialLocation: 'Quito', initialPickupDate: hoy, initialDropoffDate: hoy.add(const Duration(days: 3))),
    'Búsqueda de atracciones': () => AtraccionesSearchScreen(initialQuery: 'Quito', initialDate: hoy),
    'Formulario de pago': () => const Scaffold(body: SingleChildScrollView(padding: EdgeInsets.all(16), child: FormularioTarjeta(titularInicial: 'Alejandro Flores', nota: 'La tarjeta queda como garantía; el alojamiento gestiona el cobro.'))),
    'Carga de Mis reservas': () => const Scaffold(body: BookingSearchLoadingView(frases: ['Cargando tus destinos…'], subtitulo: 'Estamos reuniendo tus reservas de alojamientos, vuelos, autos y atracciones')),
  };

  for (final e in pantallas.entries) {
    testWidgets('${e.key} cabe en 360 px', (t) async {
      SharedPreferences.setMockInitialValues({});
      final original = FlutterError.onError;
      FlutterError.onError = (d) {
        if (d.exception.runtimeType.toString().contains('NetworkImageLoadException')) return;
        // Aviso de Flutter cuando una carga termina después de cerrar la pantalla (aquí la
        // cerramos a propósito al final de cada prueba). No es un problema de diseño.
        if (d.exceptionAsString().contains("deactivated widget's ancestor")) return;
        original?.call(d);
      };
      addTearDown(() => FlutterError.onError = original);
      t.view.physicalSize = const Size(360, 760);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => AuthProvider(storage: MemorySesionStorage())),
          ChangeNotifierProvider(create: (_) => CurrencyProvider()),
        ],
        child: MaterialApp(home: e.value()),
      ));
      for (var i = 0; i < 6; i++) {
        await t.pump(const Duration(milliseconds: 500));
      }
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 30));
    });
  }
}
