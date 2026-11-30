import 'package:booking_flutter/providers/auth_provider.dart';
import 'package:booking_flutter/providers/currency_provider.dart';
import 'package:booking_flutter/screens/main_shell.dart';
import 'package:booking_flutter/services/sesion_storage.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Celular de 360×760 con barra de estado de 24 px, como el de las pruebas reales.
Future<void> _abrir(WidgetTester t) async {
  // Las fotos vienen de internet y en pruebas no hay red: se ignoran esos errores,
  // pero cualquier desborde de diseño ("overflowed") sí hace fallar la prueba.
  final original = FlutterError.onError;
  FlutterError.onError = (d) {
    if (d.exception.runtimeType.toString().contains('NetworkImageLoadException')) return;
    original?.call(d);
  };
  addTearDown(() => FlutterError.onError = original);
  SharedPreferences.setMockInitialValues({'booking_cookie_decision': 'all'});
  t.view.physicalSize = const Size(360, 760);
  t.view.devicePixelRatio = 1;
  t.view.padding = const FakeViewPadding(top: 24);
  t.view.viewPadding = const FakeViewPadding(top: 24);
  addTearDown(t.view.reset);
  await t.pumpWidget(MultiProvider(
    providers: [
      ChangeNotifierProvider(create: (_) => AuthProvider(storage: MemorySesionStorage())),
      ChangeNotifierProvider(create: (_) => CurrencyProvider()),
    ],
    child: MaterialApp(
      routes: {'/login': (_) => const Scaffold(body: Text('PANTALLA LOGIN'))},
      home: const MainShell(),
    ),
  ));
  await t.pump(const Duration(milliseconds: 300));
}

void main() {
  testWidgets('la cabecera de Inicio queda debajo de la barra de estado', (t) async {
    await _abrir(t);
    final logo = t.getTopLeft(find.text('Booking.com').first);
    expect(logo.dy, greaterThanOrEqualTo(24));
  });

  testWidgets('las 4 pestañas son de toda la app y ninguna sale en blanco', (t) async {
    await _abrir(t);
    for (final p in ['Inicio', 'Reservas', 'Facturas', 'Cuenta']) {
      expect(find.text(p), findsWidgets);
    }
    expect(find.text('Estado vuelo'), findsNothing);

    await t.tap(find.text('Reservas'));
    await t.pump(const Duration(milliseconds: 300));
    expect(find.text('Mis reservas'), findsOneWidget);
    expect(find.textContaining('alojamientos, vuelos, autos y atracciones'), findsOneWidget);
    // El contenido ocupa la pantalla (antes la pila medía 0×0 y quedaba en blanco).
    expect(t.getSize(find.byType(Scaffold).last).height, greaterThan(500));

    await t.tap(find.text('Facturas'));
    await t.pump(const Duration(milliseconds: 300));
    expect(find.textContaining('facturas de tus compras'), findsOneWidget);

    await t.tap(find.text('Cuenta'));
    await t.pump(const Duration(milliseconds: 300));
    expect(find.text('Mi Cuenta Booking'), findsOneWidget);

    await t.tap(find.text('Reservas'));
    await t.pump(const Duration(milliseconds: 300));
    final boton = find.widgetWithText(ElevatedButton, 'Iniciar sesión');
    expect(boton, findsOneWidget);
    await t.tap(boton);
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    expect(find.text('PANTALLA LOGIN'), findsOneWidget);
  });
}
