import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/booking_colors.dart';
import '../utils/reserva_vuelo_v2.dart';
import 'selector_fecha.dart';

/// Tarjeta de un pasajero de vuelo: los mismos campos y reglas que la web
/// (FormularioReserva.jsx). Las fechas se eligen en calendario, nunca se escriben.
class FormularioPasajeroVuelo extends StatefulWidget {
  final int indice;
  final PasajeroForm pasajero;
  final List<PasajeroForm> todos;
  final Map<String, String> errores;
  final bool internacional;
  final DateTime fechaViaje;
  final DateTime fechaUltimoVuelo;
  final VoidCallback onCambio;

  const FormularioPasajeroVuelo({
    super.key,
    required this.indice,
    required this.pasajero,
    required this.todos,
    required this.errores,
    required this.internacional,
    required this.fechaViaje,
    required this.fechaUltimoVuelo,
    required this.onCambio,
  });

  @override
  State<FormularioPasajeroVuelo> createState() => _FormularioPasajeroVueloState();
}

class _FormularioPasajeroVueloState extends State<FormularioPasajeroVuelo> {
  late final TextEditingController _nombre;
  late final TextEditingController _apellido;
  late final TextEditingController _documento;
  late final TextEditingController _correo;
  late final TextEditingController _telefono;

  PasajeroForm get p => widget.pasajero;
  String? _error(String campo) => widget.errores['p${widget.indice}.$campo'];

  @override
  void initState() {
    super.initState();
    _nombre = TextEditingController(text: p.firstName);
    _apellido = TextEditingController(text: p.lastName);
    _documento = TextEditingController(text: p.documentNumber);
    _correo = TextEditingController(text: p.email);
    _telefono = TextEditingController(text: p.phone);
  }

  @override
  void dispose() {
    _nombre.dispose();
    _apellido.dispose();
    _documento.dispose();
    _correo.dispose();
    _telefono.dispose();
    super.dispose();
  }

  void _cambio(VoidCallback f) {
    setState(f);
    widget.onCambio();
  }

  InputDecoration _deco(String etiqueta, {String? error, String? ayuda, Widget? sufijo}) => InputDecoration(
        labelText: etiqueta,
        errorText: error,
        helperText: error == null ? ayuda : null,
        helperMaxLines: 2,
        errorMaxLines: 3,
        border: const OutlineInputBorder(),
        isDense: true,
        suffixIcon: sufijo,
      );

  static final _soloNombre = TextInputFormatter.withFunction((viejo, nuevo) {
    final limpio = limpiarNombre(nuevo.text);
    return limpio == nuevo.text ? nuevo : TextEditingValue(text: limpio, selection: TextSelection.collapsed(offset: limpio.length));
  });

  static final _mayusculas = TextInputFormatter.withFunction(
    (viejo, nuevo) => nuevo.copyWith(text: nuevo.text.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '')),
  );

  Widget _campoFecha({
    required Key clave,
    required String etiqueta,
    required String valor,
    required String? error,
    required String ayuda,
    required Future<void> Function() alTocar,
  }) {
    final d = leerFecha(valor);
    return InkWell(
      key: clave,
      onTap: alTocar,
      borderRadius: BorderRadius.circular(4),
      child: InputDecorator(
        decoration: _deco(etiqueta, error: error, ayuda: ayuda, sufijo: const Icon(Icons.calendar_month_outlined)),
        isEmpty: d == null,
        child: Text(d == null ? '' : fechaLegible(d), style: const TextStyle(fontSize: 15)),
      ),
    );
  }

  Future<void> _elegirNacimiento() async {
    final hoy = DateTime.now();
    final (primera, ultima) = rangoNacimiento(p.passengerType, widget.fechaViaje, DateTime(hoy.year, hoy.month, hoy.day));
    final regla = edades[p.passengerType]!;
    // Propuesta: un adulto de unos 30 años; para menores, la mitad del rango de su tipo.
    final inicial = leerFecha(p.birthDate) ??
        (p.passengerType == 'ADULT'
            ? DateTime(ultima.year - 15, ultima.month, ultima.day)
            : primera.add(Duration(days: ultima.difference(primera).inDays ~/ 2)));
    final f = await elegirFecha(context, titulo: 'Fecha de nacimiento', primera: primera, ultima: ultima, inicial: inicial, ayuda: regla.texto);
    if (f != null) _cambio(() => p.birthDate = fechaIso(f));
  }

  Future<void> _elegirVencimiento() async {
    final hoy = DateTime.now();
    final primera = widget.fechaUltimoVuelo.add(const Duration(days: 1));
    final ultima = DateTime(hoy.year + 10, hoy.month, hoy.day);
    final f = await elegirFecha(
      context,
      titulo: 'Vencimiento del pasaporte',
      primera: primera,
      ultima: ultima,
      inicial: leerFecha(p.documentExpiryDate) ?? DateTime(primera.year + 3, primera.month, primera.day),
      ayuda: 'Debe seguir vigente después del último vuelo de la reserva.',
    );
    if (f != null) _cambio(() => p.documentExpiryDate = fechaIso(f));
  }

  @override
  Widget build(BuildContext context) {
    final i = widget.indice;
    final regla = edades[p.passengerType]!;
    final tipoTexto = etiquetaTipo[p.passengerType] ?? 'Pasajero';
    final rangoTexto = switch (p.passengerType) {
      'ADULT' => '15+ años',
      'YOUTH' => '12 a 14 años',
      'CHILD' => '2 a 11 años',
      _ => 'menos de 2 años',
    };
    final docTipo = widget.internacional ? 'PASSPORT' : p.documentType;
    if (docTipo != p.documentType) p.documentType = docTipo;
    final tel = paisTelefono(p.phoneCountry);
    final adultos = widget.todos.where((o) => o.passengerType == 'ADULT').toList();

    return Card(
      key: Key('pax-$i'),
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Pasajero ${i + 1} · $tipoTexto ($rangoTexto)',
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: BookingColors.primaryBlue)),
            const SizedBox(height: 10),
            TextField(
              key: Key('pax-$i-nombre'),
              controller: _nombre,
              textCapitalization: TextCapitalization.words,
              inputFormatters: [_soloNombre],
              decoration: _deco('Nombres*', error: _error('firstName')),
              onChanged: (v) => _cambio(() => p.firstName = v),
            ),
            const SizedBox(height: 10),
            TextField(
              key: Key('pax-$i-apellido'),
              controller: _apellido,
              textCapitalization: TextCapitalization.words,
              inputFormatters: [_soloNombre],
              decoration: _deco('Apellidos*', error: _error('lastName')),
              onChanged: (v) => _cambio(() => p.lastName = v),
            ),
            const SizedBox(height: 10),
            const Text('Documento*', style: TextStyle(fontSize: 12.5, color: BookingColors.textMuted)),
            const SizedBox(height: 4),
            Wrap(spacing: 8, children: [
              if (!widget.internacional)
                ChoiceChip(
                  key: Key('pax-$i-cedula'),
                  label: const Text('Cédula'),
                  selected: docTipo == 'NATIONAL_ID',
                  onSelected: (_) => _cambio(() => p.documentType = 'NATIONAL_ID'),
                ),
              ChoiceChip(
                key: Key('pax-$i-pasaporte'),
                label: const Text('Pasaporte'),
                selected: docTipo == 'PASSPORT',
                onSelected: (_) => _cambio(() => p.documentType = 'PASSPORT'),
              ),
            ]),
            if (widget.internacional)
              const Padding(
                padding: EdgeInsets.only(top: 4),
                child: Text('Viaje internacional: se necesita pasaporte.', style: TextStyle(fontSize: 12, color: BookingColors.textMuted)),
              ),
            if (_error('documentType') != null) Text(_error('documentType')!, style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.error)),
            const SizedBox(height: 8),
            TextField(
              key: Key('pax-$i-documento'),
              controller: _documento,
              keyboardType: p.esCedulaEc ? TextInputType.number : TextInputType.text,
              inputFormatters: [
                if (p.esCedulaEc) FilteringTextInputFormatter.digitsOnly else _mayusculas,
                LengthLimitingTextInputFormatter(p.esCedulaEc ? 10 : 20),
              ],
              decoration: _deco(
                p.esCedulaEc ? 'Número de cédula*' : 'Número de documento*',
                error: _error('documentNumber'),
                ayuda: p.esCedulaEc ? '10 dígitos' : 'Letras y números, sin espacios',
              ),
              onChanged: (v) => _cambio(() => p.documentNumber = v),
            ),
            if (docTipo == 'PASSPORT') ...[
              const SizedBox(height: 10),
              _campoFecha(
                clave: Key('pax-$i-vence'),
                etiqueta: 'Vence el pasaporte*',
                valor: p.documentExpiryDate,
                error: _error('documentExpiryDate'),
                ayuda: 'Toca para elegir la fecha',
                alTocar: _elegirVencimiento,
              ),
            ],
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              key: Key('pax-$i-nacionalidad'),
              initialValue: p.nationality,
              isExpanded: true,
              decoration: _deco('Nacionalidad*', error: _error('nationality')),
              items: [for (final n in paisesNacionalidad) DropdownMenuItem(value: n.codigo, child: Text(n.nombre))],
              onChanged: (v) {
                if (v != null) _cambio(() => p.nationality = v);
              },
            ),
            const SizedBox(height: 10),
            _campoFecha(
              clave: Key('pax-$i-nacimiento'),
              etiqueta: 'Fecha de nacimiento*',
              valor: p.birthDate,
              error: _error('birthDate'),
              ayuda: regla.texto,
              alTocar: _elegirNacimiento,
            ),
            const SizedBox(height: 10),
            const Text('Género*', style: TextStyle(fontSize: 12.5, color: BookingColors.textMuted)),
            const SizedBox(height: 4),
            Wrap(spacing: 8, children: [
              for (final g in const [('F', 'Femenino'), ('M', 'Masculino'), ('X', 'Otro')])
                ChoiceChip(
                  key: Key('pax-$i-genero-${g.$1}'),
                  label: Text(g.$2),
                  selected: p.gender == g.$1,
                  onSelected: (_) => _cambio(() => p.gender = g.$1),
                ),
            ]),
            if (_error('gender') != null) Text(_error('gender')!, style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.error)),
            if (p.passengerType == 'INFANT') ...[
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                key: Key('pax-$i-adulto'),
                initialValue: adultos.any((a) => a.passengerId == p.associatedAdultId) ? p.associatedAdultId : null,
                isExpanded: true,
                decoration: _deco('Viaja en brazos de*', error: _error('associatedAdultId')),
                items: [
                  for (final a in adultos)
                    DropdownMenuItem(
                      value: a.passengerId,
                      child: Text('${a.firstName} ${a.lastName}'.trim().isEmpty
                          ? 'Pasajero ${widget.todos.indexOf(a) + 1} (adulto)'
                          : '${a.firstName} ${a.lastName}'.trim()),
                    ),
                ],
                onChanged: (v) => _cambio(() => p.associatedAdultId = v),
              ),
            ],
            const SizedBox(height: 10),
            TextField(
              key: Key('pax-$i-correo'),
              controller: _correo,
              keyboardType: TextInputType.emailAddress,
              autocorrect: false,
              decoration: _deco('Correo*', error: _error('email'), ayuda: 'Aquí llega el boleto'),
              onChanged: (v) => _cambio(() => p.email = v),
            ),
            const SizedBox(height: 10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 118,
                  child: DropdownButtonFormField<String>(
                    key: Key('pax-$i-pais-tel'),
                    initialValue: p.phoneCountry,
                    isExpanded: true,
                    decoration: _deco('País'),
                    items: [for (final t in paisesTelefono) DropdownMenuItem(value: t.pais, child: Text('${t.bandera} +${t.prefijo}'))],
                    onChanged: (v) {
                      if (v != null) _cambio(() => p.phoneCountry = v);
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    key: Key('pax-$i-telefono'),
                    controller: _telefono,
                    keyboardType: TextInputType.phone,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(tel.max + 1)],
                    decoration: _deco('Teléfono*', error: _error('phone'), ayuda: 'Ej. ${tel.ejemplo}'),
                    onChanged: (v) => _cambio(() => p.phone = v),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
