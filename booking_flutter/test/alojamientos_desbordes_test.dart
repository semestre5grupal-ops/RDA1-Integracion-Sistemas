import 'dart:convert';

import 'package:booking_flutter/models/alojamiento.dart';
import 'package:booking_flutter/models/reserva.dart';
import 'package:booking_flutter/providers/auth_provider.dart';
import 'package:booking_flutter/providers/currency_provider.dart';
import 'package:booking_flutter/screens/catalogo/home_screen.dart';
import 'package:booking_flutter/screens/detalle/alojamiento_detail_screen.dart';
import 'package:booking_flutter/screens/reservas/mis_reservas_screen.dart';
import 'package:booking_flutter/screens/reservas/voucher_qr_screen.dart';
import 'package:booking_flutter/screens/search/alojamientos_search_screen.dart';
import 'package:booking_flutter/services/api_client.dart';
import 'package:booking_flutter/services/sesion_storage.dart';
import 'package:booking_flutter/widgets/alojamiento_checkout_modal.dart';
import 'package:booking_flutter/widgets/occupancy_picker_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Recorre TODAS las pantallas de alojamientos con datos reales en forma y
/// deliberadamente largos (nombres de hotel, régimen, camas, cancelación,
/// precios de 4 cifras, 14 noches) en anchos de celular. La letra de pruebas es
/// más ancha que la real, como un celular con la letra del sistema agrandada:
/// si aquí algo se desborda, en un celular así también se corta.
///
/// Cada prueba recolecta todos los desbordes (con la línea del código) en lugar
/// de detenerse en el primero.

const _nombreLargo = 'Hotel Boutique Casa Gangotena & Spa del Centro Histórico Patrimonial de Quito';

Map<String, dynamic> _hotel(String id, {String? nombre}) => {
      'id': id,
      'nombre': nombre ?? _nombreLargo,
      'destino': 'San Francisco de Quito, Pichincha',
      'tipo_propiedad': 'Hotel',
      'estrellas': 5,
      'precio_por_noche': 1250.75,
      'ratings': {'score': 9.4, 'number_of_reviews': 12873},
      'amenidades': ['Piscina temperada', 'Parqueadero privado gratuito', 'WiFi de alta velocidad', 'Desayuno buffet incluido', 'Traslado al aeropuerto'],
      'descripcion': 'Casona colonial restaurada con vistas a la Plaza San Francisco, terraza panorámica y spa.',
      'ubicacion': {'address': 'Bolívar Oe6-41 y Cuenca, Centro Histórico', 'city': 'Quito', 'distance_centre_km': 0.4},
      'politicas': {'checkin_desde': '15:00', 'checkout_hasta': '12:00'},
      'disponibilidad': {'nights': 14, 'total_price': 17510.5, 'price_per_night': 1250.75, 'available_rooms': 2},
      'photos': [
        {'url': 'https://example.org/foto.jpg'}
      ],
    };

final _productos = [
  {
    'product_id': 'STD',
    'nombre': 'Habitación estándar',
    'price': 80,
    'price_per_night': 40,
    'available_rooms': 4,
    'capacidad_adultos': 2,
    'camas': 1,
    'descripcion_camas': '1 cama doble grande',
    'meal_plan': 'SOLO_HABITACION',
  },
  {
    'product_id': 'SUITE',
    'nombre': 'Suite Presidencial Deluxe con Terraza Privada y Jacuzzi Exterior',
    'price': 17510.5,
    'price_per_night': 1250.75,
    'available_rooms': 1,
    'capacidad_adultos': 4,
    'capacidad_ninos': 3,
    'camas': 3,
    'descripcion_camas': '1 cama extragrande king size y 2 camas individuales con sofá cama adicional',
    'meal_plan': 'MEDIA_PENSION',
    'cancelacion_texto': 'Cancelación gratuita hasta 72 horas antes de la llegada; después se cobra la primera noche',
    'tamano_m2': 120,
    'amenidades': ['Jacuzzi', 'Minibar premium', 'Vista panorámica a la ciudad', 'Cafetera Nespresso', 'Albornoz y pantuflas'],
  },
];

http.Response _json(Object body, [int status = 200]) => http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json; charset=utf-8'});

final _api = MockClient((req) async {
  final p = req.url.path;
  if (p.endsWith('/alojamientos/availability')) {
    return _json({
      'data': {'nights': 14, 'available_rooms': 5, 'products': _productos}
    });
  }
  if (p.endsWith('/alojamientos/search') || p.endsWith('/alojamientos')) {
    return _json({
      'data': [
        _hotel('h1'),
        _hotel('h2', nombre: 'Hostal'),
        {
          ..._hotel('h3', nombre: 'Departamento amoblado con vista al volcán Pichincha y cocina equipada completa'),
          'tipo_propiedad': 'Departamento',
        },
      ]
    });
  }
  if (p.endsWith('/alojamientos/reservations') && req.method == 'GET') {
    return _json([
      {
        'reservation_id': 'RES-9F2C7A11-LARGO',
        'codigo_reserva': 'BKG-7Q2M9X4ZLK',
        'nombreAlojamiento': _nombreLargo,
        'checkin': '2026-12-20',
        'checkout': '2027-01-03',
        'total': 20137.08,
        'status': 'CONFIRMED',
        'proveedor': 'Red Hotelera Andina de Lujo del Ecuador S.A.',
      },
      {
        // Reserva con check-in hecho: chip largo "Check-in Realizado (Sí asistió)".
        'reservation_id': 'RES-ASISTIDA-01',
        'codigo_reserva': 'BKG-393637',
        'nombreAlojamiento': _nombreLargo,
        'checkin': '2026-12-06',
        'checkout': '2026-12-08',
        'total': 246,
        'status': 'CONFIRMADO_ASISTIDO',
        'proveedor': 'Loja',
      }
    ]);
  }
  if (p.contains('/alojamientos/') && p.endsWith('/reservations')) {
    return _json({'codigo_reserva': 'BKG-7Q2M9X4ZLK', 'reservation_id': 'RES-9F2C7A11', 'status': 'CONFIRMED'}, 201);
  }
  if (RegExp(r'/alojamientos/[^/]+$').hasMatch(p)) {
    return _json({..._hotel(p.split('/').last), 'tipos_habitacion': _productos});
  }
  return _json(<dynamic>[]); // atracciones, autos, vuelos, sondeos
});

const _anchos = [320.0, 360.0, 412.0];

/// Monta [pantalla] con proveedores reales y la API simulada, deja que cargue y
/// devuelve los desbordes encontrados (texto + líneas del código de la app).
Future<List<String>> _desbordes(WidgetTester t, double ancho, Widget pantalla,
    {Future<void> Function(WidgetTester t)? acciones, bool conSesion = false}) async {
  final hallazgos = <String>[];
  final otros = <String>[];
  final original = FlutterError.onError;
  FlutterError.onError = (d) {
    final msg = d.exceptionAsString();
    if (d.exception.runtimeType.toString().contains('NetworkImageLoadException')) return;
    if (msg.contains("deactivated widget's ancestor")) return;
    final lineas = RegExp(r'lib/[\w/]+\.dart:\d+').allMatches(d.toString()).map((m) => m.group(0)).toSet().join(', ');
    if (msg.contains('overflowed')) {
      hallazgos.add('${msg.split('\n').first} [$lineas]');
      // ignore: avoid_print
      print('DESBORDE ${ancho.toInt()}px $lineas :: ${msg.split('\n').first}');
    } else {
      otros.add('${msg.split('\n').first} [$lineas]');
    }
  };
  try {
    t.view.physicalSize = Size(ancho, 1800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);

    final storage = MemorySesionStorage(conSesion
        ? {
            'auth_token': 'jwt-real',
            'auth_refresh_token': 'r',
            'auth_expires_at': '${DateTime.now().add(const Duration(days: 1)).millisecondsSinceEpoch ~/ 1000}',
            'auth_user_data':
                jsonEncode({'nombre': 'Ana María', 'apellido': 'Torres Villacrés', 'email': 'ana@correo.ec', 'cedula': '1712345675', 'telefono': '0991234567'}),
          }
        : null);

    await t.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => AuthProvider(storage: storage, client: MockClient((_) async => _json({}, 400)))),
        ChangeNotifierProvider(create: (_) => CurrencyProvider()),
      ],
      child: MaterialApp(home: pantalla, routes: {'/reservas': (_) => const MisReservasScreen()}),
    ));
    for (var i = 0; i < 8; i++) {
      await t.pump(const Duration(milliseconds: 300));
    }
    if (acciones != null) await acciones(t);
    // Cierra la pantalla para cancelar temporizadores de sondeo.
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 30));
  } finally {
    FlutterError.onError = original;
  }
  // Cualquier otra excepción de la app también hace fallar la prueba, con su detalle.
  expect(otros, isEmpty, reason: 'excepciones distintas de desbordes');
  return hallazgos;
}

Future<void> _tocarTexto(WidgetTester t, String texto) async {
  final f = find.text(texto).first;
  await t.ensureVisible(f);
  await t.tap(f);
  for (var i = 0; i < 6; i++) {
    await t.pump(const Duration(milliseconds: 300));
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    ApiClient.configureAuth(client: _api);
  });
  tearDown(ApiClient.resetConfig);

  final checkin = DateTime(2026, 12, 20);
  final checkout = DateTime(2027, 1, 3);
  final aloj = Alojamiento.fromJson({..._hotel('h1'), 'tipos_habitacion': _productos});

  for (final ancho in _anchos) {
    group('${ancho.toInt()} px', () {
      testWidgets('Inicio (pestaña Alojamientos)', (t) async {
        expect(await _desbordes(t, ancho, const HomeScreen()), isEmpty);
      });

      testWidgets('Resultados de búsqueda con tarjetas', (t) async {
        final r =
            await _desbordes(t, ancho, AlojamientosSearchScreen(initialDestino: 'San Francisco de Quito', initialCheckIn: checkin, initialCheckOut: checkout));
        expect(r, isEmpty);
      });

      Widget buscador() => AlojamientosSearchScreen(initialDestino: 'San Francisco de Quito', initialCheckIn: checkin, initialCheckOut: checkout);

      testWidgets('Buscador: panel de filtros', (t) async {
        final r = await _desbordes(t, ancho, buscador(), acciones: (t) async {
          await _tocarTexto(t, 'Filtrar');
          expect(find.text('Filtrar resultados'), findsOneWidget);
          // Recorre el panel completo hasta el final.
          await t.drag(find.text('Filtrar resultados'), const Offset(0, -1500));
          await t.pump(const Duration(milliseconds: 300));
        });
        expect(r, isEmpty);
      });

      testWidgets('Buscador: editar búsqueda', (t) async {
        final r = await _desbordes(t, ancho, buscador(), acciones: (t) async {
          final lupa = find.byIcon(Icons.search).first;
          await t.ensureVisible(lupa);
          await t.tap(lupa);
          for (var i = 0; i < 4; i++) {
            await t.pump(const Duration(milliseconds: 300));
          }
        });
        expect(r, isEmpty);
      });

      testWidgets('Buscador: selector de orden desplegado', (t) async {
        final r = await _desbordes(t, ancho, buscador(), acciones: (t) async {
          await _tocarTexto(t, 'Ordenar: Nuestros favoritos');
        });
        expect(r, isEmpty);
      });

      testWidgets('Detalle con tipos de habitación y selección', (t) async {
        final r = await _desbordes(
          t,
          ancho,
          AlojamientoDetailScreen(alojamiento: aloj, initialCheckIn: checkin, initialCheckOut: checkout),
          acciones: (t) async {
            // Seleccionar una habitación muestra la barra inferior con el total.
            final mas = find.byIcon(Icons.add_circle_outline).first;
            await t.ensureVisible(mas);
            await t.tap(mas);
            await t.pump(const Duration(milliseconds: 300));
          },
        );
        expect(r, isEmpty);
      });

      testWidgets('Checkout: datos, pago y confirmación', (t) async {
        final tipo = TipoHabitacion.fromJson(_productos[1]);
        final r = await _desbordes(
          t,
          ancho,
          conSesion: true,
          AlojamientoCheckoutModal(
            alojamiento: aloj,
            checkin: checkin,
            checkout: checkout,
            adults: 3,
            edadesNinos: const [4, 11],
            rooms: 2,
            tipoHabitacion: tipo,
            nightsCount: 14,
            totalPrice: 35021,
          ),
          acciones: (t) async {
            await t.enterText(find.widgetWithText(TextField, 'Ej. Juan').first, 'Ana María');
            await t.enterText(find.widgetWithText(TextField, 'Ej. Pérez Cadena').first, 'Torres Villacrés');
            await t.enterText(find.widgetWithText(TextField, 'nombre@ejemplo.com').at(0), 'ana@correo.ec');
            await t.enterText(find.widgetWithText(TextField, 'nombre@ejemplo.com').at(1), 'ana@correo.ec');
            await t.enterText(find.widgetWithText(TextField, '0991234567').first, '0991234567');
            await _tocarTexto(t, 'Siguiente: últimos datos  >');
            expect(find.text('Paga en el alojamiento'), findsOneWidget);
            await _tocarTexto(t, 'Completar reserva');
            expect(find.text('¡Tu reserva está confirmada!'), findsOneWidget);
          },
        );
        expect(r, isEmpty);
      });

      testWidgets('Selector de ocupación con niños', (t) async {
        final r = await _desbordes(
          t,
          ancho,
          Builder(
            builder: (ctx) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () => OccupancyPickerSheet.show(ctx, initial: const OccupancySelection(adultos: 4, edadesNinos: [3, 8, 12], habitaciones: 2)),
                  child: const Text('abrir'),
                ),
              ),
            ),
          ),
          acciones: (t) async => _tocarTexto(t, 'abrir'),
        );
        expect(r, isEmpty);
      });

      testWidgets('Mis Reservas con una reserva de alojamiento', (t) async {
        final r = await _desbordes(t, ancho, const MisReservasScreen(), conSesion: true);
        expect(r, isEmpty);
      });

      testWidgets('Voucher QR de alojamiento', (t) async {
        final reserva = Reserva(
          id: 'RES-9F2C7A11-LARGO',
          vertical: 'alojamientos',
          servicioNombre: '$_nombreLargo (14 noches)',
          proveedor: 'Red Hotelera Andina de Lujo del Ecuador S.A.',
          fecha: '2026-12-20',
          checkin: '2026-12-20',
          checkout: '2027-01-03',
          total: 20137.08,
          estado: 'CONFIRMED',
          pnr: 'BKG-7Q2M9X4ZLK',
          voucherQr: 'BOOKING-ALO-BKG-7Q2M9X4ZLK',
          fechaCreacion: DateTime(2026, 12, 1),
          fechaServicio: checkin,
        );
        expect(await _desbordes(t, ancho, VoucherQrScreen(reserva: reserva)), isEmpty);
      });
    });
  }
}
