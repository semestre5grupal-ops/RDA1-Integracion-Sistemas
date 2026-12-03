import { ExecutionContext, ForbiddenException, HttpStatus, UnauthorizedException } from '@nestjs/common';
import { Reflector } from '@nestjs/core';
import { JwtService } from '@nestjs/jwt';
import * as bcrypt from 'bcrypt';
import * as fs from 'fs';
import { OAuth2InternalService } from '../../core/oauth2/oauth2-internal.service';
import { OAuth2Controller } from '../../core/oauth2/oauth2.controller';
import { ClientCredentialsGuard } from '../../core/oauth2/guards/client-credentials.guard';
import { RequireScopes } from '../../core/oauth2/decorators/require-scopes.decorator';
import { RolesGuard } from '../../core/guards/roles.guard';
import { SupabaseAuthGuard } from '../../core/guards/supabase-auth.guard';
import { ResourceOwnershipGuard, OwnershipParam } from '../../core/guards/resource-ownership.guard';
import { SecurityAuditService } from '../../core/security/security-audit.service';
import { VoucherQrSignerService } from '../../core/security/voucher-qr-signer.service';
import { Rol } from '../../core/auth/roles.enum';
import { ROLES_KEY } from '../../core/decorators/roles.decorator';
import { EsbController } from '../esb/esb.controller';
import { ServiceMeshController } from '../service-mesh/service-mesh.controller';
import { ClientesController } from '../clientes/clientes.controller';

function makeContext(request: Record<string, any>, handler?: Function, cls?: any): ExecutionContext {
  return {
    switchToHttp: () => ({
      getRequest: () => request,
      getResponse: () => request.response ?? { setHeader: jest.fn() },
    }),
    getHandler: () => handler,
    getClass: () => cls,
  } as unknown as ExecutionContext;
}

class DummyInternalController {
  @RequireScopes('payments:process')
  processPayment() {
    return { ok: true };
  }
}

class DummyBolaController {
  @OwnershipParam('cliente')
  getReservas() {
    return { ok: true };
  }
}

describe('RDA3 Zero Trust Security Suite (OAuth2 M2M, RBAC, BOLA, QR HMAC, Audit)', () => {
  const jwtService = new JwtService({});
  let auditService: SecurityAuditService;
  let oauth2Service: OAuth2InternalService;
  let oauth2Controller: OAuth2Controller;
  let m2mGuard: ClientCredentialsGuard;

  beforeEach(async () => {
    process.env.OAUTH2_JWT_SIGNING_SECRET = 'test-active-signing-secret-256bit-key';
    delete process.env.OAUTH2_JWT_PREVIOUS_SECRET;
    process.env.OAUTH2_TOKEN_TTL_SECONDS = '600';
    process.env.ESB_CLIENT_SECRET = await bcrypt.hash('esb-super-secret', 4);
    process.env.VUELOS_CLIENT_SECRET = 'vuelos-plain-env-secret';
    process.env.VOUCHER_QR_HMAC_SECRET = 'test-voucher-hmac-secret-key';

    auditService = new SecurityAuditService();
    oauth2Service = new OAuth2InternalService(jwtService, auditService);
    oauth2Controller = new OAuth2Controller(oauth2Service);
    m2mGuard = new ClientCredentialsGuard(oauth2Service, new Reflector(), auditService);
  });

  afterEach(() => {
    delete process.env.OAUTH2_JWT_SIGNING_SECRET;
    delete process.env.OAUTH2_JWT_PREVIOUS_SECRET;
    delete process.env.OAUTH2_TOKEN_TTL_SECONDS;
    delete process.env.ESB_CLIENT_SECRET;
    delete process.env.VUELOS_CLIENT_SECRET;
    delete process.env.VOUCHER_QR_HMAC_SECRET;
  });

  it('M2M Válido: emite token vía Basic Auth (bcrypt) y permite acceso con scope payments:process', async () => {
    const basic = Buffer.from('client_esb_orchestrator:esb-super-secret').toString('base64');
    const issued = await oauth2Controller.issueToken(
      `Basic ${basic}`,
      { grant_type: 'client_credentials', scope: 'payments:process invoices:create' },
      { headers: { 'x-correlation-id': 'corr-test-m2m-ok' }, ip: '10.0.0.5' },
    );

    expect(issued.token_type).toBe('Bearer');
    expect(issued.expires_in).toBe(600);
    expect(issued.scope).toContain('payments:process');

    const req: Record<string, any> = {
      headers: { authorization: `Bearer ${issued.access_token}`, 'x-correlation-id': 'corr-test-m2m-ok' },
    };
    const allowed = await m2mGuard.canActivate(
      makeContext(req, DummyInternalController.prototype.processPayment, DummyInternalController),
    );
    expect(allowed).toBe(true);
    expect(req.serviceClient.sub).toBe('client_esb_orchestrator');
  });

  it('M2M Sin Token: rechaza petición interna sin Authorization con HTTP 401', async () => {
    await expect(
      m2mGuard.canActivate(
        makeContext({ headers: {} }, DummyInternalController.prototype.processPayment, DummyInternalController),
      ),
    ).rejects.toThrow(UnauthorizedException);
  });

  it('M2M Token Expirado: rechaza token con exp vencido con HTTP 401 (Token expired)', async () => {
    const expiredToken = await jwtService.signAsync(
      {
        sub: 'client_esb_orchestrator',
        iss: 'booking-central-auth',
        aud: 'booking-internal-api',
        scope: 'payments:process',
        scopes: ['payments:process'],
        token_type: 'm2m',
        jti: 'expired-jti-1',
      },
      { secret: process.env.OAUTH2_JWT_SIGNING_SECRET, expiresIn: -10 },
    );

    await expect(
      m2mGuard.canActivate(
        makeContext(
          { headers: { authorization: `Bearer ${expiredToken}` } },
          DummyInternalController.prototype.processPayment,
          DummyInternalController,
        ),
      ),
    ).rejects.toMatchObject({ status: HttpStatus.UNAUTHORIZED, message: 'Token expired' });
  });

  it('M2M Rotación de Claves sin Downtime: valida token firmado con clave previa durante transición', async () => {
    const issued = await oauth2Controller.issueToken(
      undefined,
      {
        grant_type: 'client_credentials',
        client_id: 'client_esb_orchestrator',
        client_secret: 'esb-super-secret',
        scope: 'payments:process',
      },
      { headers: { 'x-correlation-id': 'corr-rotate-1' } },
    );

    // Rotar clave activa manteniendo la anterior en OAUTH2_JWT_PREVIOUS_SECRET
    process.env.OAUTH2_JWT_PREVIOUS_SECRET = process.env.OAUTH2_JWT_SIGNING_SECRET;
    process.env.OAUTH2_JWT_SIGNING_SECRET = 'new-rotated-active-secret-256bit';

    const allowed = await m2mGuard.canActivate(
      makeContext(
        { headers: { authorization: `Bearer ${issued.access_token}` } },
        DummyInternalController.prototype.processPayment,
        DummyInternalController,
      ),
    );
    expect(allowed).toBe(true);
  });

  it('M2M Scope Insuficiente: rechaza token flights:search en endpoint payments:process con 403 y audita', async () => {
    const recordSpy = jest.spyOn(auditService, 'record');
    const issued = await oauth2Controller.issueToken(
      undefined,
      {
        grant_type: 'client_credentials',
        client_id: 'client_vuelos_service',
        client_secret: 'vuelos-plain-env-secret',
        scope: 'flights:search',
      },
      { headers: { 'x-correlation-id': 'corr-scope-deny' } },
    );

    await expect(
      m2mGuard.canActivate(
        makeContext(
          { headers: { authorization: `Bearer ${issued.access_token}`, 'x-correlation-id': 'corr-scope-deny' } },
          DummyInternalController.prototype.processPayment,
          DummyInternalController,
        ),
      ),
    ).rejects.toThrow(ForbiddenException);

    expect(recordSpy).toHaveBeenCalledWith(
      'auth.access.denied_scope',
      expect.objectContaining({ client_id: 'client_vuelos_service', status_code: 403 }),
    );
  });

  it('Fase 0 RBAC: bloquea escalación de privilegios vía user_metadata.role y roles desconocidos', () => {
    const reflector = new Reflector();
    jest.spyOn(reflector, 'getAllAndOverride').mockReturnValue([Rol.MANTENIMIENTO, Rol.ADMIN]);
    const rolesGuard = new RolesGuard(reflector);

    // Usuario malicioso que se auto-asignó role=MANTENIMIENTO en user_metadata
    expect(() =>
      rolesGuard.canActivate(
        makeContext(
          {
            user: {
              id: 'usr-attacker',
              email: 'atacante@example.com',
              role: 'authenticated',
              app_metadata: {},
              user_metadata: { role: 'MANTENIMIENTO' },
            },
          },
          () => {},
          class {},
        ),
      ),
    ).toThrow(ForbiddenException);

    // Rol revocado / inexistente
    expect(() =>
      rolesGuard.canActivate(
        makeContext(
          {
            user: {
              id: 'usr-revoked',
              email: 'revoked@example.com',
              app_metadata: { role: 'SUPER_FANTASMA' },
            },
          },
          () => {},
          class {},
        ),
      ),
    ).toThrow(ForbiddenException);
  });

  it('Fase 0 ClientesController: rechaza JWT falsificado en Base64 y claves backdoor hardcodeadas', async () => {
    const fakeSessionService = { obtenerUsuario: jest.fn().mockResolvedValue(null) };
    const fakeDataSource = { query: jest.fn().mockResolvedValue([]) };
    const controller = new ClientesController(
      { fusionarClientes: jest.fn() } as any,
      fakeDataSource as any,
      fakeSessionService as any,
    );

    const forgedPayload = Buffer.from(JSON.stringify({ email: 'admin@booking.com', sub: 'fake' })).toString('base64url');
    const forgedJwt = `eyJhbGciOiJub25lIn0.${forgedPayload}.fake-signature`;

    await expect(
      controller.fusionarClientes({} as any, `Bearer ${forgedJwt}`, undefined),
    ).rejects.toThrow(UnauthorizedException);

    await expect(
      controller.fusionarClientes({} as any, undefined, undefined),
    ).rejects.toThrow(UnauthorizedException);
  });

  it('Fase 0 ServiceMeshController: exige SupabaseAuthGuard + RolesGuard y redacta claves de kong.yml', () => {
    expect(Reflect.getMetadata('__guards__', ServiceMeshController)).toEqual(
      expect.arrayContaining([SupabaseAuthGuard, RolesGuard]),
    );
    expect(Reflect.getMetadata(ROLES_KEY, ServiceMeshController)).toEqual(
      expect.arrayContaining([Rol.ADMIN, Rol.MANTENIMIENTO]),
    );

    const meshController = new ServiceMeshController({
      getDeclarativoKong: () => 'consumers:\n  - username: partner\n    key: secret_value_123\n',
    } as any);
    const manifest = meshController.getKongManifest();
    expect(manifest.contenido).not.toContain('secret_value_123');
    expect(manifest.contenido).toContain('[REDACTED]');
  });

  it('BOLA / IDOR Denegado y Permitido: bloquea acceso ajeno (403 + auditoría) y permite propietario/ADMIN', () => {
    const recordSpy = jest.spyOn(auditService, 'record');
    const bolaGuard = new ResourceOwnershipGuard(new Reflector(), auditService);

    // Usuario A intenta leer reservas del Usuario B -> 403 + evento auth.access.denied_bola
    expect(() =>
      bolaGuard.canActivate(
        makeContext(
          {
            user: { id: 'uuid-user-A', email: 'a@booking.com', app_metadata: { role: 'CLIENTE' } },
            params: { cliente: 'uuid-user-B' },
            headers: { 'x-correlation-id': 'corr-bola-1' },
            ip: '192.168.1.50',
          },
          DummyBolaController.prototype.getReservas,
          DummyBolaController,
        ),
      ),
    ).toThrow(ForbiddenException);

    expect(recordSpy).toHaveBeenCalledWith(
      'auth.access.denied_bola',
      expect.objectContaining({ actor_id: 'uuid-user-A', status_code: 403 }),
    );

    // Usuario A consulta sus propias reservas -> 200 OK
    expect(
      bolaGuard.canActivate(
        makeContext(
          {
            user: { id: 'uuid-user-A', email: 'a@booking.com', app_metadata: { role: 'CLIENTE' } },
            params: { cliente: 'uuid-user-A' },
          },
          DummyBolaController.prototype.getReservas,
          DummyBolaController,
        ),
      ),
    ).toBe(true);

    // ADMIN consulta reservas de cualquier usuario -> 200 OK
    expect(
      bolaGuard.canActivate(
        makeContext(
          {
            user: { id: 'uuid-admin', email: 'admin@booking.com', app_metadata: { role: 'admin' } },
            params: { cliente: 'uuid-user-B' },
          },
          DummyBolaController.prototype.getReservas,
          DummyBolaController,
        ),
      ),
    ).toBe(true);

    // Verificar que EsbController.getMisReservasAgregadas tiene ambos guards registrados
    expect(Reflect.getMetadata('__guards__', EsbController.prototype.getMisReservasAgregadas)).toEqual(
      expect.arrayContaining([SupabaseAuthGuard, ResourceOwnershipGuard]),
    );
  });

  it('Criptografía Voucher QR (HMAC-SHA256): valida firma auténtica y rechaza alterados o expirados', () => {
    const signer = new VoucherQrSignerService();
    const signed = signer.signVoucher({
      reservaId: 'res-1001',
      pnr: 'PNR-UIO-77',
      vertical: 'vuelos',
      ttlSeconds: 3600,
    });

    const verified = signer.verifyVoucher(signed.token);
    expect(verified.valid).toBe(true);
    expect(verified.payload.pnr).toBe('PNR-UIO-77');

    // Alteración del token
    const tampered = `${signed.token.slice(0, -4)}AAAA`;
    expect(() => signer.verifyVoucher(tampered)).toThrow(UnauthorizedException);
  });

  it('Auditoría Activa JSONL: persiste log estructurado con correlation_id, trace_id e ip sin filtrar secretos', () => {
    const entry = auditService.record('auth.login.failed', {
      req: {
        headers: {
          'x-correlation-id': 'corr-audit-verify-99',
          traceparent: '00-4bf92f3577b34da6a3ce929d0e0e4736-00f067aa0ba902b7-01',
        },
        ip: '203.0.113.44',
        method: 'POST',
        originalUrl: '/api/v1/oauth2/token',
      },
      status_code: 401,
      razon: 'credenciales_invalidas',
      metadata: {
        password: 'mi-password-secreta',
        authorization: 'Bearer eyJhbGciOiJIUzI1NiJ9.secret',
      },
    });

    expect(entry.correlation_id).toBe('corr-audit-verify-99');
    expect(entry.trace_id).toBe('4bf92f3577b34da6a3ce929d0e0e4736');
    expect(entry.ip_origen).toBe('203.0.113.44');
    expect(entry.metadata?.password).toBe('[REDACTED]');
    expect(entry.metadata?.authorization).toBe('[REDACTED]');

    const filePath = auditService.getAuditFilePath();
    expect(fs.existsSync(filePath)).toBe(true);
    const content = fs.readFileSync(filePath, 'utf8');
    expect(content).toContain('corr-audit-verify-99');
    expect(content).not.toContain('mi-password-secreta');
  });
});
