import {
  CanActivate,
  ExecutionContext,
  ForbiddenException,
  Injectable,
  Optional,
  SetMetadata,
  UnauthorizedException,
} from '@nestjs/common';
import { Reflector } from '@nestjs/core';
import { esAdministrador } from '../auth/administradores';
import { normalizarRol, Rol } from '../auth/roles.enum';
import { SecurityAuditService } from '../security/security-audit.service';

export const OWNERSHIP_PARAM_KEY = 'bola_ownership_param';

/**
 * Declara el nombre del parámetro de ruta que identifica al propietario del recurso
 * (ej. `@OwnershipParam('cliente')` en `GET /esb/aggregate/mis-reservas/:cliente`).
 */
export const OwnershipParam = (paramName: string) => SetMetadata(OWNERSHIP_PARAM_KEY, paramName);

export function assertResourceOwnership(params: {
  user: any;
  targetOwnerId?: string | null;
  targetOwnerEmail?: string | null;
  resourceDescription?: string;
  securityAudit?: SecurityAuditService;
  req?: any;
}): void {
  const { user, targetOwnerId, targetOwnerEmail, resourceDescription, securityAudit, req } = params;
  if (!user) {
    throw new UnauthorizedException('Autenticación requerida para verificar propiedad del recurso.');
  }

  const appRole = normalizarRol(user.app_metadata?.role);
  if (esAdministrador(user) || appRole === Rol.ADMIN) {
    return;
  }

  const userId = typeof user.id === 'string' ? user.id.trim() : '';
  const userEmail = typeof user.email === 'string' ? user.email.trim().toLowerCase() : '';

  const ownerIdNorm = typeof targetOwnerId === 'string' ? targetOwnerId.trim() : '';
  const ownerEmailNorm = typeof targetOwnerEmail === 'string' ? targetOwnerEmail.trim().toLowerCase() : '';

  const matchesId = !!ownerIdNorm && !!userId && ownerIdNorm === userId;
  const matchesEmail = !!ownerEmailNorm && !!userEmail && ownerEmailNorm === userEmail;
  // También permite cuando el parámetro de ruta `:cliente` contiene el email del propio usuario
  const matchesIdAsEmail = !!ownerIdNorm && !!userEmail && ownerIdNorm.toLowerCase() === userEmail;

  if (!matchesId && !matchesEmail && !matchesIdAsEmail) {
    securityAudit?.record('auth.access.denied_bola', {
      req,
      actor_id: userId || userEmail || null,
      actor_role: appRole || Rol.CLIENTE,
      status_code: 403,
      razon: 'bola_resource_ownership_mismatch',
      metadata: {
        resource: resourceDescription || 'recurso_protegido',
        attempted_owner: ownerIdNorm || ownerEmailNorm || 'unknown',
      },
    });
    throw new ForbiddenException(
      'Acceso denegado (403 Forbidden — BOLA/IDOR): solo puede acceder o modificar sus propios recursos.',
    );
  }
}

/**
 * Guard de Mitigación BOLA / IDOR (OWASP API1 — Semana 11 §11.2 ABAC puntual):
 * debe colocarse DESPUÉS de `SupabaseAuthGuard`.
 * Si el usuario es ADMIN permite el paso; si es CLIENTE exige que el parámetro
 * de ruta coincida con `req.user.id` o `req.user.email`.
 */
@Injectable()
export class ResourceOwnershipGuard implements CanActivate {
  constructor(
    private readonly reflector: Reflector,
    @Optional() private readonly securityAudit?: SecurityAuditService,
  ) {}

  canActivate(context: ExecutionContext): boolean {
    const paramName =
      this.reflector.getAllAndOverride<string>(OWNERSHIP_PARAM_KEY, [
        context.getHandler(),
        context.getClass(),
      ]) || 'cliente';

    const request = context.switchToHttp().getRequest();
    const target = request?.params?.[paramName];

    assertResourceOwnership({
      user: request?.user,
      targetOwnerId: target,
      targetOwnerEmail: target,
      resourceDescription: `${request?.method || 'GET'} ${request?.originalUrl || request?.url || paramName}`,
      securityAudit: this.securityAudit,
      req: request,
    });

    return true;
  }
}
