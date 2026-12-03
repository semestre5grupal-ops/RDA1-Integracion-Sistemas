import { SetMetadata } from '@nestjs/common';

export const OAUTH2_SCOPES_KEY = 'oauth2_required_scopes';

/**
 * Exige que el token OAuth 2.0 M2M (client_credentials) incluya todos los scopes indicados.
 * Ejemplo: @RequireScopes('payments:process')
 */
export const RequireScopes = (...scopes: string[]) => SetMetadata(OAUTH2_SCOPES_KEY, scopes);
