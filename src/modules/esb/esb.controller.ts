import { Controller, Post, Get, Param, Body, Headers, HttpCode, HttpStatus, Query, Res, Req, Optional, UseGuards } from '@nestjs/common';
import { ApiTags, ApiOperation, ApiResponse, ApiParam, ApiHeader, ApiBearerAuth } from '@nestjs/swagger';
import { SupabaseAuthGuard } from '../../core/guards/supabase-auth.guard';
import { RolesGuard } from '../../core/guards/roles.guard';
import { Roles } from '../../core/decorators/roles.decorator';
import { Rol } from '../../core/auth/roles.enum';
import {
  ResourceOwnershipGuard,
  OwnershipParam,
  assertResourceOwnership,
} from '../../core/guards/resource-ownership.guard';
import { ClientCredentialsGuard } from '../../core/oauth2/guards/client-credentials.guard';
import { RequireScopes } from '../../core/oauth2/decorators/require-scopes.decorator';
import { SecurityAuditService } from '../../core/security/security-audit.service';
import { SagaOrchestratorService, CheckoutSagaInput } from './interna/saga-orchestrator.service';
import { EsbInternalRouterService } from './interna/esb-internal-router.service';

@ApiTags('Enterprise Service Bus & Sagas LIFO (Capa 3 ESB)')
@Controller('esb')
export class EsbController {
  private readonly idempotencyStore = new Map<string, any>();

  constructor(
    private readonly sagaOrchestrator: SagaOrchestratorService,
    private readonly internalRouter: EsbInternalRouterService,
    @Optional() private readonly securityAudit?: SecurityAuditService,
  ) {}

  @Post('checkout-saga')
  @UseGuards(SupabaseAuthGuard)
  @ApiBearerAuth()
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Orquestar compra compuesta multivertical con transacciones Saga y compensación LIFO (RDA2 §8)' })
  @ApiHeader({ name: 'idempotency-key', required: false })
  @ApiResponse({ status: 200, description: 'Saga finalizada exitosamente. Todos los servicios confirmados.' })
  @ApiResponse({ status: 401, description: 'Autenticación Bearer requerida.' })
  @ApiResponse({ status: 409, description: 'Fallo transaccional: Compensación LIFO ejecutada (código REF-SAGA-...).' })
  async checkoutSaga(
    @Body() dto: CheckoutSagaInput,
    @Headers('idempotency-key') idempotencyKey?: string,
    @Res({ passthrough: true }) res?: any,
  ) {
    if (idempotencyKey && this.idempotencyStore.has(idempotencyKey)) {
      if (res && typeof res.setHeader === 'function') {
        res.setHeader('Idempotent-Replayed', 'true');
      }
      return this.idempotencyStore.get(idempotencyKey);
    }

    const key = idempotencyKey || `idem-saga-${Date.now()}`;
    const result = await this.sagaOrchestrator.ejecutarCheckoutCompuesto(dto, key);

    if (idempotencyKey) {
      this.idempotencyStore.set(idempotencyKey, result);
    }

    return result;
  }

  @Get('sagas/:correlationId')
  @UseGuards(SupabaseAuthGuard, RolesGuard)
  @Roles(Rol.ADMIN, Rol.MANTENIMIENTO)
  @ApiBearerAuth()
  @ApiResponse({ status: 403, description: 'Requiere rol ADMIN o MANTENIMIENTO (contiene datos de compras)' })
  @ApiOperation({ summary: 'Consultar bitácora y pasos ejecutados de una transacción Saga por Correlation-ID' })
  @ApiParam({ name: 'correlationId', description: 'Correlation-ID de la Saga (ej. SAGA-A1B2C3D4)' })
  async getSaga(@Param('correlationId') correlationId: string) {
    return this.sagaOrchestrator.consultarEstadoSaga(correlationId);
  }

  @Get('sagas')
  @UseGuards(SupabaseAuthGuard, RolesGuard)
  @Roles(Rol.ADMIN, Rol.MANTENIMIENTO)
  @ApiBearerAuth()
  @ApiResponse({ status: 403, description: 'Requiere rol ADMIN o MANTENIMIENTO (contiene datos de compras)' })
  @ApiOperation({ summary: 'Listar transacciones Saga recientes para el Panel 8 de Auditoría y Sagas' })
  async listarSagas(@Query('limit') limit: number) {
    return this.sagaOrchestrator.listarSagasRecientes(Math.min(Math.max(Number(limit) || 20, 1), 200));
  }

  @Get('aggregate/mis-reservas/:cliente')
  @UseGuards(SupabaseAuthGuard, ResourceOwnershipGuard)
  @OwnershipParam('cliente')
  @ApiBearerAuth()
  @ApiResponse({ status: 401, description: 'No autenticado.' })
  @ApiResponse({ status: 403, description: 'Acceso denegado (BOLA/IDOR): no puede consultar reservas de otro cliente.' })
  @ApiOperation({ summary: 'Sustituto oficial de SQL JOINs: Agregación en memoria de reservas multivertical (Cátedra CE02)' })
  @ApiParam({ name: 'cliente', description: 'ID o Email del cliente' })
  async getMisReservasAgregadas(@Param('cliente') cliente: string) {
    return this.internalRouter.ensamblarVistaMisReservas(cliente);
  }

  @Get('aggregate/facturas/:facturaId')
  @UseGuards(SupabaseAuthGuard)
  @ApiBearerAuth()
  @ApiResponse({ status: 401, description: 'No autenticado.' })
  @ApiResponse({ status: 403, description: 'Acceso denegado (BOLA/IDOR): la factura pertenece a otro usuario.' })
  @ApiOperation({ summary: 'Ensamblar factura y detalle de ítems sin cross-schema SQL JOINs' })
  @ApiParam({ name: 'facturaId', description: 'UUID de la factura' })
  async getFacturaCompleta(@Param('facturaId') facturaId: string, @Req() req?: any) {
    const factura: any = await this.internalRouter.ensamblarFacturaCompleta(facturaId);
    if (factura) {
      assertResourceOwnership({
        user: req?.user,
        targetOwnerId: factura.clienteId || factura.cliente_id || factura.usuarioId || null,
        targetOwnerEmail: factura.clienteEmail || factura.cliente_email || factura.email || null,
        resourceDescription: `factura:${facturaId}`,
        securityAudit: this.securityAudit,
        req,
      });
    }
    return factura;
  }

  @Post('internal/payments-authorize')
  @UseGuards(ClientCredentialsGuard)
  @RequireScopes('payments:process')
  @ApiBearerAuth()
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Endpoint interno M2M protegido con OAuth 2.0 Client Credentials y scope payments:process' })
  @ApiResponse({ status: 200, description: 'Autorización M2M validada.' })
  @ApiResponse({ status: 401, description: 'Token M2M ausente, inválido o expirado.' })
  @ApiResponse({ status: 403, description: 'Scope insuficiente (requiere payments:process).' })
  authorizeInternalPayment(@Body() body: Record<string, any>, @Req() req: any) {
    return {
      authorized: true,
      service_client: req?.serviceClient?.sub,
      scopes: req?.serviceClient?.scopes || [],
      transaction_ref: body?.transactionRef || `m2m-${Date.now()}`,
      timestamp: new Date().toISOString(),
    };
  }
}
