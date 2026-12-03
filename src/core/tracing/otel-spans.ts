import {
  context as otelContext,
  propagation,
  Span,
  SpanKind,
  SpanStatusCode,
  trace,
} from '@opentelemetry/api';

const TRACER_NAME = process.env.OTEL_SERVICE_NAME || 'booking-core-backend';

export type BookingManualSpanName =
  | 'validar_reglas_negocio_aforo'
  | 'acl_transformacion_dto'
  | 'invocacion_socio_b2b'
  | 'saga_transaccion_journal'
  | 'broker_publicar_evento'
  | 'saga_compensacion_lifo'
  | 'broker_consumir_evento';

/**
 * Ejecuta una operación de negocio envuelta en un span manual de OpenTelemetry (Semana 10 §10.2).
 * Registra atributos semánticos, captura excepciones y marca el status (OK / ERROR) automáticamente.
 */
export async function withManualSpan<T>(
  name: BookingManualSpanName | string,
  options: {
    kind?: SpanKind;
    attributes?: Record<string, string | number | boolean | undefined>;
  },
  fn: (span: Span) => Promise<T> | T,
): Promise<T> {
  const tracer = trace.getTracer(TRACER_NAME);
  const cleanAttrs: Record<string, string | number | boolean> = {};
  if (options.attributes) {
    for (const [k, v] of Object.entries(options.attributes)) {
      if (v !== undefined && v !== null) cleanAttrs[k] = v;
    }
  }

  return tracer.startActiveSpan(
    name,
    { kind: options.kind ?? SpanKind.INTERNAL, attributes: cleanAttrs },
    async (span) => {
      try {
        const result = await fn(span);
        span.setStatus({ code: SpanStatusCode.OK });
        return result;
      } catch (err: any) {
        span.recordException(err);
        span.setStatus({
          code: SpanStatusCode.ERROR,
          message: err?.message || 'Span execution failed',
        });
        throw err;
      } finally {
        span.end();
      }
    },
  );
}

/**
 * Inyecta el contexto W3C (`traceparent`, `tracestate`) del span activo en un carrier
 * (headers AMQP de RabbitMQ o Kafka) usando `propagation.inject()` de OpenTelemetry.
 */
export function injectOtelTraceHeaders(carrier: Record<string, string>): Record<string, string> {
  propagation.inject(otelContext.active(), carrier);
  return carrier;
}

/**
 * Extrae el contexto W3C (`traceparent`) de los headers de un mensaje entrante (RabbitMQ)
 * y ejecuta el handler dentro de un span `SpanKind.CONSUMER` bajo el MISMO `trace_id` en Jaeger.
 */
export async function runWithExtractedTraceContext<T>(
  headers: Record<string, any> | undefined,
  spanName: string,
  attributes: Record<string, string | number | boolean | undefined>,
  fn: (span: Span) => Promise<T>,
): Promise<T> {
  const carrier: Record<string, string> = {};
  if (headers) {
    for (const [k, v] of Object.entries(headers)) {
      if (typeof v === 'string') carrier[k.toLowerCase()] = v;
      else if (Buffer.isBuffer(v)) carrier[k.toLowerCase()] = v.toString('utf8');
    }
  }

  const extractedCtx = propagation.extract(otelContext.active(), carrier);
  const tracer = trace.getTracer(TRACER_NAME);
  const cleanAttrs: Record<string, string | number | boolean> = {};
  for (const [k, v] of Object.entries(attributes)) {
    if (v !== undefined && v !== null) cleanAttrs[k] = v;
  }

  return otelContext.with(extractedCtx, () =>
    tracer.startActiveSpan(
      spanName,
      { kind: SpanKind.CONSUMER, attributes: cleanAttrs },
      async (span) => {
        try {
          const result = await fn(span);
          span.setStatus({ code: SpanStatusCode.OK });
          return result;
        } catch (err: any) {
          span.recordException(err);
          span.setStatus({
            code: SpanStatusCode.ERROR,
            message: err?.message || 'Consumer span failed',
          });
          throw err;
        } finally {
          span.end();
        }
      },
    ),
  );
}
