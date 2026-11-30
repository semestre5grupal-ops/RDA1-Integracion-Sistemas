import 'package:flutter/material.dart';

import '../theme/booking_colors.dart';
import '../utils/mapa_asientos.dart';

/// Mapa de asientos fila por fila, con pasillo, como en el avión. Se desplaza dentro
/// de la tarjeta para no hacer eterna la pantalla de compra.
class MapaAsientosView extends StatelessWidget {
  const MapaAsientosView({super.key, required this.mapa, required this.seleccionados, required this.maximo, required this.onToggle});

  final MapaAsientos mapa;
  final Set<String> seleccionados;
  final int maximo;
  final ValueChanged<String> onToggle;

  @override
  Widget build(BuildContext context) {
    final letras = mapa.letras;
    final pasillo = mapa.letraAntesDelPasillo;
    const lado = 34.0;

    Widget celda(Widget hijo) => SizedBox(width: lado, height: lado, child: Center(child: hijo));
    Widget hueco() => const SizedBox(width: 18);

    Widget asiento(AsientoMapa? a) {
      if (a == null) return celda(const SizedBox.shrink());
      final sel = seleccionados.contains(a.numero);
      final color = !a.libre ? Colors.grey.shade300 : (sel ? BookingColors.actionBlue : Colors.white);
      return Padding(
        padding: const EdgeInsets.all(2),
        child: Semantics(
          button: a.libre,
          selected: sel,
          label: 'Asiento ${a.numero}${a.libre ? '' : ', ocupado'}',
          child: InkWell(
            onTap: a.libre ? () => onToggle(a.numero) : null,
            borderRadius: BorderRadius.circular(6),
            child: Container(
              width: lado - 4,
              height: lado - 4,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: !a.libre ? Colors.grey.shade400 : (sel ? BookingColors.actionBlue : BookingColors.primaryBlue)),
              ),
              child: !a.libre
                  ? Icon(Icons.close, size: 14, color: Colors.grey.shade600)
                  : Text(a.letra, style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: sel ? Colors.white : BookingColors.textDark)),
            ),
          ),
        ),
      );
    }

    List<Widget> columnas(Widget Function(String letra) item, Widget numero) => [
          numero,
          for (final l in letras) ...[
            item(l),
            if (l == pasillo) hueco(),
          ],
        ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(spacing: 14, runSpacing: 4, children: [
          _leyenda(Colors.white, BookingColors.primaryBlue, 'Libre'),
          _leyenda(BookingColors.actionBlue, BookingColors.actionBlue, 'Tu elección'),
          _leyenda(Colors.grey.shade300, Colors.grey.shade400, 'Ocupado'),
        ]),
        const SizedBox(height: 4),
        Text(
          seleccionados.isEmpty
              ? 'Toca un asiento libre. ${mapa.libres} disponibles.'
              : 'Elegidos: ${seleccionados.join(', ')}${seleccionados.length < maximo ? ' · te falta${maximo - seleccionados.length == 1 ? '' : 'n'} ${maximo - seleccionados.length}' : ''}',
          style: const TextStyle(fontSize: 12, color: BookingColors.textMuted),
        ),
        const SizedBox(height: 8),
        ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 320),
          child: SingleChildScrollView(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Column(
                children: [
                  Row(children: columnas((l) => celda(Text(l, style: const TextStyle(fontSize: 11, color: BookingColors.textMuted))), celda(const SizedBox.shrink()))),
                  for (final f in mapa.filas)
                    Row(
                      children: columnas(
                        (l) => asiento(f.asientos.where((a) => a.letra == l).firstOrNull),
                        celda(Text('${f.numero}', style: const TextStyle(fontSize: 11, color: BookingColors.textMuted))),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _leyenda(Color fondo, Color borde, String texto) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 14, height: 14, decoration: BoxDecoration(color: fondo, borderRadius: BorderRadius.circular(3), border: Border.all(color: borde))),
        const SizedBox(width: 4),
        Text(texto, style: const TextStyle(fontSize: 11)),
      ]);
}
