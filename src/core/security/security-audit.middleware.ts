import { Injectable, NestMiddleware } from '@nestjs/common';
import { NextFunction, Request, Response } from 'express';
import { SecurityAuditService } from './security-audit.service';

const SENSITIVE_ROUTE_RE =
  /^\/api\/v\d+\/(admin|esb|oauth2|clientes\/merge|facturas|nodes|observabilidad|inventory|reservas\/voucher-qr)/i;

/**
 * Middleware transversal de auditoría de seguridad (Semana 11 §11.5, pág. 21).
 *
 * Se ejecuta ANTES de los Guards de NestJS:
 * 1. Registra intentos sobre rutas sensibles antes de que el guard decida permitir o denegar.
 * 2. Al finalizar la respuesta, audita cualquier 401/403 (incluso los lanzados por Guards
 *    que nunca llegan a un Interceptor de NestJS) con `correlation_id`, `trace_id` e `ip_origen`.
 */
@Injectable()
export class SecurityAuditMiddleware implements NestMiddleware {
  constructor(private readonly securityAudit: SecurityAuditService) {}

  use(req: Request, res: Response, next: NextFunction): void {
    const rawPath = (req.originalUrl || req.url || '').split('?')[0];
    const isSensitive = SENSITIVE_ROUTE_RE.test(rawPath);

    if (isSensitive && req.method !== 'GET' && req.method !== 'HEAD' && req.method !== 'OPTIONS') {
      this.securityAudit.record('security.sensitive_attempt', {
        req,
        razon: 'pre_guard_sensitive_operation',
      });
    }

    res.on('finish', () => {
      const status = res.statusCode;
      if (status === 401) {
        this.securityAudit.record('auth.login.failed', {
          req,
          status_code: 401,
          razon: 'unauthorized_request',
        });
      } else if (status === 403) {
        this.securityAudit.record('auth.access.denied_role', {
          req,
          status_code: 403,
          razon: 'forbidden_access',
        });
      }
    });

    next();
  }
}
