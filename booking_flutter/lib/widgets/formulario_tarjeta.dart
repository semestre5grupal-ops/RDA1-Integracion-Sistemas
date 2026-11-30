import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/booking_colors.dart';

/// Bloque de pago con tarjeta, igual en alojamientos, vuelos, autos y atracciones.
/// Es solo la vista: cada pantalla sigue validando y enviando lo que ya enviaba
/// (el cobro lo hace Booking en el servidor; la app no envía el número de tarjeta).
///
/// Los controladores que una pantalla ya tiene se pasan; los que no, se crean aquí.
class FormularioTarjeta extends StatefulWidget {
  const FormularioTarjeta({
    super.key,
    this.titular,
    this.numero,
    this.vencimiento,
    this.cvv,
    this.titularInicial = '',
    this.titulo = 'Pago con tarjeta',
    this.nota,
  });

  final TextEditingController? titular;
  final TextEditingController? numero;
  final TextEditingController? vencimiento;
  final TextEditingController? cvv;
  final String titularInicial;
  final String titulo;

  /// Texto bajo el título (por ejemplo, "Se usa como garantía; pagas en el alojamiento").
  final String? nota;

  @override
  State<FormularioTarjeta> createState() => _FormularioTarjetaState();
}

class _FormularioTarjetaState extends State<FormularioTarjeta> {
  late final TextEditingController _titular = widget.titular ?? TextEditingController(text: widget.titularInicial);
  late final TextEditingController _numero = widget.numero ?? TextEditingController(text: '4532 8900 1234 5678');
  late final TextEditingController _vence = widget.vencimiento ?? TextEditingController(text: '09/29');
  late final TextEditingController _cvv = widget.cvv ?? TextEditingController(text: '842');

  @override
  void dispose() {
    if (widget.titular == null) _titular.dispose();
    if (widget.numero == null) _numero.dispose();
    if (widget.vencimiento == null) _vence.dispose();
    if (widget.cvv == null) _cvv.dispose();
    super.dispose();
  }

  static const _marcas = [
    ('VISA', Color(0xFF1A1F71)),
    ('Mastercard', Color(0xFFEB001B)),
    ('AMEX', Color(0xFF2E77BC)),
    ('Diners', Color(0xFF004A97)),
  ];

  InputDecoration _deco(String label, {Widget? icono, String? hint}) => InputDecoration(
        labelText: label,
        hintText: hint,
        prefixIcon: icono,
        isDense: true,
        border: const OutlineInputBorder(),
      );

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: BookingColors.borderLight),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            const Icon(Icons.credit_card, color: BookingColors.primaryBlue, size: 20),
            const SizedBox(width: 8),
            Expanded(child: Text(widget.titulo, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700))),
          ]),
          if (widget.nota != null) ...[
            const SizedBox(height: 4),
            Text(widget.nota!, style: const TextStyle(fontSize: 12, color: BookingColors.textMuted)),
          ],
          const SizedBox(height: 10),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final (n, c) in _marcas)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(color: const Color(0xFFF3F4F6), borderRadius: BorderRadius.circular(4)),
                child: Text(n, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: c)),
              ),
          ]),
          const SizedBox(height: 12),
          TextField(
            controller: _titular,
            textCapitalization: TextCapitalization.words,
            decoration: _deco('Nombre del titular*', icono: const Icon(Icons.person_outline)),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _numero,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(16), _GruposDe4()],
            decoration: _deco('Número de tarjeta*', icono: const Icon(Icons.credit_card)),
          ),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(
              child: TextField(
                controller: _vence,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(4), _MesAnio()],
                decoration: _deco('Vence*', hint: 'MM/AA'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                controller: _cvv,
                keyboardType: TextInputType.number,
                obscureText: true,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(4)],
                decoration: _deco('CVV*', hint: '3 o 4 dígitos'),
              ),
            ),
          ]),
          const SizedBox(height: 8),
          const Row(children: [
            Icon(Icons.lock_outline, size: 14, color: BookingColors.textMuted),
            SizedBox(width: 6),
            Expanded(child: Text('No guardamos los datos de tu tarjeta.', style: TextStyle(fontSize: 11, color: BookingColors.textMuted))),
          ]),
        ],
      ),
    );
  }
}

/// "4532890012345678" → "4532 8900 1234 5678".
class _GruposDe4 extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    final d = newValue.text.replaceAll(' ', '');
    final b = StringBuffer();
    for (var i = 0; i < d.length; i++) {
      if (i > 0 && i % 4 == 0) b.write(' ');
      b.write(d[i]);
    }
    final t = b.toString();
    return TextEditingValue(text: t, selection: TextSelection.collapsed(offset: t.length));
  }
}

/// "0929" → "09/29".
class _MesAnio extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    final d = newValue.text.replaceAll('/', '');
    final t = d.length <= 2 ? d : '${d.substring(0, 2)}/${d.substring(2)}';
    return TextEditingValue(text: t, selection: TextSelection.collapsed(offset: t.length));
  }
}
