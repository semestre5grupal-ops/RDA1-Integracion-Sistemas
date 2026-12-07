import 'package:booking_flutter/models/alojamiento.dart';
import 'package:booking_flutter/providers/auth_provider.dart';
import 'package:booking_flutter/providers/currency_provider.dart';
import 'package:booking_flutter/screens/detalle/alojamiento_detail_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Tarjeta de habitación del detalle con los datos de la captura del usuario
/// (US$ 80.00, 2 noches a US$ 40.00, 4 disponibles) en anchos de celular.
void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  for (final ancho in [320.0, 360.0, 412.0]) {
    testWidgets('tarjeta de habitación sin desbordes a $ancho px', (t) async {
      t.view.physicalSize = Size(ancho, 2400);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);

      final aloj = Alojamiento.fromJson({
        'id': 'h1',
        'nombre': 'Hotel Prueba',
        'destino': 'Quito',
        'precio_por_noche': 40,
        'tipos_habitacion': [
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
          }
        ],
      });

      await t.pumpWidget(MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => AuthProvider()),
          ChangeNotifierProvider(create: (_) => CurrencyProvider()),
        ],
        child: MaterialApp(
          home: AlojamientoDetailScreen(
            alojamiento: aloj,
            initialCheckIn: DateTime(2026, 12, 20),
            initialCheckOut: DateTime(2026, 12, 22),
          ),
        ),
      ));
      // La API no es accesible en el test: la pantalla cae a las habitaciones del modelo.
      for (var i = 0; i < 20; i++) {
        await t.pump(const Duration(milliseconds: 200));
      }

      expect(find.text('Habitación estándar'), findsOneWidget);
      expect(find.byIcon(Icons.remove_circle_outline), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }
}
