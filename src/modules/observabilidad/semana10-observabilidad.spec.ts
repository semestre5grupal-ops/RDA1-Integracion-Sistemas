import { SpanKind } from '@opentelemetry/api';
import {
  injectOtelTraceHeaders,
  runWithExtractedTraceContext,
  withManualSpan,
} from '../../core/tracing/otel-spans';
import { SreMetricsService } from '../../core/observability/sre-metrics.service';
import { ObservabilidadController } from './observabilidad.controller';
import { AutosController } from '../autos/autos.controller';
import { AtraccionesController } from '../atracciones/atracciones.controller';
import { AlojamientosController } from '../alojamientos/alojamientos.controller';
import { SupabaseAuthGuard } from '../../core/guards/supabase-auth.guard';

describe('Semana 10 Observabilidad (Spans Manuales, RabbitMQ W3C, Prometheus /metrics, SLO) + Remates Semana 11', () => {
  it('ejecuta los 6 spans manuales de negocio sin errores y propaga excepciones con status ERROR', async () => {
    const names = [
      'validar_reglas_negocio_aforo',
      'acl_transformacion_dto',
      'invocacion_socio_b2b',
      'saga_transaccion_journal',
      'broker_publicar_evento',
      'saga_compensacion_lifo',
    ] as const;

    for (const name of names) {
      const res = await withManualSpan(
        name,
        { kind: name === 'invocacion_socio_b2b' ? SpanKind.CLIENT : SpanKind.INTERNAL, attributes: { 'booking.correlation_id': 'corr-s10' } },
        async () => `ok:${name}`,
      );
      expect(res).toBe(`ok:${name}`);
    }

    await expect(
      withManualSpan('invocacion_socio_b2b', { kind: SpanKind.CLIENT }, async () => {
        throw new Error('socio timeout 504');
      }),
    ).rejects.toThrow('socio timeout 504');
  });

  it('extrae traceparent W3C en consumidor RabbitMQ e inyecta headers sin romper cuando OTel está en modo no-op', async () => {
    const carrier: Record<string, string> = {};
    injectOtelTraceHeaders(carrier);
    expect(typeof carrier).toBe('object');

    const consumed = await runWithExtractedTraceContext(
      { traceparent: '00-4bf92f3577b34da6a3ce929d0e0e4736-00f067aa0ba902b7-01' },
      'broker_consumir_evento',
      { 'messaging.system': 'rabbitmq' },
      async () => 'consumed-ok',
    );
    expect(consumed).toBe('consumed-ok');
  });

  it('calcula SLI/SLO, percentiles p50/p95/p99, Error Budget, Burn Rate, Apdex y exporta Prometheus /metrics', () => {
    const metrics = new SreMetricsService();

    // 98 reservas exitosas (200ms) + 2 errores 500 (3000ms) => 98% disponibilidad (< 99% SLO => Error Budget 100% consumido, Feature Freeze = true)
    for (let i = 0; i < 98; i++) {
      metrics.recordRequest('/api/v1/esb/checkout-saga', 200, 200);
    }
    metrics.recordRequest('/api/v1/esb/checkout-saga', 500, 3000);
    metrics.recordRequest('/api/v1/esb/checkout-saga', 503, 3200);
    metrics.recordRequest('/api/v1/admin/users', 401, 15);
    metrics.recordRequest('/api/v1/admin/users', 403, 18);

    const report = metrics.getGlobalSloReport();
    expect(report.reservas_slo.target_availability_pct).toBe(99.0);
    expect(report.reservas_slo.current_availability_pct).toBe(98);
    expect(report.reservas_slo.p50_ms).toBe(200);
    expect(report.reservas_slo.p99_ms).toBeGreaterThanOrEqual(3000);
    expect(report.reservas_slo.burn_rate).toBe(2);
    expect(report.reservas_slo.feature_freeze_recommended).toBe(true);
    expect(report.security_signals.http_401_total).toBe(1);
    expect(report.security_signals.http_403_total).toBe(1);

    const controller = new ObservabilidadController({} as any, metrics);
    const prom = controller.getPrometheusMetrics();
    expect(prom).toContain('booking_http_requests_total 102');
    expect(prom).toContain('booking_http_security_responses_total{status="401"} 1');
    expect(prom).toContain('booking_slo_availability_pct 98');
    expect(prom).toContain('booking_slo_burn_rate 2');
  });

  it('Remate Semana 11: protege endpoints de cancelación directa en Autos, Atracciones y Alojamientos con SupabaseAuthGuard', () => {
    expect(Reflect.getMetadata('__guards__', AutosController.prototype.cancelOrder)).toEqual(
      expect.arrayContaining([SupabaseAuthGuard]),
    );
    expect(Reflect.getMetadata('__guards__', AutosController.prototype.cancelReserva)).toEqual(
      expect.arrayContaining([SupabaseAuthGuard]),
    );
    expect(Reflect.getMetadata('__guards__', AtraccionesController.prototype.cancelarReserva)).toEqual(
      expect.arrayContaining([SupabaseAuthGuard]),
    );
    expect(Reflect.getMetadata('__guards__', AlojamientosController.prototype.cancelOrder)).toEqual(
      expect.arrayContaining([SupabaseAuthGuard]),
    );
    expect(Reflect.getMetadata('__guards__', AlojamientosController.prototype.cancelarReserva)).toEqual(
      expect.arrayContaining([SupabaseAuthGuard]),
    );
  });
});
