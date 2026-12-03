import { Controller, Post, Get, Body, Param, Query, Headers, Req, HttpCode, HttpStatus, UnauthorizedException, ForbiddenException, Optional, UseGuards } from '@nestjs/common';
import { ApiTags, ApiOperation, ApiResponse, ApiHeader, ApiParam, ApiBearerAuth } from '@nestjs/swagger';
import { CustomerMergeService } from './customer-merge.service';
import { MergeClientesDto, ValidarIdentificacionDto } from './dto/merge-clientes.dto';
import { DataSource } from 'typeorm';
import { SesionSupabaseService, tokenBearer } from '../../core/auth/sesion-supabase.service';
import { esAdministrador } from '../../core/auth/administradores';
import { normalizarRol, Rol } from '../../core/auth/roles.enum';
import { SupabaseAuthGuard } from '../../core/guards/supabase-auth.guard';

@ApiTags('Service Merge & Customer Identity (Capa 3)')
@Controller('clientes')
export class ClientesController {
  constructor(
    private readonly customerMergeService: CustomerMergeService,
    private readonly dataSource: DataSource,
    @Optional() private readonly sesionSupabase?: SesionSupabaseService,
  ) {}

  @Post('validar-identificacion')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Validar matemáticamente Cédula/Pasaporte y verificar si ya está registrada en Booking Central' })
  async validarIdentificacion(@Body() dto: ValidarIdentificacionDto) {
    const res = this.customerMergeService.validarIdentificacion(dto.identificacion, dto.tipo);
    if (!res.valido) {
      return { ...res, registrado: false };
    }

    const checkBooking = await this.customerMergeService.existeIdentificacionEnBooking(dto.identificacion);
    return {
      ...res,
      registrado: checkBooking.existe,
      cliente_existente: checkBooking.cliente || null,
      razon: checkBooking.existe
        ? `Esta identificación ya se encuentra registrada en Booking Central (${checkBooking.cliente?.email_enmascarado || 'cuenta existente'}).`
        : undefined,
    };
  }

  @Get('verificar-disponibilidad')
  @ApiOperation({ summary: 'Verificar si una cédula o pasaporte ya está registrada en Booking' })
  async verificarDisponibilidad(@Query('identificacion') identificacion: string) {
    return this.customerMergeService.existeIdentificacionEnBooking(identificacion);
  }

  @Post('merge')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Fusión atómica de cuentas de clientes con reasignación de reservas, facturas y auditoría (RDA2 Semana 08)' })
  @ApiBearerAuth()
  @ApiHeader({ name: 'authorization', required: false, description: 'Bearer JWT verificado de Supabase (ADMIN/MANTENIMIENTO)' })
  @ApiHeader({ name: 'x-api-key', required: false, description: 'API-Key de socio para integración M2M con alcance restringido' })
  @ApiResponse({ status: 200, description: 'Fusión completada exitosamente o reporte de simulación dry_run' })
  @ApiResponse({ status: 400, description: 'Parámetros inválidos o clientes incompatibles' })
  @ApiResponse({ status: 401, description: 'No autenticado o credenciales inválidas' })
  @ApiResponse({ status: 403, description: 'Permisos insuficientes o intento de merge fuera de ámbito' })
  async fusionarClientes(
    @Body() dto: MergeClientesDto,
    @Headers('authorization') authHeader?: string,
    @Headers('x-api-key') apiKey?: string,
  ) {
    let esAdmin = false;
    let socioCodigoNodo: string | undefined;
    let userId = 'SISTEMA';
    let autenticado = false;

    // 1. Validación criptográfica real de JWT de Supabase (NUNCA decodificar Base64 sin verificar firma)
    const token = tokenBearer(authHeader);
    if (token && this.sesionSupabase) {
      const usuario = await this.sesionSupabase.obtenerUsuario(token);
      if (!usuario) {
        throw new UnauthorizedException('Token Bearer inválido o expirado.');
      }
      autenticado = true;
      userId = usuario.id || usuario.email || 'USUARIO';
      const rolApp = normalizarRol(usuario.app_metadata?.role);
      if (esAdministrador(usuario) || rolApp === Rol.ADMIN || rolApp === Rol.MANTENIMIENTO) {
        esAdmin = true;
      }
    }

    // 2. Validación de API-Key de Socio (Integración M2M)
    if (!esAdmin && apiKey) {
      try {
        const socioRows = await this.dataSource.query(
          `SELECT codigo_nodo FROM schema_proveedores.config_proveedor WHERE api_key = $1 LIMIT 1`,
          [apiKey],
        );
        if (socioRows && socioRows.length > 0) {
          autenticado = true;
          socioCodigoNodo = socioRows[0].codigo_nodo;
          userId = `SOCIO_${socioCodigoNodo}`;
        }
      } catch (_) {}
    }

    if (!autenticado) {
      throw new UnauthorizedException(
        'Autenticación requerida: proporcione un Bearer JWT válido o una API-Key de socio registrada.',
      );
    }

    // Si está autenticado pero no es ADMIN/MANTENIMIENTO ni socio autorizado, 403 Forbidden
    if (!esAdmin && !socioCodigoNodo) {
      throw new ForbiddenException(
        'Acceso restringido: Se requiere rol ADMIN/MANTENIMIENTO o API-Key de socio autorizada para ejecutar el Service Merge.',
      );
    }

    return this.customerMergeService.fusionarClientes(dto, {
      esAdmin,
      socioCodigoNodo,
      userId,
    });
  }

  @Get(':clienteId/mapeos')
  @UseGuards(SupabaseAuthGuard)
  @ApiBearerAuth()
  @ApiOperation({ summary: 'Consultar identidades y alias mapeados en los diferentes nodos socios' })
  @ApiParam({ name: 'clienteId', description: 'ID canónico del cliente en Booking' })
  async getMapeosPorCliente(@Param('clienteId') clienteId: string, @Req() req: any) {
    const user = req?.user;
    const isAdminOrMaint =
      esAdministrador(user) ||
      normalizarRol(user?.app_metadata?.role) === Rol.ADMIN ||
      normalizarRol(user?.app_metadata?.role) === Rol.MANTENIMIENTO;
    if (!isAdminOrMaint && user?.id !== clienteId && (user?.email || '').toLowerCase() !== clienteId.toLowerCase()) {
      throw new ForbiddenException('Acceso denegado (BOLA): solo puede consultar sus propios mapeos de identidad.');
    }
    return this.customerMergeService.getMapeosPorCliente(clienteId);
  }
}

