import { Body, Controller, Headers, HttpCode, HttpStatus, Post, Req, Version } from '@nestjs/common';
import { ApiOperation, ApiResponse, ApiTags } from '@nestjs/swagger';
import { OAuth2InternalService } from './oauth2-internal.service';

@ApiTags('OAuth 2.0 M2M Authorization Server (Zero Trust)')
@Controller('oauth2')
export class OAuth2Controller {
  constructor(private readonly oauth2Service: OAuth2InternalService) {}

  @Post('token')
  @Version(['1', '2'])
  @HttpCode(HttpStatus.OK)
  @ApiOperation({
    summary: 'Emitir Access Token M2M (OAuth 2.0 Client Credentials)',
    description:
      'Soporta autenticación por cabecera Authorization: Basic base64(client_id:client_secret) ' +
      'o por cuerpo application/x-www-form-urlencoded (client_id, client_secret, grant_type=client_credentials, scope).',
  })
  @ApiResponse({ status: 200, description: 'Token JWT M2M de vida corta emitido exitosamente.' })
  @ApiResponse({ status: 400, description: 'grant_type no soportado.' })
  @ApiResponse({ status: 401, description: 'Credenciales de servicio inválidas o scope no permitido.' })
  async issueToken(
    @Headers('authorization') authHeader?: string,
    @Body() body?: Record<string, any>,
    @Req() req?: any,
  ) {
    let clientId = body?.client_id;
    let clientSecret = body?.client_secret;

    if (authHeader && authHeader.toLowerCase().startsWith('basic ')) {
      const encoded = authHeader.slice(6).trim();
      const decoded = Buffer.from(encoded, 'base64').toString('utf8');
      const idx = decoded.indexOf(':');
      if (idx > 0) {
        clientId = decoded.slice(0, idx);
        clientSecret = decoded.slice(idx + 1);
      }
    }

    return this.oauth2Service.issueClientCredentialsToken({
      grantType: body?.grant_type,
      clientId,
      clientSecret,
      requestedScope: body?.scope,
      req,
    });
  }
}
