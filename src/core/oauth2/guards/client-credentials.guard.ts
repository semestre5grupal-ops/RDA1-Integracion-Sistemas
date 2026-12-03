import {
  CanActivate,
  ExecutionContext,
  ForbiddenException,
  Injectable,
  Optional,
  UnauthorizedException,
} from '@nestjs/common';
import { Reflector } from '@nestjs/core';
import { OAUTH2_SCOPES_KEY } from '../decorators/require-scopes.decorator';
import { OAuth2InternalService } from '../oauth2-internal.service';
import { SecurityAuditService } from '../../security/security-audit.service';

@Injectable()
export class ClientCredentialsGuard implements CanActivate {
  constructor(
    private readonly oauth2Service: OAuth2InternalService,
    private readonly reflector: Reflector,
    @Optional() private readonly securityAudit?: SecurityAuditService,
  ) {}

  async canActivate(context: ExecutionContext): Promise<boolean> {
    const request = context.switchToHttp().getRequest();
    const authHeader: string | undefined = request?.headers?.authorization;

    if (!authHeader || !authHeader.startsWith('Bearer ')) {
      this.securityAudit?.record('auth.token.m2m_rejected', {
        req: request,
        status_code: 401,
        razon: 'missing_m2m_bearer_token',
      });
      throw new UnauthorizedException('Se requiere un token OAuth 2.0 M2M (Authorization: Bearer <token>).');
    }

    const token = authHeader.slice(7).trim();
    if (!token) {
      throw new UnauthorizedException('Token M2M vacío.');
    }

    let payload;
    try {
      payload = await this.oauth2Service.verifyAccessToken(token);
    } catch (err: any) {
      this.securityAudit?.record('auth.token.m2m_rejected', {
        req: request,
        status_code: 401,
        razon: err?.message || 'invalid_m2m_token',
      });
      throw err instanceof UnauthorizedException
        ? err
        : new UnauthorizedException('Token M2M inválido o expirado.');
    }

    request.serviceClient = payload;

    const targets = [
      typeof context.getHandler === 'function' ? context.getHandler() : null,
      typeof context.getClass === 'function' ? context.getClass() : null,
    ].filter(Boolean);

    const requiredScopes = targets.length > 0
      ? this.reflector.getAllAndOverride<string[]>(OAUTH2_SCOPES_KEY, targets)
      : null;

    if (!requiredScopes || requiredScopes.length === 0) {
      return true;
    }

    const tokenScopes = new Set<string>(
      Array.isArray(payload.scopes)
        ? payload.scopes
        : typeof payload.scope === 'string'
          ? payload.scope.split(/\s+/).filter(Boolean)
          : [],
    );

    const missingScopes = requiredScopes.filter((s) => !tokenScopes.has(s));
    if (missingScopes.length > 0) {
      this.securityAudit?.record('auth.access.denied_scope', {
        req: request,
        client_id: payload.sub,
        actor_id: payload.sub,
        actor_role: 'M2M_SERVICE',
        status_code: 403,
        razon: `insufficient_scope: faltan [${missingScopes.join(', ')}]`,
        metadata: { required_scopes: requiredScopes, granted_scopes: Array.from(tokenScopes) },
      });
      throw new ForbiddenException(
        `Insufficient scope: se requieren [${missingScopes.join(', ')}].`,
      );
    }

    return true;
  }
}
