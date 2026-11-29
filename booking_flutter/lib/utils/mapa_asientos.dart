/// Lectura del mapa de asientos del contrato v2:
/// `{ segmentId, cabins: [ { cabinClass, rows: [ { rowNumber, seats: [ { seatNumber, isAvailable, status, characteristics } ] } ] } ] }`.
///
/// Antes la app buscaba una lista plana `seats` en la raíz, que el contrato no trae:
/// el mapa salía vacío y no se podía elegir asiento.
class AsientoMapa {
  final String numero;
  final bool libre;
  final List<String> caracteristicas;
  const AsientoMapa(this.numero, this.libre, this.caracteristicas);

  /// Letra del asiento ("12C" → "C").
  String get letra => numero.replaceAll(RegExp(r'^\d+'), '');
}

class FilaAsientos {
  final int numero;
  final List<AsientoMapa> asientos;
  const FilaAsientos(this.numero, this.asientos);
}

class MapaAsientos {
  final String cabina;
  final List<FilaAsientos> filas;
  const MapaAsientos(this.cabina, this.filas);

  bool get vacio => filas.every((f) => f.asientos.isEmpty);
  int get libres => filas.fold(0, (n, f) => n + f.asientos.where((a) => a.libre).length);

  /// Letras de columna en orden (A, B, C, D…), para dibujar el pasillo.
  List<String> get letras {
    final s = <String>{};
    for (final f in filas) {
      for (final a in f.asientos) {
        s.add(a.letra);
      }
    }
    return s.toList()..sort();
  }

  /// Después de qué letra va el pasillo: la mitad de las columnas (ABC | DEF, AB | CD).
  String? get letraAntesDelPasillo {
    final l = letras;
    return l.length >= 4 ? l[l.length ~/ 2 - 1] : null;
  }
}

AsientoMapa _asiento(Map m) {
  final numero = '${m['seatNumber'] ?? m['number'] ?? ''}';
  final status = '${m['status'] ?? 'AVAILABLE'}'.toUpperCase();
  final libre = m['isAvailable'] != false && (status == 'AVAILABLE' || status == 'FREE');
  final car = m['characteristics'] is List ? (m['characteristics'] as List).map((e) => '$e').toList() : <String>[];
  return AsientoMapa(numero, libre, car);
}

/// Toma la cabina que pagó el cliente ([cabinClass]). Si la aerolínea no la marca,
/// usa todas las cabinas. Acepta también la forma antigua con `seats` plano.
MapaAsientos leerMapaAsientos(Map<String, dynamic>? json, {String? cabinClass}) {
  if (json == null) return const MapaAsientos('', []);
  final raiz = json['data'] is Map ? Map<String, dynamic>.from(json['data']) : json;
  final cabinas = raiz['cabins'] is List ? (raiz['cabins'] as List).whereType<Map>().toList() : <Map>[];

  if (cabinas.isNotEmpty) {
    final pedida = cabinClass?.toUpperCase();
    var elegidas = cabinas.where((c) => '${c['cabinClass']}'.toUpperCase() == pedida).toList();
    if (elegidas.isEmpty) elegidas = cabinas;
    final filas = <FilaAsientos>[];
    for (final c in elegidas) {
      for (final r in (c['rows'] is List ? c['rows'] as List : const []).whereType<Map>()) {
        final asientos = (r['seats'] is List ? r['seats'] as List : const []).whereType<Map>().map(_asiento).where((a) => a.numero.isNotEmpty).toList();
        final n = int.tryParse('${r['rowNumber']}') ?? int.tryParse(asientos.isEmpty ? '' : asientos.first.numero.replaceAll(RegExp(r'\D'), '')) ?? 0;
        filas.add(FilaAsientos(n, asientos));
      }
    }
    filas.sort((a, b) => a.numero.compareTo(b.numero));
    return MapaAsientos(elegidas.length == 1 ? '${elegidas.first['cabinClass']}' : '', filas);
  }

  // Forma antigua: lista plana de asientos.
  final planos = raiz['seats'] is List ? (raiz['seats'] as List).whereType<Map>().map(_asiento).where((a) => a.numero.isNotEmpty).toList() : <AsientoMapa>[];
  final porFila = <int, List<AsientoMapa>>{};
  for (final a in planos) {
    porFila.putIfAbsent(int.tryParse(a.numero.replaceAll(RegExp(r'\D'), '')) ?? 0, () => []).add(a);
  }
  final filas = porFila.entries.map((e) => FilaAsientos(e.key, e.value..sort((x, y) => x.letra.compareTo(y.letra)))).toList()
    ..sort((a, b) => a.numero.compareTo(b.numero));
  return MapaAsientos('', filas);
}

/// Asientos elegidos repartidos entre pasajeros, en orden (pasajero 1 → primer asiento…),
/// en la forma que pide el contrato al comprar: `assignedSeats: [{segmentId, seatNumber}]`.
List<List<Map<String, String>>> asientosPorPasajero(List<String> elegidos, int pasajeros, String segmentId) {
  return List.generate(pasajeros, (i) => i < elegidos.length ? [{'segmentId': segmentId, 'seatNumber': elegidos[i]}] : <Map<String, String>>[]);
}
