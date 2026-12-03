import { Injectable } from '@nestjs/common';

interface RequestSample {
  durationMs: number;
  statusCode: number;
  isReservationFlow: boolean;
  timestampMs: number;
}

export interface GlobalSloReport {
  generated_at: string;
  window_samples: number;
  reservas_slo: {
    target_availability_pct: number;
    current_availability_pct: number;
    target_p95_ms: number;
    p50_ms: number;
    p95_ms: number;
    p99_ms: number;
    error_budget_total_pct: number;
    error_budget_consumed_pct: number;
    error_budget_remaining_pct: number;
    burn_rate: number;
    burn_rate_level: 'NORMAL' | 'ELEVATED_6X' | 'SEVERE_14X' | 'CRITICAL_36X';
    feature_freeze_recommended: boolean;
    apdex: number;
  };
  security_signals: {
    http_401_total: number;
    http_403_total: number;
    http_429_total: number;
    http_5xx_total: number;
  };
}

const MAX_SAMPLES = 5000;
const RESERVATION_PATH_RE = /\/(esb\/checkout-saga|reservas|orders|bookings|reservations)/i;

function percentile(sorted: number[], p: number): number {
  if (sorted.length === 0) return 0;
  const idx = Math.min(sorted.length - 1, Math.max(0, Math.ceil((p / 100) * sorted.length) - 1));
  return Math.round(sorted[idx] * 100) / 100;
}

/**
 * Recolector SRE (Semana 10 §10.4):
 * - Exposición de métricas en formato Prometheus (`/metrics`)
 * - Cálculo de SLI/SLO, percentiles p50/p95/p99, Error Budget, Burn Rate, Apdex y Feature Freeze
 * - Señales de seguridad (401/403/429) correlacionadas con Semana 11
 */
@Injectable()
export class SreMetricsService {
  private readonly samples: RequestSample[] = [];
  private totalRequests = 0;
  private total401 = 0;
  private total403 = 0;
  private total429 = 0;
  private total5xx = 0;
  private readonly statusBuckets = new Map<string, number>();

  recordRequest(path: string, statusCode: number, durationMs: number): void {
    this.totalRequests++;
    if (statusCode === 401) this.total401++;
    if (statusCode === 403) this.total403++;
    if (statusCode === 429) this.total429++;
    if (statusCode >= 500) this.total5xx++;

    const statusGroup = `${Math.floor(statusCode / 100)}xx`;
    this.statusBuckets.set(statusGroup, (this.statusBuckets.get(statusGroup) || 0) + 1);

    this.samples.push({
      durationMs: Math.max(0, durationMs),
      statusCode,
      isReservationFlow: RESERVATION_PATH_RE.test(path),
      timestampMs: Date.now(),
    });
    if (this.samples.length > MAX_SAMPLES) {
      this.samples.shift();
    }
  }

  getGlobalSloReport(): GlobalSloReport {
    const reservationSamples = this.samples.filter((s) => s.isReservationFlow);
    const active = reservationSamples.length > 0 ? reservationSamples : this.samples;

    const total = active.length;
    const serverErrors = active.filter((s) => s.statusCode >= 500).length;
    const availabilityPct = total > 0 ? ((total - serverErrors) / total) * 100 : 100;

    const sortedDurations = active.map((s) => s.durationMs).sort((a, b) => a - b);
    const p50 = percentile(sortedDurations, 50);
    const p95 = percentile(sortedDurations, 95);
    const p99 = percentile(sortedDurations, 99);

    // SLO oficial de Reservas (Indicaciones Defensa RDA3): >= 99.0% éxito (1% Error Budget), p95 < 2500ms
    const targetAvailabilityPct = 99.0;
    const errorBudgetTotalPct = 100 - targetAvailabilityPct; // 1.0%
    const observedErrorRatePct = total > 0 ? (serverErrors / total) * 100 : 0;
    const burnRate = errorBudgetTotalPct > 0 ? observedErrorRatePct / errorBudgetTotalPct : 0;
    const errorBudgetConsumedPct = Math.min(100, Math.round(burnRate * 100 * 100) / 100);
    const errorBudgetRemainingPct = Math.max(0, Math.round((100 - errorBudgetConsumedPct) * 100) / 100);

    let burnRateLevel: GlobalSloReport['reservas_slo']['burn_rate_level'] = 'NORMAL';
    if (burnRate >= 36) burnRateLevel = 'CRITICAL_36X';
    else if (burnRate >= 14.4) burnRateLevel = 'SEVERE_14X';
    else if (burnRate >= 6) burnRateLevel = 'ELEVATED_6X';

    // Apdex con umbral T = 500ms (Semana 10 pág. 18)
    const T = 500;
    let satisfied = 0;
    let tolerating = 0;
    for (const s of active) {
      if (s.statusCode < 500) {
        if (s.durationMs <= T) satisfied++;
        else if (s.durationMs <= 4 * T) tolerating++;
      }
    }
    const apdex = total > 0 ? Math.round(((satisfied + tolerating / 2) / total) * 1000) / 1000 : 1;

    return {
      generated_at: new Date().toISOString(),
      window_samples: total,
      reservas_slo: {
        target_availability_pct: targetAvailabilityPct,
        current_availability_pct: Math.round(availabilityPct * 1000) / 1000,
        target_p95_ms: 2500,
        p50_ms: p50,
        p95_ms: p95,
        p99_ms: p99,
        error_budget_total_pct: errorBudgetTotalPct,
        error_budget_consumed_pct: errorBudgetConsumedPct,
        error_budget_remaining_pct: errorBudgetRemainingPct,
        burn_rate: Math.round(burnRate * 100) / 100,
        burn_rate_level: burnRateLevel,
        feature_freeze_recommended: errorBudgetConsumedPct > 80,
        apdex,
      },
      security_signals: {
        http_401_total: this.total401,
        http_403_total: this.total403,
        http_429_total: this.total429,
        http_5xx_total: this.total5xx,
      },
    };
  }

  renderPrometheusMetrics(): string {
    const slo = this.getGlobalSloReport();
    const lines = [
      '# HELP booking_http_requests_total Total de peticiones HTTP atendidas por Booking Central',
      '# TYPE booking_http_requests_total counter',
      `booking_http_requests_total ${this.totalRequests}`,
      '# HELP booking_http_security_responses_total Respuestas de seguridad (401, 403, 429) para alertas Grafana/Semana 11',
      '# TYPE booking_http_security_responses_total counter',
      `booking_http_security_responses_total{status="401"} ${this.total401}`,
      `booking_http_security_responses_total{status="403"} ${this.total403}`,
      `booking_http_security_responses_total{status="429"} ${this.total429}`,
      `booking_http_security_responses_total{status="5xx"} ${this.total5xx}`,
      '# HELP booking_slo_availability_pct Porcentaje de disponibilidad actual de reservas (SLO >= 99.0)',
      '# TYPE booking_slo_availability_pct gauge',
      `booking_slo_availability_pct ${slo.reservas_slo.current_availability_pct}`,
      '# HELP booking_slo_latency_ms Percentiles de latencia en milisegundos',
      '# TYPE booking_slo_latency_ms gauge',
      `booking_slo_latency_ms{quantile="0.50"} ${slo.reservas_slo.p50_ms}`,
      `booking_slo_latency_ms{quantile="0.95"} ${slo.reservas_slo.p95_ms}`,
      `booking_slo_latency_ms{quantile="0.99"} ${slo.reservas_slo.p99_ms}`,
      '# HELP booking_slo_error_budget_consumed_pct Porcentaje de Error Budget consumido',
      '# TYPE booking_slo_error_budget_consumed_pct gauge',
      `booking_slo_error_budget_consumed_pct ${slo.reservas_slo.error_budget_consumed_pct}`,
      '# HELP booking_slo_burn_rate Tasa de consumo del Error Budget (1x=normal, 6x=alerta, 14.4x=severa, 36x=critica)',
      '# TYPE booking_slo_burn_rate gauge',
      `booking_slo_burn_rate ${slo.reservas_slo.burn_rate}`,
      '# HELP booking_slo_apdex Indice Apdex de satisfaccion (0 a 1)',
      '# TYPE booking_slo_apdex gauge',
      `booking_slo_apdex ${slo.reservas_slo.apdex}`,
      '',
    ];
    return lines.join('\n');
  }
}
