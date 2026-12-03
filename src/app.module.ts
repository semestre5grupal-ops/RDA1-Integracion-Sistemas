import { MiddlewareConsumer, Module, NestModule, RequestMethod } from '@nestjs/common';
import { TypeOrmModule } from '@nestjs/typeorm';
import { ConfigModule, ConfigService } from '@nestjs/config';

import { CommonModule } from './common/common.module';
import { CoreModule } from './core/core.module';
import { AlojamientosModule } from './modules/alojamientos/alojamientos.module';
import { AutosModule } from './modules/autos/autos.module';
import { AtraccionesModule } from './modules/atracciones/atracciones.module';
import { VuelosModule } from './modules/vuelos/vuelos.module';
import { FacturasModule } from './modules/facturas/facturas.module';
import { ChatbotModule } from './modules/chatbot/chatbot.module';
import { AdminModule } from './modules/admin/admin.module';
import { TelemetryModule } from './modules/telemetry/telemetry.module';
import { InventoryModule } from './modules/inventory/inventory.module';
import { PaquetesModule } from './modules/paquetes/paquetes.module';
import { PagosModule } from './modules/pagos/pagos.module';
import { FinanzasModule } from './modules/finanzas/finanzas.module';
import { NodesModule } from './modules/nodes/nodes.module';
import { EsbModule } from './modules/esb/esb.module';
import { EventBusModule } from './modules/event-bus/event-bus.module';
import { GraphqlBffModule } from './modules/graphql/graphql-bff.module';
import { WebhooksModule } from './modules/webhooks/webhooks.module';
import { TraceContextMiddleware } from './core/tracing/trace-context.middleware';
import { IpAccessControlMiddleware } from './core/security/ip-access-control.middleware';
import { EdgeRateLimitMiddleware } from './core/security/edge-rate-limit.middleware';
import { SecurityAuditMiddleware } from './core/security/security-audit.middleware';
import { SreMetricsMiddleware } from './core/observability/sre-metrics.middleware';
import { SecurityModule } from './core/security/security.module';
import { OAuth2Module } from './core/oauth2/oauth2.module';
import { ObservabilidadModule } from './modules/observabilidad/observabilidad.module';
import { ContractsModule } from './modules/contracts/contracts.module';
import { ReservasModule } from './modules/reservas/reservas.module';
import { ClientesModule } from './modules/clientes/clientes.module';
import { ServiceMeshModule } from './modules/service-mesh/service-mesh.module';

@Module({
  imports: [
    // Carga de variables de entorno globales
    ConfigModule.forRoot({
      isGlobal: true,
      envFilePath: '.env',
    }),

    // Configuración centralizada de TypeORM usando DATABASE_URL
    TypeOrmModule.forRootAsync({
      imports: [ConfigModule],
      inject: [ConfigService],
      useFactory: (configService: ConfigService) => {
        const dbUrl = configService.get<string>('DATABASE_URL') || process.env.DATABASE_URL;
        console.log('[TypeORM Config] DATABASE_URL obtenida:', dbUrl ? dbUrl.replace(/:[^:@]+@/, ':***@') : 'UNDEFINED');
        return {
          type: 'postgres',
          url: dbUrl,
          autoLoadEntities: true,
          synchronize: false,
          ssl: { rejectUnauthorized: false },
          // La base (Supabase, us-west-2) está lejos de Azure: abrir una conexión cuesta ~1,3 s.
          // Por defecto pg cierra las conexiones con 10 s sin uso y cada pausa obligaba a reconectar
          // (consultas simples de 0,4 s pasaban a 1-4 s). Se mantienen abiertas 10 min con keepAlive.
          // max 20: con ~0,2 s por consulta, 10 conexiones se llenaban cuando coincidían los paneles que se
          // recargan solos, los ciclos de fondo y las compras (la base respondía en 0,19 s estable; la espera
          // era por conexión libre). Supavisor (modo transacción) multiplexa, así que no satura la base.
          extra: { max: 20, idleTimeoutMillis: 600_000, keepAlive: true, connectionTimeoutMillis: 15_000 },
        };
      },
    }),

    // Módulos Compartidos
    CommonModule,

    // =========================================================================
    // Módulo Core del Integrador (Booking Prototipo)
    // =========================================================================
    CoreModule,
    SecurityModule,
    OAuth2Module,
    
    // =========================================================================
    // Módulos de Integración (Tus endpoints BFF)
    // =========================================================================
    AtraccionesModule,
    VuelosModule,
    AlojamientosModule,
    AutosModule,

    // Envío de la factura en PDF por correo (SMTP de Gmail)
    FacturasModule,

    // =========================================================================
    // Chatbot informativo (Groq + tool-calling sobre esta misma API)
    // =========================================================================
    // Consulta disponibilidad de vuelos, autos y atracciones. Es de SOLO
    // LECTURA: no expone ninguna ruta que reserve, pague ni cancele, y sus
    // herramientas se declaran en una lista cerrada (`chatbot.tools.ts`).
    ChatbotModule,

    // Panel de administración (stats, usuarios, reservas globales)
    AdminModule,

    // Telemetría (analítica y rendimiento)
    TelemetryModule,

    // Microservicio de Inventario gRPC Inbound (Consideraciones RDA2 §1, §3)
    InventoryModule,

    // Microservicios Core de Plataforma (RDA2)
    PaquetesModule,
    PagosModule,
    FinanzasModule,
    NodesModule,

    // Capa 3: Enterprise Service Bus Centralizado y Sagas LIFO
    EsbModule,

    // Capa 4: Broker Dual de Mensajería (RabbitMQ Topic Exchange + Apache Kafka B2B)
    EventBusModule,

    WebhooksModule,

    // Capa 6: Capa de Agregación GraphQL BFF (/graphql con Apollo Server y DataLoaders)
    GraphqlBffModule,

    // Catálogo formal de contratos por microservicio (RDA2)
    ContractsModule,
    ReservasModule,
    ClientesModule,
    ServiceMeshModule,
    ObservabilidadModule,
  ],
  controllers: [],
  providers: [TraceContextMiddleware],
})
export class AppModule implements NestModule {
  configure(consumer: MiddlewareConsumer) {
    consumer
      .apply(
        IpAccessControlMiddleware,
        EdgeRateLimitMiddleware,
        TraceContextMiddleware,
        SecurityAuditMiddleware,
        SreMetricsMiddleware,
      )
      .forRoutes({ path: '*', method: RequestMethod.ALL });
  }
}
