import { Injectable, CanActivate, ExecutionContext, UnauthorizedException } from '@nestjs/common';
import { createClient } from '@supabase/supabase-js';
import { getCachedSupabaseUser, setCachedSupabaseUser } from '../auth/supabase-token-cache';

@Injectable()
export class SupabaseAuthGuard implements CanActivate {
  /**
   * Se leen las tres convenciones porque el proyecto tiene las variables con
   * nombres distintos segun donde vive cada despliegue: el `.env` del BACKEND usa
   * `SUPABASE_URL` + `SUPABASE_PUBLISHABLE_KEY` (los nombres nuevos de Supabase,
   * `sb_publishable_...`), mientras que el frontend las expone como `VITE_*`.
   *
   * Antes solo se aceptaban `VITE_*` y `SUPABASE_KEY`, y en el backend ninguna de
   * las dos existe: el guard caia en `placeholder`, `getUser` fallaba SIEMPRE y
   * toda ruta protegida devolvia 401. Se aniaden los nombres que el `.env` real
   * usa, y el orden pone primero los `VITE_*` para no cambiar el comportamiento
   * si estan definidos.
   */
  private supabaseUrl =
    process.env.VITE_SUPABASE_URL || process.env.SUPABASE_URL;
  private supabaseKey =
    process.env.VITE_SUPABASE_ANON_KEY ||
    process.env.SUPABASE_PUBLISHABLE_KEY ||
    process.env.SUPABASE_KEY ||
    process.env.SUPABASE_SECRET_KEY;
  private supabase;

  constructor() {
    if (!this.supabaseUrl || !this.supabaseKey) {
      console.warn('⚠️ Supabase credentials not found in env vars. Check VITE_SUPABASE_URL and VITE_SUPABASE_ANON_KEY');
    }
    this.supabase = createClient(this.supabaseUrl || 'https://placeholder.supabase.co', this.supabaseKey || 'placeholder');
  }

  async canActivate(context: ExecutionContext): Promise<boolean> {
    const request = context.switchToHttp().getRequest();
    const authHeader = request.headers.authorization;

    if (!authHeader) {
      const allowEvaluationHeaders = this.allowEvaluationHeaders(request);
      const configuredTestAdminKey = process.env.SECURITY_TEST_ADMIN_KEY?.trim();
      const adminKey = request.headers['x-admin-key'];
      if (
        allowEvaluationHeaders &&
        configuredTestAdminKey &&
        adminKey === configuredTestAdminKey
      ) {
        request.user = {
          id: 'admin-local-eval',
          email: 'admin@booking.com',
          app_metadata: { role: 'admin' },
        };
        return true;
      }

      // Soporte para evaluación de roles Cátedra RDA2 (§5) vía cabecera técnica solo en test/local habilitado
      const roleHeader = request.headers['x-role'];
      if (allowEvaluationHeaders && roleHeader) {
        const rolNorm = String(roleHeader).toLowerCase();
        request.user = {
          id: `eval-${rolNorm}`,
          email: `${rolNorm}@booking.com`,
          app_metadata: { role: rolNorm },
        };
        return true;
      }

      throw new UnauthorizedException('No se proporcionó un token de autorización válido.');
    }

    const parts = authHeader.split(' ');
    if (parts.length !== 2 || parts[0] !== 'Bearer') {
      throw new UnauthorizedException('El formato del token debe ser "Bearer [token]"');
    }

    const token = parts[1];
    this.validarClaimsBasicosJwt(token);

    const cachedUser = getCachedSupabaseUser(token);
    if (cachedUser) {
      request.user = cachedUser;
      return true;
    }

    // Se valida el token de forma segura contra el servidor de Supabase
    // Esto previene que se falsifiquen tokens en Base64
    const { data, error } = await this.supabase.auth.getUser(token);

    if (error || !data.user) {
      throw new UnauthorizedException(`Token inválido o expirado: ${error?.message || 'Usuario no encontrado'}`);
    }

    setCachedSupabaseUser(token, data.user);
    // Inyectar el usuario validado en el objeto de la petición para que los controladores lo usen
    request.user = data.user;
    return true;
  }

  /**
   * Verificación previa de claims estándar JWT (Semana 11 §11.1):
   * comprueba presencia de `sub`, expiración `exp`, `aud` y `iss` (si aplica)
   * antes de consultar caché o Supabase. La firma siempre se valida en Supabase.
   */
  private validarClaimsBasicosJwt(token: string): void {
    const segments = token.split('.');
    if (segments.length !== 3) return;
    let payload: Record<string, any>;
    try {
      payload = JSON.parse(Buffer.from(segments[1], 'base64url').toString('utf8'));
    } catch {
      throw new UnauthorizedException('Token JWT malformado.');
    }

    if (!payload.sub || typeof payload.sub !== 'string') {
      throw new UnauthorizedException('Token JWT inválido: falta claim sub.');
    }
    if (typeof payload.exp === 'number' && payload.exp * 1000 <= Date.now()) {
      throw new UnauthorizedException('Token expirado (claim exp vencido).');
    }
    if (payload.aud && payload.aud !== 'authenticated' && payload.aud !== 'service_role') {
      throw new UnauthorizedException('Token JWT inválido: audiencia no autorizada.');
    }
    if (
      this.supabaseUrl &&
      payload.iss &&
      typeof payload.iss === 'string' &&
      !payload.iss.startsWith(this.supabaseUrl.replace(/\/+$/, ''))
    ) {
      throw new UnauthorizedException('Token JWT inválido: emisor (iss) no confiable.');
    }
  }

  private allowEvaluationHeaders(request: {
    ip?: string;
    socket?: { remoteAddress?: string };
  }): boolean {
    const environment = process.env.NODE_ENV?.toLowerCase();
    if (environment === 'test') return true;
    if (process.env.SECURITY_ALLOW_TEST_AUTH !== 'true' || environment === 'production') {
      return false;
    }

    const address = request.ip || request.socket?.remoteAddress;
    return address === '::1' || address === '127.0.0.1' || address === '::ffff:127.0.0.1';
  }
}
