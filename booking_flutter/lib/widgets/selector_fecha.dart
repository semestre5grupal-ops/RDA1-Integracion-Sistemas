import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../theme/booking_colors.dart';

const mesesEs = ['enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', 'julio', 'agosto', 'septiembre', 'octubre', 'noviembre', 'diciembre'];

/// "15 de mayo de 1994" (vacío si no hay fecha).
String fechaLegible(DateTime? d) => d == null ? '' : '${d.day} de ${mesesEs[d.month - 1]} de ${d.year}';

/// Calendario en español de ruedas (día, mes, año) limitado a [primera, ultima].
/// Devuelve la fecha elegida o null si se cancela.
Future<DateTime?> elegirFecha(
  BuildContext context, {
  required String titulo,
  required DateTime primera,
  required DateTime ultima,
  DateTime? inicial,
  String? ayuda,
}) {
  DateTime limitar(DateTime d) => d.isBefore(primera) ? primera : (d.isAfter(ultima) ? ultima : d);
  var elegido = limitar(inicial ?? ultima);
  final anios = [for (var a = ultima.year; a >= primera.year; a--) a];
  final ctrlMes = FixedExtentScrollController(initialItem: elegido.month - 1);
  final ctrlAnio = FixedExtentScrollController(initialItem: anios.indexOf(elegido.year).clamp(0, anios.length - 1));
  return showModalBottomSheet<DateTime>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (ctx) => StatefulBuilder(builder: (ctx, setSheet) {
      final diasMes = DateTime(elegido.year, elegido.month + 1, 0).day;
      void cambiar(int anio, int mes, int dia) {
        final ultimoDia = DateTime(anio, mes + 1, 0).day;
        setSheet(() => elegido = limitar(DateTime(anio, mes, dia > ultimoDia ? ultimoDia : dia)));
      }

      Widget rueda({
        required int cantidad,
        required FixedExtentScrollController control,
        required String Function(int) texto,
        required void Function(int) alCambiar,
        Key? key,
        int flex = 1,
      }) {
        return Expanded(
          flex: flex,
          child: CupertinoPicker(
            key: key,
            itemExtent: 38,
            scrollController: control,
            onSelectedItemChanged: alCambiar,
            children: [
              for (var i = 0; i < cantidad; i++) Center(child: FittedBox(fit: BoxFit.scaleDown, child: Text(texto(i), style: const TextStyle(fontSize: 17))))
            ],
          ),
        );
      }

      return SafeArea(
        child: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(titulo, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                if (ayuda != null) ...[
                  const SizedBox(height: 4),
                  Text(ayuda, style: const TextStyle(fontSize: 12.5, color: BookingColors.textMuted)),
                ],
                const SizedBox(height: 8),
                SizedBox(
                  height: 170,
                  child: Row(
                    children: [
                      rueda(
                        key: ValueKey('d-${elegido.year}-${elegido.month}'),
                        cantidad: diasMes,
                        control: FixedExtentScrollController(initialItem: elegido.day - 1),
                        texto: (i) => '${i + 1}',
                        alCambiar: (i) => cambiar(elegido.year, elegido.month, i + 1),
                      ),
                      rueda(
                        cantidad: 12,
                        control: ctrlMes,
                        flex: 2,
                        texto: (i) => mesesEs[i],
                        alCambiar: (i) => cambiar(elegido.year, i + 1, elegido.day),
                      ),
                      rueda(
                        cantidad: anios.length,
                        control: ctrlAnio,
                        texto: (i) => '${anios[i]}',
                        alCambiar: (i) => cambiar(anios[i], elegido.month, elegido.day),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                Text('Elegiste: ${fechaLegible(elegido)}', style: const TextStyle(fontWeight: FontWeight.w600)),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: FilledButton(
                    key: const Key('confirmar-fecha'),
                    onPressed: () => Navigator.pop(ctx, elegido),
                    child: const Text('Listo'),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }),
  );
}
