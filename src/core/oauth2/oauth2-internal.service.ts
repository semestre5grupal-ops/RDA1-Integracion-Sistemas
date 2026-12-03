import { Injectable, Optional, UnauthorizedException, BadRequestException } from '@nestjs/common';
import { JwtService } from '@nestjs/jwt';
import * as bcrypt from 'bcrypt';
import { createHash, randomUUID, timingSafeEqual } from 'crypto';
import { SecurityAuditService } from '../security/security-audit.service';

export interface OAuth2ClientDefinition {
  clientId: string;
  /** Puede ser un hash bcrypt ($2a$/$2b$/$2y$) o un secreto cargado por variable de entorno. */
  secret: string;
  allowedScopes: string[];
}

export interface M2MTokenPayload {
  sub: string;
  iss: string;
  aud: string;
  scope: string;
  scopes: string[];
  token_type: 'm2m';
  jti: string;
  iat?: number;
  exp?: number;
}

export interface IssuedTokenResponse {
  access_token: string;
  token_type: 'Bearer';
  expires_in: number;
  scope: string;
}

const DEFAULT_CLIENT_SCOPES: Record<string, { envVar: string; scopes: string[] }> = {
  client_esb_orchestrator: {
    envVar: 'ESB_CLIENT_SECRET',
    scopes: ['payments:process', 'invoices:create', 'inventory:reserve', 'customers:merge'],
  },
  client_vuelos_service: {
    envVar: 'VUELOS_CLIENT_SECRET',
    scopes: ['flights:search', 'flights:hold', 'flights:book'],
  },
  client_autos_service: {
    envVar: 'AUTOS_CLIENT_SECRET',
    scopes: ['cars:search', 'cars:rent'],
  },
  client_alojamientos_service: {
    envVar: 'ALOJAMIENTOS_CLIENT_SECRET',
    scopes: ['hotels:search', 'hotels:book'],
  },
  client_atracciones_service: {
    envVar: 'ATRACCIONES_CLIENT_SECRET',
    scopes: ['tours:search', 'tours:book'],
  },
};

const BCRYPT_HASH_RE = /^\$2[aby]\$\d{2}\$/;

@Injectable()
export class OAuth2InternalService {
  private readonly issuer = process.env.OAUTH2_JWT_ISSUER || 'booking-central-auth';
  private readonly audience = process.env.OAUTH2_JWT_AUDIENCE || 'booking-internal-api';

  constructor(
    private readonly jwtService: JwtService,
    @Optional() private readonly securityAudit?: SecurityAuditService,
  ) {}

  private getSigningSecret(): string {
    const secret = process.env.OAUTH2_JWT_SIGNING_SECRET?.trim();
    if (secret) return secret;
    if (process.env.NODE_ENV === 'production') {
      throw new UnauthorizedException('OAUTH2_JWT_SIGNING_SECRET no configurado en producción.');
    }
    return 'dev-only-ephemeral-oauth2-signing-key-change-in-env';
  }

  private getPreviousSecret(): string | null {
    const prev = process.env.OAUTH2_JWT_PREVIOUS_SECRET?.trim();
    return prev || null;
  }

  /** TTL acotado entre 5 y 15 minutos (300–900 s), por defecto 10 minutos (600 s). */
  private getTokenTtlSeconds(): number {
    const raw = Number(process.env.OAUTH2_TOKEN_TTL_SECONDS || 600);
    if (!Number.isFinite(raw)) return 600;
    return Math.min(Math.max(Math.trunc(raw), 300), 900);
  }

  /** Carga clientes M2M desde `SERVICE_OAUTH_CLIENTS_JSON` y variables de entorno dedicadas. */
  loadClients(): Map<string, OAuth2ClientDefinition> {
    const map = new Map<string, OAuth2ClientDefinition>();

    for (const [clientId, def] of Object.entries(DEFAULT_CLIENT_SCOPES)) {
      const secret = process.env[def.envVar]?.trim();
      if (secret) {
        map.set(clientId, { clientId, secret, allowedScopes: def.scopes });
      }
    }

    const rawJson = process.env.SERVICE_OAUTH_CLIENTS_JSON?.trim();
    if (rawJson) {
      try {
        const parsed = JSON.parse(rawJson);
        if (Array.isArray(parsed)) {
          for (const item of parsed) {
            if (item?.client_id && item?.client_secret) {
              const scopes = Array.isArray(item.scopes)
                ? item.scopes.map(String)
                : typeof item.scope === 'string'
                  ? item.scope.split(/\s+/).filter(Boolean)
                  : DEFAULT_CLIENT_SCOPES[item.client_id]?.scopes || [];
              map.set(String(item.client_id), {
                clientId: String(item.client_id),
                secret: String(item.client_secret),
                allowedScopes: scopes,
              });
            }
          }
        }
      } catch {
        // Ignorar JSON malformado en env; ningún cliente corrupto se registra.
      }
    }

    return map;
  }

  private async verifyClientSecret(providedSecret: string, storedSecret: string): Promise<boolean> {
    if (!providedSecret || !storedSecret) return false;
    if (BCRYPT_HASH_RE.test(storedSecret)) {
      return bcrypt.compare(providedSecret, storedSecret);
    }
    const a = createHash('sha256').update(providedSecret, 'utf8').digest();
    const b = createHash('sha256').update(storedSecret, 'utf8').digest();
    return timingSafeEqual(a, b);
  }

  async issueClientCredentialsToken(params: {
    grantType?: string;
    clientId?: string;
    clientSecret?: string;
    requestedScope?: string;
    req?: any;
  }): Promise<IssuedTokenResponse> {
    if (params.grantType !== 'client_credentials') {
      this.securityAudit?.record('auth.token.m2m_rejected', {
        req: params.req,
        client_id: params.clientId || null,
        status_code: 400,
        razon: 'unsupported_grant_type',
      });
      throw new BadRequestException('unsupported_grant_type: solo se admite grant_type=client_credentials.');
    }

    const clientId = (params.clientId || '').trim();
    const clientSecret = params.clientSecret || '';
    const clients = this.loadClients();
    const client = clients.get(clientId);

    if (!client || !(await this.verifyClientSecret(clientSecret, client.secret))) {
      this.securityAudit?.record('auth.token.m2m_rejected', {
        req: params.req,
        client_id: clientId || null,
        status_code: 401,
        razon: 'invalid_client_credentials',
      });
      throw new UnauthorizedException('Credenciales de cliente OAuth 2.0 inválidas.');
    }

    // Principio de menor privilegio: si pide scopes, todos deben estar permitidos; si no, otorga los mínimos del cliente
    const requested = (params.requestedScope || '')
      .split(/\s+/)
      .map((s) => s.trim())
      .filter(Boolean);

    const grantedScopes = requested.length > 0
      ? requested.filter((s) => client.allowedScopes.includes(s))
      : [...client.allowedScopes];

    if (requested.length > 0 && grantedScopes.length !== requested.length) {
      const denied = requested.filter((s) => !client.allowedScopes.includes(s));
      this.securityAudit?.record('auth.token.m2m_rejected', {
        req: params.req,
        client_id: clientId,
        status_code: 403,
        razon: `invalid_scope: ${denied.join(', ')}`,
      });
      throw new UnauthorizedException(`Scope no autorizado para ${clientId}: ${denied.join(', ')}`);
    }

    const ttlSeconds = this.getTokenTtlSeconds();
    const jti = randomUUID();
    const scopeStr = grantedScopes.join(' ');

    const payload: Omit<M2MTokenPayload, 'iat' | 'exp'> = {
      sub: client.clientId,
      iss: this.issuer,
      aud: this.audience,
      scope: scopeStr,
      scopes: grantedScopes,
      token_type: 'm2m',
      jti,
    };

    const accessToken = await this.jwtService.signAsync(payload, {
      secret: this.getSigningSecret(),
      expiresIn: ttlSeconds,
      algorithm: 'HS256',
      header: { alg: 'HS256', typ: 'JWT', kid: 'active' },
    });

    this.securityAudit?.record('auth.token.m2m_issued', {
      req: params.req,
      client_id: client.clientId,
      actor_id: client.clientId,
      actor_role: 'M2M_SERVICE',
      status_code: 200,
      metadata: { jti, scopes: grantedScopes, expires_in: ttlSeconds },
    });

    return {
      access_token: accessToken,
      token_type: 'Bearer',
      expires_in: ttlSeconds,
      scope: scopeStr,
    };
  }

  /**
   * Verifica un token M2M soportando rotación de claves sin downtime (Semana 11 §11.4):
   * intenta validar primero con la clave activa y, si falla por firma y existe clave previa,
   * valida con `OAUTH2_JWT_PREVIOUS_SECRET`.
   */
  async verifyAccessToken(token: string): Promise<M2MTokenPayload> {
    const secrets = [this.getSigningSecret()];
    const prev = this.getPreviousSecret();
    if (prev && prev !== secrets[0]) {
      secrets.push(prev);
    }

    let lastError: any = null;
    for (const secret of secrets) {
      try {
        const decoded = await this.jwtService.verifyAsync<M2MTokenPayload>(token, {
          secret,
          issuer: this.issuer,
          audience: this.audience,
          algorithms: ['HS256'],
        });
        if (decoded?.token_type !== 'm2m' || !decoded?.sub) {
          throw new UnauthorizedException('Token inválido: no corresponde a un token M2M.');
        }
        return decoded;
      } catch (err: any) {
        lastError = err;
        if (err?.name === 'TokenExpiredError') {
          throw new UnauthorizedException('Token expired');
        }
      }
    }

    throw new UnauthorizedException(lastError?.message || 'Token M2M inválido.');
  }
}
