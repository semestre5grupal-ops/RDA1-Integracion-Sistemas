import 'package:booking_flutter/utils/reserva_vuelo_v2.dart';
import 'package:booking_flutter/widgets/formulario_pasajero_vuelo.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Future<List<PasajeroForm>> _montar(WidgetTester t, {bool internacional = false, double letra = 1.0}) async {
  t.view.physicalSize = const Size(360 * 3, 780 * 3);
  t.view.devicePixelRatio = 3;
  addTearDown(t.view.reset);
  final pax = pasajerosDesdeDesglose(adults: 1, infants: 1);
  await t.pumpWidget(MaterialApp(
    home: MediaQuery(
      data: MediaQueryData(size: const Size(360, 780), textScaler: TextScaler.linear(letra)),
      child: Scaffold(
        body: SingleChildScrollView(
          child: Column(children: [
            for (var i = 0; i < pax.length; i++)
              FormularioPasajeroVuelo(
                indice: i,
                pasajero: pax[i],
                todos: pax,
                errores: const {},
                internacional: internacional,
                fechaViaje: DateTime(2026, 12, 19),
                fechaUltimoVuelo: DateTime(2026, 12, 22),
                onCambio: () {},
              ),
          ]),
        ),
      ),
    ),
  ));
  return pax;
}

void main() {
  testWidgets('a 360 px y letra grande no se sale del borde; la fecha se elige en calendario', (t) async {
    final pax = await _montar(t, letra: 1.3);
    await t.enterText(find.byKey(const Key('pax-0-nombre')), 'Ana2 María');
    expect(pax[0].firstName, 'Ana María');
    await t.tap(find.byKey(const Key('pax-0-nacimiento')));
    await t.pumpAndSettle();
    expect(find.text('Fecha de nacimiento'), findsOneWidget);
    await t.tap(find.byKey(const Key('confirmar-fecha')));
    await t.pumpAndSettle();
    expect(leerFecha(pax[0].birthDate), isNotNull);
    expect(edadEn(leerFecha(pax[0].birthDate)!, DateTime(2026, 12, 19)), greaterThanOrEqualTo(15));
    // El bebé: calendario limitado a menos de 2 años.
    await t.ensureVisible(find.byKey(const Key('pax-1-nacimiento')));
    await t.tap(find.byKey(const Key('pax-1-nacimiento')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('confirmar-fecha')));
    await t.pumpAndSettle();
    expect(edadEn(leerFecha(pax[1].birthDate)!, DateTime(2026, 12, 19)), lessThan(2));
  });

  testWidgets('pasaporte pide vencimiento; internacional solo deja pasaporte', (t) async {
    final pax = await _montar(t, internacional: true);
    expect(find.byKey(const Key('pax-0-cedula')), findsNothing);
    expect(pax[0].documentType, 'PASSPORT');
    expect(find.byKey(const Key('pax-0-vence')), findsOneWidget);
    await t.tap(find.byKey(const Key('pax-0-vence')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('confirmar-fecha')));
    await t.pumpAndSettle();
    expect(leerFecha(pax[0].documentExpiryDate)!.isAfter(DateTime(2026, 12, 22)), isTrue);
  });
}
