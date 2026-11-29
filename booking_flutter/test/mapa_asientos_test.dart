import 'package:booking_flutter/utils/mapa_asientos.dart';
import 'package:booking_flutter/widgets/mapa_asientos_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Forma real que devuelve /vuelos/offers/{id}/seatmap (contrato v2).
final _respuesta = <String, dynamic>{
  'segmentId': 'SEG-1',
  'cabins': [
    {
      'cabinClass': 'PREMIUM_ECONOMY',
      'rows': [
        {
          'rowNumber': 1,
          'seats': [
            {'seatNumber': '1A', 'isAvailable': true, 'status': 'AVAILABLE', 'characteristics': ['WINDOW']},
          ],
        },
      ],
    },
    {
      'cabinClass': 'ECONOMY',
      'rows': [
        {
          'rowNumber': 5,
          'seats': [
            for (final l in ['A', 'B', 'C', 'D', 'E', 'F']) {'seatNumber': '5$l', 'isAvailable': l != 'B', 'status': l == 'B' ? 'BOOKED' : 'AVAILABLE'},
          ],
        },
        {
          'rowNumber': 4,
          'seats': [
            {'seatNumber': '4A', 'isAvailable': true, 'status': 'AVAILABLE'},
            {'seatNumber': '4C', 'isAvailable': false, 'status': 'HELD'},
          ],
        },
      ],
    },
  ],
};

Finder _asiento(String etiqueta) => find.byWidgetPredicate((w) => w is Semantics && w.properties.label == etiqueta);

void main() {
  test('lee cabins → rows → seats de la cabina pagada', () {
    final m = leerMapaAsientos(_respuesta, cabinClass: 'ECONOMY');
    expect(m.vacio, isFalse);
    expect(m.filas.map((f) => f.numero), [4, 5]);
    expect(m.libres, 6); // 4A + 5A,5C,5D,5E,5F
    expect(m.letras, ['A', 'B', 'C', 'D', 'E', 'F']);
    expect(m.letraAntesDelPasillo, 'C');
    expect(m.filas.last.asientos.firstWhere((a) => a.numero == '5B').libre, isFalse);
    expect(m.filas.first.asientos.firstWhere((a) => a.numero == '4C').libre, isFalse); // HELD
  });

  test('si la cabina no viene marcada, usa todas', () {
    expect(leerMapaAsientos(_respuesta, cabinClass: 'BUSINESS').filas.length, 3);
  });

  test('acepta la forma antigua con seats plano y nada se rompe con null', () {
    final m = leerMapaAsientos({
      'seats': [
        {'seatNumber': '2B', 'status': 'AVAILABLE'},
        {'seatNumber': '2A', 'status': 'OCCUPIED'},
      ],
    });
    expect(m.filas.single.asientos.map((a) => a.numero), ['2A', '2B']);
    expect(leerMapaAsientos(null).vacio, isTrue);
  });

  test('reparte los asientos entre pasajeros en orden', () {
    final r = asientosPorPasajero(['5A', '5C'], 3, 'SEG-1');
    expect(r[0], [{'segmentId': 'SEG-1', 'seatNumber': '5A'}]);
    expect(r[1].single['seatNumber'], '5C');
    expect(r[2], isEmpty);
  });

  testWidgets('se puede tocar un asiento libre y no uno ocupado', (t) async {
    final elegidos = <String>{};
    final mapa = leerMapaAsientos(_respuesta, cabinClass: 'ECONOMY');
    await t.pumpWidget(MaterialApp(
      home: Scaffold(
        body: StatefulBuilder(
          builder: (ctx, set) => MapaAsientosView(
            mapa: mapa,
            seleccionados: elegidos,
            maximo: 1,
            onToggle: (n) => set(() => elegidos.contains(n) ? elegidos.remove(n) : elegidos.add(n)),
          ),
        ),
      ),
    ));
    await t.tap(_asiento('Asiento 5D'));
    await t.pump();
    expect(elegidos, {'5D'});
    await t.tap(_asiento('Asiento 5B, ocupado'), warnIfMissed: false);
    await t.pump();
    expect(elegidos, {'5D'});
    expect(find.textContaining('Elegidos: 5D'), findsOneWidget);
  });
}
