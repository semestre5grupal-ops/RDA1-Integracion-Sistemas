import { Controller, Post, Get, Body, Param, Headers, Req, HttpCode, HttpStatus, Version, UsePipes, ValidationPipe, Optional, UseGuards } from '@nestjs/common';
import { ApiTags, ApiOperation, ApiResponse, ApiHeader, ApiParam, ApiBearerAuth } from '@nestjs/swagger';
import { ReservasService } from './reservas.service';
import { CheckinNotificationDto } from './dto/checkin-notification.dto';
import { SincronizarClienteDto } from './dto/sincronizar-cliente.dto';
import { VoucherQrSignerService } from '../../core/security/voucher-qr-signer.service';
import { SupabaseAuthGuard } from '../../core/guards/supabase-auth.guard';

@ApiTags('Reservas y Check-in Cross-Platform (RDA2)')
@Controller('reservas')
export class ReservasController {
  constructor(
    private readonly reservasService: ReservasService,
    @Optional() private readonly voucherQrSigner?: VoucherQrSignerService,
  ) {}

  /**
   * Endpoint Receptor de Check-in Presencial
   * Soporta tanto v2 (Alojamientos, Vuelos) como v3 (Autos, Atracciones)
   * Disparado por la web del socio cuando el administrador confirma la asistencia.
   */
  @Post(':id/checkin')
  @Version(['1', '2', '3'])
  @HttpCode(HttpStatus.OK)
  @UsePipes(new ValidationPipe({ whitelist: false, forbidNonWhitelisted: false, transform: true }))
  @ApiOperation({
    summary: 'Notificar confirmación de asistencia presencial (Check-in) desde la web del socio',
    description: 'Recibe la confirmación física de llegada del cliente emitida por el administrador del socio, transicionando la reserva a CONFIRMADO_ASISTIDO.',
  })
  @ApiParam({ name: 'id', description: 'ID de reserva o localizador externo', example: 'CAR532X9' })
  @ApiHeader({ name: 'X-API-Key', required: false, description: 'API Key del socio para autenticación B2B' })
  @ApiHeader({ name: 'X-Correlation-Id', required: false, description: 'ID de correlación para trazabilidad W3C' })
  @ApiResponse({ status: 200, description: 'Asistencia presencial confirmada exitosamente en Booking Central.' })
  async notificarCheckin(
    @Param('id') id: string,
    @Body() dto: CheckinNotificationDto,
    @Headers('x-api-key') apiKey?: string,
    @Headers('x-correlation-id') correlationId?: string,
    @Req() req?: any,
  ) {
    const rawApiKey =
      apiKey ||
      req?.headers?.['x-api-key'] ||
      req?.headers?.['X-Api-Key'] ||
      req?.headers?.['X-API-KEY'] ||
      req?.headers?.['x_api_key'] ||
      req?.headers?.['api-key'] ||
      req?.headers?.['apiKey'] ||
      (req?.headers?.authorization?.toLowerCase()?.startsWith('bearer ') ? req.headers.authorization.slice(7).trim() : null) ||
      req?.query?.api_key ||
      (dto as any)?.api_key ||
      (dto as any)?.apiKey;
    const safeCorrId = correlationId || req?.headers?.['x-correlation-id'];
    return this.reservasService.confirmarCheckin(id, dto, rawApiKey, safeCorrId);
  }

  @Post('notificar-checkin')
  @Version(['1', '2', '3'])
  @HttpCode(HttpStatus.OK)
  @UsePipes(new ValidationPipe({ whitelist: false, forbidNonWhitelisted: false, transform: true }))
  @ApiOperation({ summary: 'Notificar confirmación de asistencia presencial (Check-in Body Payload)' })
  async notificarCheckinAlias(
    @Body() dto: CheckinNotificationDto,
    @Headers('x-api-key') apiKey?: string,
    @Headers('x-correlation-id') correlationId?: string,
    @Req() req?: any,
  ) {
    const rawApiKey =
      apiKey ||
      req?.headers?.['x-api-key'] ||
      req?.headers?.['X-Api-Key'] ||
      req?.headers?.['X-API-KEY'] ||
      req?.headers?.['x_api_key'] ||
      req?.headers?.['api-key'] ||
      req?.headers?.['apiKey'] ||
      (req?.headers?.authorization?.toLowerCase()?.startsWith('bearer ') ? req.headers.authorization.slice(7).trim() : null) ||
      req?.query?.api_key ||
      (dto as any)?.api_key ||
      (dto as any)?.apiKey;
    const safeCorrId = correlationId || req?.headers?.['x-correlation-id'];
    const targetId =
      dto.external_order_id ||
      dto.order_id ||
      dto.locator ||
      dto.localizador ||
      dto.codigo_reserva ||
      dto.pnr ||
      dto.reserva_id ||
      dto.reservation_id ||
      dto.id ||
      'UNKNOWN';
    return this.reservasService.confirmarCheckin(targetId, dto, rawApiKey, safeCorrId);
  }

  @Post('checkin')
  @Version(['1', '2', '3'])
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Notificar confirmación de asistencia presencial (Check-in directo sin ID en URL)' })
  async notificarCheckinDirecto(
    @Body() dto: CheckinNotificationDto,
    @Headers('x-api-key') apiKey?: string,
    @Headers('x-correlation-id') correlationId?: string,
    @Req() req?: any,
  ) {
    return this.notificarCheckinAlias(dto, apiKey, correlationId, req);
  }

  /**
   * Sincronización previa del cliente con el socio (Fase 1)
   * Evita duplicados consultando o creando al cliente en la base del socio.
   */
  @Post('clientes/sincronizar')
  @Version(['2', '3'])
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Sincronizar cliente local con la base del socio (Cross-Platform)' })
  @ApiResponse({ status: 200, description: 'Mapeo verificado o generado exitosamente.' })
  async sincronizarCliente(@Body() dto: SincronizarClienteDto) {
    return this.reservasService.sincronizarClienteConSocio(dto);
  }

  /**
   * Consultar todos los socios con los que un cliente está sincronizado
   */
  @Get('clientes/:clienteId/mapeos')
  @Version(['2', '3'])
  @ApiOperation({ summary: 'Consultar mapeos de identidades cross-platform de un cliente' })
  @ApiParam({ name: 'clienteId', description: 'ID del cliente en Booking (UUID)' })
  async getMapeos(@Param('clienteId') clienteId: string) {
    return this.reservasService.getMapeosPorCliente(clienteId);
  }

  /**
   * Consultar estado en tiempo real de una reserva
   */
  @Get(':id/estado')
  @Version(['1', '2', '3'])
  @ApiOperation({ summary: 'Consultar el estado del ciclo de vida de una reserva (RESERVADO / CONFIRMADO_ASISTIDO)' })
  @ApiParam({ name: 'id', description: 'ID o localizador de la reserva' })
  async getEstado(@Param('id') id: string) {
    return this.reservasService.getEstadoReserva(id);
  }

  /**
   * Emisión de token QR firmado criptográficamente (HMAC-SHA256 con expiración) para check-in.
   */
  @Post('voucher-qr/sign')
  @Version(['1', '2', '3'])
  @UseGuards(SupabaseAuthGuard)
  @ApiBearerAuth()
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Generar payload QR firmado con HMAC-SHA256 y expiración para voucher de check-in' })
  @ApiResponse({ status: 200, description: 'Token QR firmado generado.' })
  @ApiResponse({ status: 401, description: 'No autenticado.' })
  signVoucherQr(
    @Body() body: { reservaId: string; pnr: string; vertical?: string; ttlSeconds?: number },
  ) {
    const signer = this.voucherQrSigner || new VoucherQrSignerService();
    return signer.signVoucher({
      reservaId: body?.reservaId,
      pnr: body?.pnr,
      vertical: body?.vertical || 'general',
      ttlSeconds: body?.ttlSeconds,
    });
  }

  /**
   * Verificación criptográfica del QR de check-in en mostrador / operador socio.
   */
  @Post('voucher-qr/verify')
  @Version(['1', '2', '3'])
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Verificar autenticidad, integridad HMAC y vigencia de un voucher QR' })
  @ApiResponse({ status: 200, description: 'Voucher QR válido.' })
  @ApiResponse({ status: 401, description: 'Firma HMAC inválida o voucher expirado.' })
  verifyVoucherQr(@Body() body: { token: string }) {
    const signer = this.voucherQrSigner || new VoucherQrSignerService();
    return signer.verifyVoucher(body?.token);
  }
}

