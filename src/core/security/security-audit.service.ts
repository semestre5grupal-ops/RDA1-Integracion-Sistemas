import { Injectable } from '@nestjs/common';
import * as fs from 'fs';
import * as path from 'path';

export type SecurityAuditEventType =
  | 'auth.login.success'
  | 'auth.login.failed'
  | 'auth.token.m2m_issued'
  | 'auth.token.m2m_rejected'
  | 'auth.access.denied_role'
  | 'auth.access.denied_scope'
  | 'auth.access.denied_bola'
  | 'auth.role.changed'
  | 'security.sensitive_attempt';

export interface SecurityAuditRecord {
  timestamp: string;
  event: SecurityAuditEventType | string;
  correlation_id: string;
  trace_id: string;
  span_id?: string;
  actor_id?: string | null;
  actor_role?: string | null;
  usuario_intentado?: string | null;
  client_id?: string | null;
  ip_origen: string;
  method?: string;
  path?: string;
  status_code?: number;
  razon?: string;
  metadata?: Record<string, unknown>;
}

const SENSITIVE_KEY_RE =
  /password|secret|authorization|access.?token|refresh.?token|api.?key|private.?key|cvv|cvc|card.?number/i;
const BEARER_RE = /\bBearer\s+\S+/gi;

function sanitizeValue(value: unknown, depth = 0): unknown {
  if (depth > 4 || value === null || value === undefined) return value;
  if (typeof value === 'string') {
    return value.replace(BEARER_RE, 'Bearer [REDACTED]').slice(0, 500);
  }
  if (Array.isArray(value)) {
    return value.slice(0, 20).map((item) => sanitizeValue(item, depth + 1));
  }
  if (typeof value === 'object') {
    const out: Record<string, unknown> = {};
    for (const [k, v] of Object.entries(value as Record<string, unknown>)) {
      out[k] = SENSITIVE_KEY_RE.test(k) ? '[REDACTED]' : sanitizeValue(v, depth + 1);
    }
    return out;
  }
  return value;
}

export function extractRequestAuditContext(req?: any): {
  correlation_id: string;
  trace_id: string;
  span_id: string;
  ip_origen: string;
  method: string;
  path: string;
  actor_id: string | null;
  actor_role: string | null;
} {
  const headers = req?.headers || {};
  const corrRaw = headers['x-correlation-id'];
  const correlation_id = Array.isArray(corrRaw) ? corrRaw[0] : corrRaw || `corr-audit-${Date.now()}`;

  const tpRaw = headers['traceparent'];
  const tp = Array.isArray(tpRaw) ? tpRaw[0] : tpRaw || '';
  const tpMatch = typeof tp === 'string'
    ? tp.match(/^00-([0-9a-f]{32})-([0-9a-f]{16})-[0-9a-f]{2}$/i)
    : null;

  const fwd = headers['x-forwarded-for'];
  const ipFromFwd = typeof fwd === 'string' ? fwd.split(',')[0].trim() : Array.isArray(fwd) ? fwd[0]?.trim() : '';
  const ip_origen = ipFromFwd || req?.ip || req?.socket?.remoteAddress || 'unknown';

  const method = req?.method || '';
  const rawPath = req?.originalUrl || req?.url || '';
  const cleanPath = typeof rawPath === 'string' ? rawPath.split('?')[0] : '';

  const user = req?.user;
  const serviceClient = req?.serviceClient;
  const actor_id = user?.id || user?.email || serviceClient?.sub || null;
  const actor_role = user?.app_metadata?.role || (serviceClient ? 'M2M_SERVICE' : null);

  return {
    correlation_id,
    trace_id: tpMatch?.[1] || '',
    span_id: tpMatch?.[2] || '',
    ip_origen,
    method,
    path: cleanPath,
    actor_id,
    actor_role,
  };
}

/**
 * Servicio inmutable (append-only) de auditoría de eventos de seguridad (Semana 11 §11.5).
 * Persiste registros estructurados JSON Lines en `logs/security/audit-YYYY-MM-DD.jsonl`
 * correlacionados con `correlation_id` y `trace_id` de OpenTelemetry (Semana 10).
 */
@Injectable()
export class SecurityAuditService {
  private readonly securityLogsDir = path.resolve(process.cwd(), 'logs', 'security');

  getAuditFilePath(date = new Date()): string {
    const day = date.toISOString().slice(0, 10);
    return path.join(this.securityLogsDir, `audit-${day}.jsonl`);
  }

  record(
    event: SecurityAuditEventType | string,
    details: Partial<Omit<SecurityAuditRecord, 'timestamp' | 'event'>> & { req?: any } = {},
  ): SecurityAuditRecord {
    const { req, metadata, ...rest } = details;
    const reqCtx = req ? extractRequestAuditContext(req) : null;

    const entry: SecurityAuditRecord = {
      timestamp: new Date().toISOString(),
      event,
      correlation_id: rest.correlation_id || reqCtx?.correlation_id || `corr-audit-${Date.now()}`,
      trace_id: rest.trace_id ?? reqCtx?.trace_id ?? '',
      ...(rest.span_id || reqCtx?.span_id ? { span_id: rest.span_id || reqCtx?.span_id } : {}),
      actor_id: rest.actor_id ?? reqCtx?.actor_id ?? null,
      actor_role: rest.actor_role ?? reqCtx?.actor_role ?? null,
      ...(rest.usuario_intentado ? { usuario_intentado: rest.usuario_intentado } : {}),
      ...(rest.client_id ? { client_id: rest.client_id } : {}),
      ip_origen: rest.ip_origen || reqCtx?.ip_origen || 'unknown',
      ...(rest.method || reqCtx?.method ? { method: rest.method || reqCtx?.method } : {}),
      ...(rest.path || reqCtx?.path ? { path: rest.path || reqCtx?.path } : {}),
      ...(typeof rest.status_code === 'number' ? { status_code: rest.status_code } : {}),
      ...(rest.razon ? { razon: String(rest.razon).slice(0, 240) } : {}),
      ...(metadata ? { metadata: sanitizeValue(metadata) as Record<string, unknown> } : {}),
    };

    try {
      if (!fs.existsSync(this.securityLogsDir)) {
        fs.mkdirSync(this.securityLogsDir, { recursive: true });
      }
      fs.appendFileSync(this.getAuditFilePath(), `${JSON.stringify(entry)}\n`, 'utf8');
    } catch {
      // Nunca romper el flujo principal si el sistema de archivos está en modo solo lectura.
    }

    return entry;
  }
}
