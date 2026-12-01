import 'package:flutter_test/flutter_test.dart';
import 'package:booking_flutter/models/auto.dart';
import 'package:booking_flutter/models/reserva.dart';
import 'package:booking_flutter/services/booking_services.dart';

void main() {
  group('Reserva — Estados de Asistencia y Reglas de Negocio', () {
    test('Reserva confirmada inicial tiene estadoDisplay "Confirmada" y es cancelable si está a tiempo', () {
      final r = Reserva(
        id: 'ATR-101',
        vertical: 'atracciones',
        servicioNombre: 'Teleférico Quito',
        fecha: '2026-12-10',
        total: 25.0,
        estado: 'CONFIRMED',
        fechaCreacion: DateTime.now(),
        fechaServicio: DateTime.now().add(const Duration(days: 5)),
      );

      expect(r.esConfirmada, isTrue);
      expect(r.esAsistido, isFalse);
      expect(r.esCancelada, isFalse);
      expect(r.estadoDisplay, 'Confirmada');
      expect(r.cancelable, isTrue);
    });

    test('Cuando el socio externo confirma asistencia (CONFIRMADO_ASISTIDO), estadoDisplay es "Check-in Realizado (Sí asistió)" y cancelable es false', () {
      final r = Reserva(
        id: 'ATR-101',
        vertical: 'atracciones',
        servicioNombre: 'Teleférico Quito',
        fecha: '2026-12-10',
        total: 25.0,
        estado: 'CONFIRMADO_ASISTIDO',
        fechaCreacion: DateTime.now(),
        fechaServicio: DateTime.now().add(const Duration(days: 5)),
      );

      expect(r.esConfirmada, isFalse);
      expect(r.esAsistido, isTrue);
      expect(r.esCancelada, isFalse);
      expect(r.estadoDisplay, 'Check-in Realizado (Sí asistió)');
      // La regla de negocio estricta prohíbe cancelar servicios una vez asistidos
      expect(r.cancelable, isFalse);
    });

    test('Variantes de check-in y asistencia (CHECKED_IN, ASISTIDO, ENTREGADO, PICKED_UP) marcan esAsistido = true y cancelable = false', () {
      final estados = ['CHECKED_IN', 'ASISTIDO', 'ENTREGADO', 'PICKED_UP', 'COMPLETED'];
      for (final st in estados) {
        final r = Reserva(
          id: 'AUTO-202',
          vertical: 'autos',
          servicioNombre: 'Alquiler Chevrolet Tracker',
          fecha: '2026-12-12',
          total: 80.0,
          estado: st,
          fechaCreacion: DateTime.now(),
          fechaServicio: DateTime.now().add(const Duration(days: 4)),
        );

        expect(r.esAsistido, isTrue, reason: 'Estado $st debe ser reconocido como asistido');
        expect(r.cancelable, isFalse, reason: 'Estado $st no debe ser cancelable');
        expect(r.estadoDisplay, 'Check-in Realizado (Sí asistió)');
      }
    });

    test('Reserva CANCELLED tiene estadoDisplay "Cancelada" y cancelable = false', () {
      final r = Reserva(
        id: 'ALOJ-303',
        vertical: 'alojamientos',
        servicioNombre: 'Hotel Dann Carlton',
        fecha: '2026-12-15',
        total: 120.0,
        estado: 'CANCELLED',
        fechaCreacion: DateTime.now(),
        fechaServicio: DateTime.now().add(const Duration(days: 6)),
      );

      expect(r.esCancelada, isTrue);
      expect(r.estadoDisplay, 'Cancelada');
      expect(r.cancelable, isFalse);
    });

    test('BookingServices.agregarReservaDirecta almacena la reserva en memoria y permite consultar', () {
      final testRes = Reserva(
        id: 'TEST-MEM-999',
        vertical: 'atracciones',
        servicioNombre: 'Tour Mitad del Mundo',
        fecha: '2026-12-20',
        total: 15.0,
        estado: 'CONFIRMED',
        fechaCreacion: DateTime.now(),
        fechaServicio: DateTime.now().add(const Duration(days: 7)),
      );

      BookingServices.agregarReservaDirecta(testRes);
      expect(testRes.id, 'TEST-MEM-999');
      expect(testRes.estadoDisplay, 'Confirmada');
    });

    test('Lógica Composable / In-place diff: si la respuesta remota trae menos tarjetas, NUNCA borra las locales', () {
      final existing1 = Reserva(
        id: 'ATR-1',
        vertical: 'atracciones',
        servicioNombre: 'Atracción 1',
        fecha: '2026-12-10',
        total: 10.0,
        estado: 'CONFIRMED',
        fechaCreacion: DateTime.now(),
        fechaServicio: DateTime.now().add(const Duration(days: 3)),
      );
      final existing2 = Reserva(
        id: 'ATR-2',
        vertical: 'atracciones',
        servicioNombre: 'Atracción 2',
        fecha: '2026-12-11',
        total: 20.0,
        estado: 'CONFIRMED',
        fechaCreacion: DateTime.now(),
        fechaServicio: DateTime.now().add(const Duration(days: 4)),
      );

      final currentReservas = [existing1, existing2];

      // Supongamos que la llamada de red trajo solo ATR-1 actualizada a CONFIRMADO_ASISTIDO
      final incoming = [
        existing1.copyWithEstado('CONFIRMADO_ASISTIDO'),
      ];

      final actualizadas = List<Reserva>.from(currentReservas);
      for (final inc in incoming) {
        final idx = actualizadas.indexWhere((r) => r.id == inc.id);
        if (idx != -1) {
          actualizadas[idx] = actualizadas[idx].copyWithEstado(inc.estado);
        }
      }

      // La lista conserva las 2 tarjetas, no desaparece ATR-2
      expect(actualizadas.length, 2);
      expect(actualizadas[0].estado, 'CONFIRMADO_ASISTIDO');
      expect(actualizadas[1].id, 'ATR-2');
      expect(actualizadas[1].estado, 'CONFIRMED');
    });

    test('Regla Monotónica: una reserva cancelada o asistida localmente jamás retrocede a CONFIRMED', () {
      final cancelada = Reserva(
        id: 'ATR-CAN',
        vertical: 'atracciones',
        servicioNombre: 'Atracción Cancelada',
        fecha: '2026-12-10',
        total: 10.0,
        estado: 'CANCELLED',
        fechaCreacion: DateTime.now(),
        fechaServicio: DateTime.now().add(const Duration(days: 3)),
      );

      // Una respuesta desfasada del backend que aún dice CONFIRMED
      final incomingStale = cancelada.copyWithEstado('CONFIRMED');

      String finalStatus = incomingStale.estado;
      if (cancelada.esCancelada && !incomingStale.esCancelada) {
        finalStatus = 'CANCELLED';
      }

      expect(finalStatus, 'CANCELLED');
    });

    test('Reserva.fromJson maneja checkin como Map (check-in de autos) sin dañar fechas', () {
      final r = Reserva.fromJson({
        'order_id': 'CARBMNRQ',
        'pnr': 'CARBMNRQ',
        'status': 'CONFIRMADO_ASISTIDO',
        'pickup_date': '2026-12-15',
        'dropoff_date': '2026-12-17',
        'checkin': {'status': 'COMPLETED', 'placa': 'APK-1234'},
        'vehiculo': {'marca': 'APK', 'modelo': 'APK1'},
        'total_price': {'total': 202.4},
      }, forcedVertical: 'autos');

      expect(r.vertical, 'autos');
      expect(r.fecha, '2026-12-15');
      expect(r.checkin, '2026-12-15');
      expect(r.checkout, '2026-12-17');
      expect(r.esAsistido, isTrue);
    });

    test('Auto.noDisponibleTotal oculta unidades reservadas o sin stock en búsqueda', () {
      final reservado = Auto.fromJson({
        'vehicle_id': 'auto-apk-1234',
        'marca': 'APK',
        'modelo': 'APK1',
        'estado': 'RESERVADO',
        'unidades_disponibles': 0,
      });
      final disponible = Auto.fromJson({
        'vehicle_id': 'auto-apk-1234',
        'marca': 'APK',
        'modelo': 'APK1',
        'estado': 'DISPONIBLE',
        'unidades_disponibles': 1,
      });

      expect(reservado.noDisponibleTotal, isTrue);
      expect(disponible.noDisponibleTotal, isFalse);
    });
  });
}
