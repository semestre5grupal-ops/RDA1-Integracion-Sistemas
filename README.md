# Booking Central — Plataforma Integradora Turística B2B (RDA1 + RDA2 + RDA3)

> **Asignatura:** Integración de Sistemas (6to Semestre — PUCE)  
> **Documento Maestro de Arquitectura, Teoría del Semestre (Semanas 1–16) y Guía de Exposición Oral**  
> **Verticales Integradas:** Atracciones · Autos · Alojamientos · Vuelos · Paquetes, Facturación IVA 15%, Pagos, Finanzas y App Móvil Flutter

---

## Tabla de Contenidos

1. [Visión General del Ecosistema y Socios Federados](#1-visión-general-del-ecosistema-y-socios-federados)
2. [Versión 1: Arquitectura Simplificada — Estilo Pizarrón (Para Memorizar y Dibujar)](#2-versión-1-arquitectura-simplificada--estilo-pizarrón-para-memorizar-y-dibujar)
   - [Guión de 30 segundos para explicar el diagrama](#guión-de-30-segundos-para-explicar-el-diagrama)
3. [Versión 2: Arquitectura Completa / Extensa de Producción (7 Capas + RDA3)](#3-versión-2-arquitectura-completa--extensa-de-producción-7-capas--rda3)
   - [Flujo Transaccional y Compensación Saga LIFO](#31-flujo-transaccional-y-compensación-saga-lifo)
4. [¿Dónde están el ESB, Event Bus y Service Mesh? (Y cómo demostrarlos)](#4-dónde-están-el-esb-event-bus-y-service-mesh-y-cómo-demostrarlos)
   - [Comparativa ESB vs Service Mesh vs Event Bus](#41-comparativa-esb-vs-service-mesh-vs-event-bus)
   - [Guía de Demostración en Vivo ante el Ingeniero](#42-guía-de-demostración-en-vivo-ante-el-ingeniero)
5. [Estilos y Patrones Arquitectónicos Aplicados](#5-estilos-y-patrones-arquitectónicos-aplicados)
6. [Componentes Arquitectónicos y Mapa Físico Verificado del Repositorio](#6-componentes-arquitectónicos-y-mapa-físico-verificado-del-repositorio)
7. [Teoría Completa del Semestre (Semanas 1 a 16 + SOA) Mapeada al Código](#7-teoría-completa-del-semestre-semanas-1-a-16--soa-mapeada-al-código)
   - [Semana 1 · Introducción a la Integración de Sistemas y Enfoque API-First](#semana-1--introducción-a-la-integración-de-sistemas-y-enfoque-api-first)
   - [Semana 2 · REST Avanzado, HATEOAS Nivel 3, RFC 7807 y Versionamiento](#semana-2--rest-avanzado-hateoas-nivel-3-rfc-7807-y-versionamiento)
   - [Semana 3 · gRPC y Protocol Buffers (Proto3 sobre HTTP/2)](#semana-3--grpc-y-protocol-buffers-proto3-sobre-http2)
   - [Semana 4 · GraphQL, BFF y Resolución Anti-N+1 con DataLoader](#semana-4--graphql-bff-y-resolución-anti-n1-con-dataloader)
   - [Semana 5 (+ SOA) · SOA Práctica, ESB y Mensajería Empresarial](#semana-5--soa--soa-práctica-esb-y-mensajería-empresarial)
   - [Semana 6 · Arquitectura Orientada a Eventos (EDA), Sagas y Brokers](#semana-6--arquitectura-orientada-a-eventos-eda-sagas-y-brokers)
   - [Semana 7 · Esquemas, Compatibilidad, Registry y Validación en Runtime](#semana-7--esquemas-compatibilidad-registry-y-validación-en-runtime)
   - [Semana 8 · API Gateways (Norte–Sur) y Service Mesh (Este–Oeste)](#semana-8--api-gateways-nortesur-y-service-mesh-esteoeste)
   - [Semana 9 · Pruebas de Integración, Contract Testing, Mocks y CI/CD](#semana-9--pruebas-de-integración-contract-testing-mocks-y-cicd)
   - [Semana 10 · Observabilidad, OpenTelemetry, Trazas y Logs JSONL](#semana-10--observabilidad-opentelemetry-trazas-y-logs-jsonl)
   - [Semana 11 · Seguridad en Integraciones (OAuth2 M2M, JWT, RBAC, BOLA, HMAC y Zero Trust)](#semana-11--seguridad-en-integraciones-oauth2-m2m-jwt-rbac-bola-hmac-y-zero-trust)
   - [Semana 12 · Interoperabilidad Técnica, Sintáctica y Semántica](#semana-12--interoperabilidad-técnica-sintáctica-y-semántica)
   - [Semana 13 · ESB vs Microservicios: Enfoque Híbrido](#semana-13--esb-vs-microservicios-enfoque-híbrido)
   - [Semana 14 · Integración de Datos, ETL/ELT, Outbox CDC y Deduplicación](#semana-14--integración-de-datos-etlelt-outbox-cdc-y-deduplicación)
   - [Semana 15 · Resiliencia, Tolerancia a Fallos y Patrones de Fiabilidad](#semana-15--resiliencia-tolerancia-a-fallos-y-patrones-de-fiabilidad)
   - [Semana 16 · Proyecto Final Multi-Dominio y Marketplace Móvil Flutter (Reto 3)](#semana-16--proyecto-final-multi-dominio-y-marketplace-móvil-flutter-reto-3)
8. [Guía Rápida de Defensa Oral, Despliegue Local y Producción](#8-guía-rápida-de-defensa-oral-despliegue-local-y-producción)
9. [Cómo Ver Trazas, Spans y Métricas](#9-cómo-ver-trazas-spans-y-métricas)

---

## 1. Visión General del Ecosistema y Socios Federados

**Booking Central** es una plataforma integradora híbrida (**Monolito Modular DDD en el núcleo + Microservicios Federados B2B + ESB de dos capas + Service Mesh + Event Bus Dual**) que unifica búsqueda, disponibilidad, reservas, facturación electrónica con **IVA 15%**, cobros/reembolsos, liquidaciones y check-in digital QR para 4 verticales turísticas:

| Vertical | Microservicio Interno | Adaptadores / Integración Socios B2B | Socios Externos Conectados |
| :--- | :--- | :--- | :--- |
| **Atracciones** | `AtraccionesModule` (`schema_atracciones`) | [`dilan-atracciones.adapter.ts`](src/modules/atracciones/acl/dilan-atracciones.adapter.ts), [`atracciones.service.ts`](src/modules/atracciones/atracciones.service.ts), [`soap-wrapper.service.ts`](src/modules/atracciones/soap-wrapper.service.ts) | *Descubre EC* (Dilan), *Vívelo Ecuador* (Gloria), *TourGirls* (Michael), *EcuaTravel* (Ariel), *Atracciones Ecuador* (Alisson) |
| **Autos** | `AutosModule` (`schema_autos`) | [`autos-circuit-breaker.adapter.ts`](src/modules/autos/acl/autos-circuit-breaker.adapter.ts), [`autos.service.ts`](src/modules/autos/autos.service.ts) | *RutaLibre* (Daniel), *Maneja de Una* (Mateo), *AutoSpot* (Esteban), *RentaFacil EC* (Anthony), *RodadoEc* |
| **Alojamientos** | `AlojamientosModule` (`schema_alojamientos`) | [`alojamientos-circuit-breaker.adapter.ts`](src/modules/alojamientos/acl/alojamientos-circuit-breaker.adapter.ts), [`alojamientos-socios.service.ts`](src/modules/alojamientos/socios/alojamientos-socios.service.ts) | Motores hoteleros B2B y hoteles federados (*Posada / CozySuite*) |
| **Vuelos** | `VuelosModule` (`schema_vuelos`) | [`vuelos-socios.service.ts`](src/modules/vuelos/socios/vuelos-socios.service.ts), [`vuelos-socios.middleware.ts`](src/modules/vuelos/socios/vuelos-socios.middleware.ts) | Aerolíneas socias federadas (búsqueda paralela, *hold*, emisión PNR y postventa) |

---

## 2. Versión 1: Arquitectura Simplificada — Estilo Pizarrón (Para Memorizar y Dibujar)

Basada directamente en el diagrama de pizarrón de referencia ([`Arquitectura ejemplo del RDA2.jpeg`](docs%20Pa%C3%BAl%20Rosero/Arquitectura%20ejemplo%20del%20RDA2.jpeg)), conserva el mismo flujo limpio **de izquierda a derecha** incorporando en bloques mínimos el **ESB**, el **Service Mesh** y el **Event Bus**:

```mermaid
flowchart LR
    DB[("PostgreSQL / Supabase\n12 Esquemas Aislados\n(Database-per-Service)")]

    MS_CORE["Microservicios Propios\nClientes · Carrito · Facturas\nPagos · Paquetes · Finanzas"]
    MS_VERT["Verticales + Push\nAtracciones · Autos · Hoteles · Vuelos\nMS Stock gRPC (:50051) · SOAP"]
    SOCIOS["Socios B2B Externos\nAPIs REST OpenAPI + gRPC"]

    ESB["ESB Gateway (2 Capas)\n1) Interna: Une esquemas (sin SQL JOIN) + Saga LIFO\n2) Externa: ACL + Circuit Breaker + Kill-Switch"]
    MESH["Service Mesh (Este–Oeste)\nSidecar Proxy · mTLS · Trace / Latencia"]
    BUS["Event Bus Dual (Asíncrono)\nRabbitMQ (Colas + DLQ) · Kafka · Outbox"]

    GW["API Gateway & BFF\nKong + GraphQL (DataLoader) + REST /api/v1..v3\nSeguridad: OAuth2 / JWT / RBAC / RFC 7807"]

    UI["UI Clientes\nWeb React Admin (frontend/)\nApp Móvil Flutter APK (booking_flutter/)"]

    DB --> MS_CORE
    DB --> MS_VERT
    SOCIOS <-->|REST B2B / gRPC :50051| MS_VERT

    MS_CORE <-->|Tráfico interno| ESB
    MS_VERT <-->|Adaptadores ACL| ESB
    MS_VERT -->|Stock tiempo real| BUS

    ESB -.->|Gobierno Este-Oeste| MESH
    ESB -->|Eventos desacoplados| BUS

    ESB <--> GW
    BUS -.->|Auditoría / Notificaciones| GW

    GW <-->|HTTPS / JSON / GraphQL / QR| UI
```

### Guión de 30 segundos para explicar el diagrama

1. **Izquierda (Datos y Servicios):** *"Cada dominio tiene su propio esquema en PostgreSQL (`12 esquemas`), sin `JOIN`s entre esquemas ni claves foráneas cruzadas; encima operan los microservicios propios (Clientes, Carrito, Facturación, Pagos, Paquetes, Finanzas) y las 4 verticales conectadas con socios externos por REST y gRPC (`:50051`)."*
2. **Centro (ESB):** *"Todo pasa por nuestro ESB de dos capas: la Capa Interna sustituye los SQL `JOIN` ensamblando en memoria y orquesta las Sagas con reversión LIFO; la Capa Externa usa Adaptadores Anti-Corrupción (ACL), Circuit Breaker (5s / 3 fallos) y Kill-Switches para aislar socios caídos."*
3. **Plano Interno (Service Mesh):** *"Entre microservicios internos (tráfico Este–Oeste), el Service Mesh con `SidecarProxyInterceptor` verifica mTLS, aplica Circuit Breaker interno y propaga `X-Correlation-Id` y `traceparent`."*
4. **Canal Asíncrono (Event Bus Dual):** *"Para no saturar el ESB usamos Event Bus con RabbitMQ (colas transaccionales + Dead Letter Queue) y Apache Kafka (telemetría y auditoría de catálogo), respaldados por tablas Outbox."*
5. **Derecha (API Gateway / BFF → UI):** *"Todo sale unificado por el API Gateway (Kong + GraphQL con `DataLoader` + REST versionado `/api/v1..v3` protegido con JWT/OAuth2/RBAC) hacia la Web Admin en React y el Marketplace Móvil Flutter APK."*

---

## 3. Versión 2: Arquitectura Completa / Extensa de Producción (7 Capas + RDA3)

Esta vista detalla todos los artefactos reales verificados en el código fuente: los **12 esquemas SQL**, protocolos híbridos (**REST + gRPC + GraphQL + SOAP**), **seguridad Zero Trust**, **observabilidad JSONL** sin contaminar PostgreSQL y la segregación **React Admin / Flutter Móvil**:

```mermaid
flowchart LR
    %% CAPA 1: PERSISTENCIA INDEPENDIENTE
    subgraph C1 ["CAPA 1: PERSISTENCIA POSTGRESQL / SUPABASE (12 ESQUEMAS)"]
        S_CLI[("schema_clientes\nclientes")]
        S_CAR[("schema_carritos\ncarritos, carrito_items")]
        S_FAC[("schema_facturacion\nfacturas_encabezado, detalle")]
        S_PAG[("schema_pagos\ntransacciones_pago")]
        S_PKG[("schema_paquetes\npaquetes, paquete_items,\ncontrato_promociones")]
        S_FIN[("schema_finanzas\nliquidaciones_proveedores,\nlibro_mayor_comisiones")]
        S_PRV[("schema_proveedores\nconfig_proveedor")]
        S_ATR[("schema_atracciones\natracciones_items, turnos_aforo,\ncategorias_recursivas, outbox")]
        S_AUT[("schema_autos\nautos_catalogo, autos_reservas,\nautos_mantenimientos")]
        S_ALO[("schema_alojamientos\nalojamientos_catalogo, habitaciones,\nreservas, huespedes")]
        S_VUE[("schema_vuelos\nvuelos_catalogo, asientos,\nvuelos_reservas")]
        S_AUD[("schema_auditoria\nauditoria_transaccional,\nsaga_transacciones, saga_pasos_journal")]
    end

    %% CAPA 2: MICROSERVICIOS BÁSICOS + gRPC + SOAP
    subgraph C2 ["CAPA 2: MICROSERVICIOS DE DOMINIO + gRPC (:50051) + SOAP"]
        MS_BASE["Core Propio NestJS\nClientes · Carritos · Facturas\nPagos · Paquetes · Finanzas\nNodes · Reservas · Webhooks"]
        MS_DOM["4 Verticales B2B\nAtracciones · Autos\nAlojamientos · Vuelos"]
        MS_GRPC["InventoryGrpcController\nHTTP/2 :50051 (inventory.proto)\nPush + Client Streaming"]
        MS_SOAP["SoapWrapperService\nTraductor JSON <-> Envelope XML/SOAP"]
    end

    S_CLI & S_CAR & S_FAC & S_PAG & S_PKG & S_FIN & S_PRV & S_AUD <--> MS_BASE
    S_ATR & S_AUT & S_ALO & S_VUE <--> MS_DOM

    %% CAPA 3: ESB 2 CAPAS + SOCIOS B2B
    subgraph C3 ["CAPA 3: ESB CENTRALIZADO DE 2 CAPAS + ADAPTADORES B2B"]
        ESB_INT["ESB Capa Interna\nEsbInternalRouterService (Sin Joins)\nSagaOrchestratorService (LIFO)"]
        ESB_EXT["ESB Capa Externa (ACL + Resiliencia)\nDilanAtraccionesAdapter · AutosCircuitBreaker\nAlojamientosCB · VuelosSociosService\nTimeout 5s · Umbral 3 · Kill-Switch"]
    end

    subgraph SOCIOS ["SOCIOS EXTERNOS FEDERADOS (AZURE / RENDER)"]
        EXT_ATR["Atracciones: Dilan, Gloria,\nMichael, Ariel, Alisson"]
        EXT_AUT["Autos: RutaLibre, Maneja de Una,\nAutoSpot, RentaFacil, RodadoEc"]
        EXT_AV["Alojamientos + Aerolíneas\n+ Push Stock gRPC"]
    end

    MS_BASE <--> ESB_INT
    MS_DOM <--> ESB_EXT
    MS_SOAP <--> ESB_EXT
    MS_GRPC -->|Deltas de Stock Monotónicos| ESB_EXT
    ESB_INT <--> ESB_EXT
    ESB_EXT <-->|REST OpenAPI v2/v3 + X-API-Key| EXT_ATR & EXT_AUT & EXT_AV
    EXT_AV ==>|gRPC Client Streaming :50051| MS_GRPC

    %% PLANO TRANSVERSAL: SERVICE MESH
    subgraph MESH ["SERVICE MESH (TRÁFICO ESTE–OESTE INTERNO)"]
        SM_INT["SidecarProxyInterceptor + ServiceMeshService\nmTLS TLSv1.3 · 7 Nodos · deploy/istio-mesh.yaml"]
    end
    ESB_INT -.->|Intercepción Este-Oeste| SM_INT
    ESB_EXT -.->|Latencia y Circuit Breaker Malla| SM_INT

    %% CAPA 4: EVENT BUS DUAL
    subgraph C4 ["CAPA 4: EVENT BUS Y STREAMING DUAL + OUTBOX"]
        RB["RabbitMQ (AMQP 0-9-1)\nExchange: booking.events\nColas: busquedas, ordenes, pagos,\nsagas, stock, q.dead_letter"]
        KF["Apache Kafka\nTópicos: topic-catalogo-sync,\nbooking.telemetry.events"]
        BR["KafkaRabbitBridgeService\n+ EventConsumerIdempotencyService\n+ Outbox Events"]
    end

    ESB_INT -->|Eventos Transaccionales| BR
    MS_GRPC -->|stock.updated| BR
    BR --> RB
    BR -->|Solo Catálogo y Telemetría| KF

    %% CAPA 5 & 6: ORQUESTACIÓN + API GATEWAY + BFF + SEGURIDAD
    subgraph C6 ["CAPAS 5 y 6: ORQUESTACIÓN, BFF GRAPHQL, GATEWAY Y ZERO TRUST"]
        ORQ["Orquestadores & Reglas\nFacturación IVA 15% · Combos\nCustomerMerge · Validación Cédula M10"]
        GW["API Gateway & BFF\ndeploy/kong.yml · REST /api/v1..v3\nGraphqlBffResolver (/graphql)\nReservasDataLoader (Anti-N+1)\nValidationPipe + Ajv + Rfc7807 + Hateoas"]
        SEC["Seguridad Zero Trust\nOAuth2InternalService (M2M)\nSupabaseAuthGuard + RolesGuard\nResourceOwnershipGuard (BOLA)\nVoucherQrSigner (HMAC-SHA256)\nEdgeRateLimit + IpAccessControl"]
    end

    ESB_INT --> ORQ --> GW
    RB --> ORQ
    SEC --- GW

    %% OBSERVABILIDAD TRANSVERSAL
    subgraph OBS ["OBSERVABILIDAD Y TELEMETRÍA (CERO LOGS HTTP EN BD)"]
        OTEL["OpenTelemetry (src/tracing.ts)\nAsyncLocalStorage (traceparent)\nWinstonPhysicalLoggerService -> logs/*.jsonl\nObservabilidadService + VuelosSLO"]
    end
    GW -.->|Spans y Auditoría Física| OTEL
    SM_INT -.->|Correlación| OTEL

    %% CAPA 7: CLIENTES WEB Y MÓVIL
    subgraph C7 ["CAPA 7: PRESENTACIÓN SEGREGADA (WEB REACT + MÓVIL FLUTTER)"]
        WEB["Web SPA + Admin (frontend/)\nCatálogo Turístico + 8 Paneles Admin\nPanelServiceMesh + Panel8_AuditoriaSagas"]
        MOB["Marketplace Móvil APK (booking_flutter/)\n4 Verticales · Vouchers QR Offline\nColaReservas Offline + SecureSesionStorage"]
    end

    GW <-->|HTTPS / REST / GraphQL / X-Correlation-Id| WEB
    GW <-->|HTTPS / REST / Idempotency-Key / Bearer JWT| MOB
```

### 3.1. Flujo Transaccional y Compensación Saga LIFO

Implementado en [`SagaOrchestratorService`](src/modules/esb/interna/saga-orchestrator.service.ts) (`POST /api/v1/esb/checkout-saga`) con registro paso a paso en `schema_auditoria.saga_transacciones` y `schema_auditoria.saga_pasos_journal`:

```mermaid
sequenceDiagram
    actor U as "Turista (Flutter / React)"
    participant GW as "API Gateway + Idempotency"
    participant SAGA as "SagaOrchestrator (ESB)"
    participant PAG as "MS Pagos"
    participant SOC as "Socio B2B (ACL + CB 5s)"
    participant BUS as "RabbitMQ (q.sagas.compensacion)"

    U->>GW: "POST /esb/checkout-saga (Idempotency-Key + Bearer)"
    GW->>SAGA: "ejecutarCheckoutCompuesto()"
    SAGA->>PAG: "1. Procesar cobro"
    PAG-->>SAGA: "OK (TXN aprobada)"
    SAGA->>SOC: "2. Confirmar reserva en socio"
    alt "Socio confirma (HTTP 200/201)"
        SAGA->>BUS: "Emite order.confirmed -> Facturación / Finanzas"
        SAGA-->>U: "200 OK + PNR + QR HMAC"
    else "Fallo / Timeout 5s / HTTP 409"
        SOC-->>SAGA: "Error / Circuit Breaker OPEN"
        Note over SAGA: "Compensación inversa LIFO"
        SAGA->>PAG: "3. Reembolso automático 100%"
        SAGA->>BUS: "Emite saga.compensate"
        SAGA-->>U: "409 Conflict (RFC 7807 + REF-SAGA)"
    end
```

---

## 4. ¿Dónde están el ESB, Event Bus y Service Mesh? (Y cómo demostrarlos)

Esta es una de las preguntas centrales del ingeniero en la exposición: distinguir **dónde está cada pieza en el código** y **por qué no se reemplazan entre sí**.

### 4.1. Comparativa ESB vs Service Mesh vs Event Bus

| Dimensión | **ESB (Enterprise Service Bus)** | **Service Mesh (Malla de Servicios)** | **Event Bus (Broker Dual)** |
| :--- | :--- | :--- | :--- |
| **Qué problema resuelve** | Orquestación de negocio, sustitución de SQL `JOIN` cross-schema, transformación de contratos B2B (ACL) y Sagas LIFO. | Gobierno del tráfico interno **Este–Oeste**: latencia, mTLS, Circuit Breaker de red y propagación de `traceparent`. | Desacoplamiento temporal y absorción de picos mediante colas asíncronas, eventos de dominio y DLQ. |
| **Tipo de tráfico** | Síncrono + Orquestado (Interno entre dominios y Externo hacia socios B2B). | **Este–Oeste** (transparente entre los 7 nodos internos registrados). | **Asíncrono** (`Pub/Sub` y colas durables de trabajo). |
| **Conoce la semántica del negocio** | **Sí** (sabe qué es una reserva, factura, IVA 15%, compensación o socio). | **No** (solo ve peticiones, nodos origen/destino, latencia ms y códigos de éxito/error). | **Intermedio** (enruta eventos por `routingKey` o `topic` CloudEvents sin ejecutar lógica REST síncrona). |
| **Ubicación exacta en el código** | [`src/modules/esb/`](src/modules/esb/) (`EsbInternalRouterService`, `SagaOrchestratorService`) + [`src/modules/*/acl/`](src/modules/atracciones/acl/) | [`src/modules/service-mesh/`](src/modules/service-mesh/) (`SidecarProxyInterceptor`, `ServiceMeshService`) + [`deploy/istio-mesh.yaml`](deploy/istio-mesh.yaml) | [`src/modules/event-bus/`](src/modules/event-bus/) (`RabbitMqEventBusService`, `KafkaEventBusService`, `KafkaRabbitBridgeService`) |
| **Configuración / Colas / Nodos** | Sagas en `schema_auditoria.saga_transacciones` y ACLs B2B por socio. | 7 nodos internos: `MS_CORE`, `MS_ESB`, `MS_PAG`, `MS_STK`, `MS_FAC`, `MS_CLI`, `MS_PROV`. | Exchange `booking.events` (RabbitMQ) + `topic-catalogo-sync` y `booking.telemetry.events` (Kafka). |

> **Regla de arquitectura aplicada ([`KafkaRabbitBridgeService`](src/modules/event-bus/bridge/kafka-rabbit-bridge.service.ts)):** RabbitMQ gestiona los eventos transaccionales autoritativos (`order.confirmed`, `payment.completed`, `saga.compensate`, `stock.updated`, `search.query` y `q.dead_letter`), mientras que Apache Kafka recibe exclusivamente streaming de analítica de catálogo y telemetría (`CATALOGO` y `TELEMETRY`).

### 4.2. Guía de Demostración en Vivo ante el Ingeniero

1. **Frontend Admin en Vivo (`frontend/src/pages/AdminDashboard.jsx`):**
   - **Service Mesh:** Pestaña de malla con [`PanelServiceMesh.jsx`](frontend/src/components/admin/PanelServiceMesh.jsx), mostrando la frontera Norte–Sur vs Este–Oeste, certificados mTLS `TLSv1.3` y métricas de los 7 nodos.
   - **ESB y Sagas LIFO:** [`Panel8_AuditoriaSagas.jsx`](frontend/src/components/admin/Panel8_AuditoriaSagas.jsx), mostrando transacciones Saga, su diario de pasos (`COMPLETED`, `COMPENSATING`, `FAILED`) y reversiones automáticas.
   - **Nodos, Flota y Finanzas:** [`Panel2_GestionFlotaAutos.jsx`](frontend/src/components/admin/Panel2_GestionFlotaAutos.jsx), [`Panel3_ArbolCategoriasAtracciones.jsx`](frontend/src/components/admin/Panel3_ArbolCategoriasAtracciones.jsx), [`Panel4_LiquidacionesFinanzas.jsx`](frontend/src/components/admin/Panel4_LiquidacionesFinanzas.jsx), [`Panel5_ConsolaFiscalFacturas.jsx`](frontend/src/components/admin/Panel5_ConsolaFiscalFacturas.jsx) y [`ProcesosTab.jsx`](frontend/src/components/admin/ProcesosTab.jsx).
2. **Endpoints en Swagger (`/api/docs`) o ReDoc (`/api/redoc`):**
   - `GET /api/v1/admin/mesh/health` y `GET /api/v1/admin/mesh/telemetria` *(Bearer ADMIN/MANTENIMIENTO)* → estado de los 7 nodos sidecar y latencias ([`service-mesh.controller.ts`](src/modules/service-mesh/service-mesh.controller.ts)).
   - `GET /api/v1/admin/mesh/declarativo/istio` y `GET /api/v1/admin/mesh/declarativo/kong` → manifiestos [`deploy/istio-mesh.yaml`](deploy/istio-mesh.yaml) y [`deploy/kong.yml`](deploy/kong.yml).
   - `GET /api/v1/esb/aggregate/mis-reservas/:cliente` → demuestra al ESB reuniendo las 4 verticales sin SQL `JOIN` ([`esb.controller.ts`](src/modules/esb/esb.controller.ts)).
   - `GET /api/v2/observabilidad/trazas/:correlationId` → reconstruye el DAG distribuido de una Saga y sus eventos ([`observabilidad.controller.ts`](src/modules/observabilidad/observabilidad.controller.ts)).
3. **Contratos y Logs Físicos en Disco:**
   - Contratos publicados dinámicamente en `GET /api/v1/contracts` ([`contracts.controller.ts`](src/modules/contracts/contracts.controller.ts)).
   - Logs JSONL diarios en `logs/` escritos por [`WinstonPhysicalLoggerService`](src/core/logger/winston-logger.service.ts) (sin guardar trazas HTTP en PostgreSQL).

---

## 5. Estilos y Patrones Arquitectónicos Aplicados

### Estilos Arquitectónicos

| Estilo | Cómo se implementa en Booking | Evidencia en Código |
| :--- | :--- | :--- |
| **Monolito Modular DDD** | Cada vertical/dominio vive en un módulo NestJS desacoplado con entidades y reglas propias; DB segregada en 12 esquemas sin FKs ni `JOIN`s entre esquemas. | [`src/app.module.ts`](src/app.module.ts), [`database/01_master_migration_12_schemas.sql`](database/01_master_migration_12_schemas.sql) |
| **SOA / Microservicios Federados** | Conectividad B2B hacia nodos autónomos en Azure/Render + soporte SOAP/XML heredado mediante Wrapper. | [`src/modules/nodes/nodes.service.ts`](src/modules/nodes/nodes.service.ts), [`src/modules/atracciones/soap-wrapper.service.ts`](src/modules/atracciones/soap-wrapper.service.ts) |
| **Event-Driven Architecture (EDA)** | Flujos asíncronos mediante Topic Exchange RabbitMQ, Kafka streaming, Outbox por vertical y Webhooks CloudEvents. | [`src/modules/event-bus/`](src/modules/event-bus/), [`src/modules/webhooks/webhooks.service.ts`](src/modules/webhooks/webhooks.service.ts) |
| **Arquitectura Hexagonal (Puertos y Adaptadores)** | Lógica de negocio aislada de proveedores externos mediante adaptadores ACL en `acl/`. | [`dilan-atracciones.adapter.ts`](src/modules/atracciones/acl/dilan-atracciones.adapter.ts), [`autos-circuit-breaker.adapter.ts`](src/modules/autos/acl/autos-circuit-breaker.adapter.ts), [`alojamientos-circuit-breaker.adapter.ts`](src/modules/alojamientos/acl/alojamientos-circuit-breaker.adapter.ts) |
| **Arquitectura Híbrida Multi-Protocolo** | Convivencia de **REST OpenAPI (`v1/v2/v3`)**, **gRPC binario (`:50051`)**, **GraphQL (`/graphql`)** y **Wrapper SOAP**. | [`src/main.ts`](src/main.ts), [`src/modules/inventory/inventory-grpc.controller.ts`](src/modules/inventory/inventory-grpc.controller.ts), [`src/modules/graphql/graphql-bff.module.ts`](src/modules/graphql/graphql-bff.module.ts) |
| **Segregada Web Operativa + Móvil BFF (RDA3)** | Consola administrativa y observabilidad en React (`frontend/`); Marketplace de cliente final en Flutter (`booking_flutter/`), compartiendo contratos OpenAPI v3 sin tocar APIs B2B. | [`frontend/src/`](frontend/src/), [`booking_flutter/lib/`](booking_flutter/lib/) |

### Patrones Arquitectónicos e de Integración (EIP)

| Patrón | Definición Breve | Implementación Real y Archivo |
| :--- | :--- | :--- |
| **Saga Orquestada (LIFO)** | Coordina transacciones distribuidas sin bloqueo 2PC; ante falla en un paso posterior ejecuta compensaciones en orden inverso (reembolso + restitución). | [`SagaOrchestratorService`](src/modules/esb/interna/saga-orchestrator.service.ts) + `saga_transacciones` / `saga_pasos_journal` |
| **Transactional Outbox** | Persiste el evento en la misma transacción SQL que la reserva/cambio para evitar inconsistencias de doble escritura (*dual-write*). | [`evento-outbox.entity.ts` (Atracciones)](src/modules/atracciones/entities/evento-outbox.entity.ts), [`evento-outbox.entity.ts` (Alojamientos)](src/modules/alojamientos/entities/evento-outbox.entity.ts) |
| **Anti-Corruption Layer (ACL)** | Traduce DTOs y formatos heterogéneos de cada socio al esquema canónico interno de Booking sin contaminar el dominio. | [`dilan-atracciones.adapter.ts`](src/modules/atracciones/acl/dilan-atracciones.adapter.ts), [`autos-circuit-breaker.adapter.ts`](src/modules/autos/acl/autos-circuit-breaker.adapter.ts), [`alojamientos-circuit-breaker.adapter.ts`](src/modules/alojamientos/acl/alojamientos-circuit-breaker.adapter.ts) |
| **Circuit Breaker (4 estados)** | Corta llamadas tras 3 fallos consecutivos o timeout de 5000 ms (`CLOSED` → `OPEN` → `HALF_OPEN` + `MANUALLY_OPEN`) devolviendo fallbacks locales. | [`ConnectorHealthService`](src/modules/admin/connector-health.service.ts), [`SidecarProxyInterceptor`](src/modules/service-mesh/interceptors/sidecar-proxy.interceptor.ts) y adaptadores ACL |
| **Idempotent Receiver & Deduplicación** | Impide cobros o reservas duplicadas ante reintentos exigiendo cabecera UUID v4 `Idempotency-Key` y recordando eventos procesados por 24h. | [`IdempotencyKeyGuard`](src/common/guards/idempotency-key.guard.ts), [`EventConsumerIdempotencyService`](src/modules/event-bus/consumer/event-consumer-idempotency.service.ts), [`ColaReservas`](booking_flutter/lib/offline/cola_reservas.dart) |
| **Aggregator / Sustituto de JOIN** | Reúne datos de esquemas separados en memoria mediante consultas paralelas desacopladas (`Promise.all`). | [`EsbInternalRouterService.ensamblarVistaMisReservas`](src/modules/esb/interna/esb-internal-router.service.ts) |
| **Content-Based Router** | Enruta eventos según tipo/origen hacia la cola RabbitMQ o tópico Kafka correspondiente, y despacha reservas al socio según prefijo/proveedor. | [`KafkaRabbitBridgeService.bridgeEvent`](src/modules/event-bus/bridge/kafka-rabbit-bridge.service.ts), [`AtraccionesService`](src/modules/atracciones/atracciones.service.ts) |
| **DataLoader (Anti-N+1)** | Agrupa múltiples cargas por `clienteId` en una consulta batch por esquema usando `ANY($1)` dentro de resolvers GraphQL. | [`ReservasDataLoader`](src/modules/graphql/dataloaders/reservas.dataloader.ts) |
| **Wrapper / Adapter SOAP** | Envuelve JSON REST en sobres XML `<soapenv:Envelope>` y traduce respuestas XML heredadas de vuelta a JSON. | [`SoapWrapperService`](src/modules/atracciones/soap-wrapper.service.ts) |
| **Store-and-Forward (Cola Offline)** | Guarda reservas creadas sin red preservando la misma `idempotencyKey` para sincronizarlas al recuperar conectividad sin doble cobro. | [`ColaReservas`](booking_flutter/lib/offline/cola_reservas.dart), [`offlineSync.js`](frontend/src/services/offlineSync.js) |

---

## 6. Componentes Arquitectónicos y Mapa Físico Verificado del Repositorio

| Capa / Subsistema | Componentes Reales | Rutas Verificadas en Disco |
| :--- | :--- | :--- |
| **Bootstrap, Versionado, Pipes y Filtros Globales** | Arranque HTTP + gRPC `:50051`, OpenTelemetry, CORS, Versionado URI `['1','2','3']`, `ValidationPipe` + AJV, RFC 7807, HATEOAS, Swagger & ReDoc | [`src/main.ts`](src/main.ts), [`src/tracing.ts`](src/tracing.ts), [`src/core/filters/rfc7807-exception.filter.ts`](src/core/filters/rfc7807-exception.filter.ts), [`src/core/interceptors/hateoas.interceptor.ts`](src/core/interceptors/hateoas.interceptor.ts), [`src/core/validation/ajv-validation.pipe.ts`](src/core/validation/ajv-validation.pipe.ts) |
| **Capa 1: Persistencia (12 Esquemas)** | Migración maestra sin `JOIN`s entre esquemas y entidades TypeORM por dominio | [`database/01_master_migration_12_schemas.sql`](database/01_master_migration_12_schemas.sql), [`src/core/entities/`](src/core/entities/) |
| **Capa 2: gRPC Stock Inbound (:50051)** | Contrato Proto3, validación de origen (`x-api-key` + `service_id`), ordenamiento monotónico y streaming cliente | [`src/proto/inventory.proto`](src/proto/inventory.proto), [`src/modules/inventory/inventory-grpc.controller.ts`](src/modules/inventory/inventory-grpc.controller.ts), [`src/modules/inventory/inventory.service.ts`](src/modules/inventory/inventory.service.ts) |
| **Capa 3: ESB Interno + Externo (ACL)** | Enrutador sin `JOIN`s, Orquestador Saga LIFO, ACLs de 4 verticales y gestión de nodos/kill-switches | [`src/modules/esb/`](src/modules/esb/), [`src/modules/atracciones/acl/dilan-atracciones.adapter.ts`](src/modules/atracciones/acl/dilan-atracciones.adapter.ts), [`src/modules/autos/acl/autos-circuit-breaker.adapter.ts`](src/modules/autos/acl/autos-circuit-breaker.adapter.ts), [`src/modules/alojamientos/acl/alojamientos-circuit-breaker.adapter.ts`](src/modules/alojamientos/acl/alojamientos-circuit-breaker.adapter.ts), [`src/modules/nodes/nodes.service.ts`](src/modules/nodes/nodes.service.ts) |
| **Transversal: Service Mesh** | `SidecarProxyInterceptor` (mTLS, `X-Mesh-*`), métricas de 7 nodos, API `/admin/mesh/*`, manifiesto Istio | [`src/modules/service-mesh/`](src/modules/service-mesh/), [`deploy/istio-mesh.yaml`](deploy/istio-mesh.yaml) |
| **Capa 4: Event Bus Dual & Webhooks** | RabbitMQ Topic Exchange + DLQ, Kafka streaming, Bridge Rabbit–Kafka, Deduplicación 24h, Webhooks HMAC + anti-SSRF | [`src/modules/event-bus/`](src/modules/event-bus/), [`src/modules/webhooks/webhooks.service.ts`](src/modules/webhooks/webhooks.service.ts), [`deploy/rabbitmq-definitions.json`](deploy/rabbitmq-definitions.json) |
| **Capa 5: Core Negocio & ETL Clientes** | Facturación IVA 15%, Pagos + Simulador SOA, Finanzas 10% comisión, Paquetes, Merge JIT y validación Cédula M10 | [`src/modules/facturas/`](src/modules/facturas/), [`src/modules/pagos/`](src/modules/pagos/), [`src/modules/finanzas/`](src/modules/finanzas/), [`src/modules/paquetes/`](src/modules/paquetes/), [`src/modules/clientes/customer-merge.service.ts`](src/modules/clientes/customer-merge.service.ts) |
| **Capa 6: Gateway, GraphQL & Contratos** | Config declarativa Kong, Resolver BFF `/graphql`, `ReservasDataLoader`, sanitizador, Registry de contratos YAML/JSON Schema | [`deploy/kong.yml`](deploy/kong.yml), [`src/modules/graphql/`](src/modules/graphql/), [`src/schema.gql`](src/schema.gql), [`src/modules/contracts/contracts.controller.ts`](src/modules/contracts/contracts.controller.ts), [`contracts/`](contracts/) |
| **Seguridad Zero Trust & OAuth2 M2M** | Token `client_credentials` + rotación de secretos + `@RequireScopes`, JWT Supabase, RBAC (`app_metadata.role`), BOLA Guard, QR HMAC-SHA256, Edge Rate Limit, IP Control, Auditoría JSONL | [`src/core/oauth2/`](src/core/oauth2/), [`src/core/guards/`](src/core/guards/), [`src/core/security/`](src/core/security/) |
| **Observabilidad y Logs Físicos** | `AsyncLocalStorage` (`X-Correlation-Id`, `traceparent`), logs diarios en `logs/`, reconstrucción de DAG y KPIs/SLO vuelos | [`src/core/tracing/`](src/core/tracing/), [`src/core/logger/`](src/core/logger/), [`src/modules/observabilidad/`](src/modules/observabilidad/), [`src/modules/telemetry/`](src/modules/telemetry/), [`src/modules/vuelos/socios/vuelos-slo.ts`](src/modules/vuelos/socios/vuelos-slo.ts) |
| **Capa 7A: Web SPA & Admin (React 18)** | Vistas de catálogo/reserva/vouchers y paneles operativos (`AdminDashboard`, Service Mesh, Sagas, Flota, Finanzas, Facturas) | [`frontend/src/pages/`](frontend/src/pages/), [`frontend/src/components/admin/`](frontend/src/components/admin/) |
| **Capa 7B: App Móvil (Flutter APK — RDA3)** | Marketplace 4 verticales, `ApiClient` con refresh 401 único y `X-Device-Fingerprint`, `SecureSesionStorage`, QR firmado, `ColaReservas` offline | [`booking_flutter/lib/`](booking_flutter/lib/), [`booking_flutter/test/`](booking_flutter/test/) |
| **Suite de Pruebas y CI/CD** | Unitarias, Contratos AJV/Pact, Integración, E2E, Benchmarks Autocannon y Pipelines GitHub Actions | [`test/`](test/), [`.github/workflows/deploy-azure.yml`](.github/workflows/deploy-azure.yml), [`.github/workflows/deploy-gcp.yml`](.github/workflows/deploy-gcp.yml), [`.github/workflows/flutter-apk.yml`](.github/workflows/flutter-apk.yml) |

---

## 7. Teoría Completa del Semestre (Semanas 1 a 16 + SOA) Mapeada al Código

A continuación se documenta **todo el contenido teórico visto en el semestre** ([`docs Paúl Rosero/teoria completa/`](docs%20Pa%C3%BAl%20Rosero/teoria%20completa/)), vinculando cada concepto con su definición, archivo/sección exacta donde se implementó, cómo se aplicó y qué aporta al sistema. Para análisis extendidos ficha a ficha, revisar también [`CUADERNO_RDA2_22_PAGINAS.md`](CUADERNO_RDA2_22_PAGINAS.md) y [`CUADERNO_SEMANAS_10_A_16_INTEGRACION.md`](CUADERNO_SEMANAS_10_A_16_INTEGRACION.md).

---

### Semana 1 · Introducción a la Integración de Sistemas y Enfoque API-First

| Tema / Concepto | Definición Breve | Carpeta / Archivo y Sección Exacta | Cómo se Aplicó en Booking | Qué Aporta / Qué Hace en el Sistema |
| :--- | :--- | :--- | :--- | :--- |
| **Tipos de Integración (Datos, Aplicaciones y Procesos)** | Integrar *datos* sincroniza registros entre repositorios; integrar *aplicaciones* conecta APIs; integrar *procesos* orquesta flujos de negocio de varios pasos. | [`database/01_master_migration_12_schemas.sql`](database/01_master_migration_12_schemas.sql), [`src/modules/esb/interna/saga-orchestrator.service.ts`](src/modules/esb/interna/saga-orchestrator.service.ts) | Datos aislados en 12 esquemas + aplicaciones conectadas vía adaptadores B2B + procesos orquestados con Sagas. | Evita acoplamiento directo entre bases y permite integrar socios externos heterogéneos en un flujo único de reserva. |
| **Enfoque API-First y Contratos** | Diseñar y publicar el contrato formal de la API antes o como fuente de verdad de la implementación. | [`contracts/`](contracts/), [`src/modules/contracts/contracts.controller.ts`](src/modules/contracts/contracts.controller.ts) (`ContractsController`) | Contratos YAML (`atracciones-openapi-v3.yaml`, `autos-openapi-v3.yaml`, `alojamientos-openapi-v2.yaml`, `vuelos-openapi-v2.yaml`) versionados y descargables en `/api/v1..v3/contracts`. | Permite que varios equipos estudien y desarrollen clientes React, Flutter y tiendas socias en paralelo sin ambigüedades. |
| **Estrategias Síncrona, Asíncrona e Híbrida** | *Síncrona* espera respuesta inmediata (REST/gRPC); *asíncrona* emite eventos sin bloquear; *híbrida* combina ambas según criticidad. | [`src/modules/esb/esb.controller.ts`](src/modules/esb/esb.controller.ts) (`@Post('checkout-saga')`), [`src/modules/event-bus/bridge/kafka-rabbit-bridge.service.ts`](src/modules/event-bus/bridge/kafka-rabbit-bridge.service.ts) | Búsqueda y cobro se responden síncronamente al turista; facturación post-venta, stock streaming y telemetría viajan por RabbitMQ/Kafka. | Reduce la latencia percibida en checkout y evita caídas en cascada durante picos de carga. |

---

### Semana 2 · REST Avanzado, HATEOAS Nivel 3, RFC 7807 y Versionamiento

| Tema / Concepto | Definición Breve | Carpeta / Archivo y Sección Exacta | Cómo se Aplicó en Booking | Qué Aporta / Qué Hace en el Sistema |
| :--- | :--- | :--- | :--- | :--- |
| **Principios REST y HATEOAS (Richardson Nivel 3)** | Estilo arquitectónico basado en recursos, verbos HTTP estándar, *statelessness* y respuestas autodescriptivas con hipervínculos (`_links`) de acciones válidas. | [`src/core/interceptors/hateoas.interceptor.ts`](src/core/interceptors/hateoas.interceptor.ts) (`HateoasInterceptor.addLinks`), registrado en [`src/main.ts#L178`](src/main.ts#L178) | Intercepta respuestas de atracciones, vuelos y reservas e inyecta `_links` (`self`, `reservar`, `hold`, `tickets`, `cancel`, `checkin`, `next`). | Desacopla al cliente de rutas fijas y documenta dinámicamente qué acciones proceden sobre cada recurso. |
| **Estándar RFC 7807 (Problem Details)** | Formato JSON estándar para errores HTTP (`type`, `title`, `status`, `detail`, `instance`, `code`, `invalidParams`). | [`src/core/filters/rfc7807-exception.filter.ts`](src/core/filters/rfc7807-exception.filter.ts) (`Rfc7807ExceptionFilter`), [`src/core/errors/codigo-error.ts`](src/core/errors/codigo-error.ts) | Filtro global (`useGlobalFilters`) captura toda excepción HTTP y errores 500 TypeORM convirtiéndolos en Problem Details estructurados. | Permite que Web y Flutter distingan errores de negocio exactos (`409` sin cupo o ventana cerrada) sin parsear texto frágil. |
| **Versionamiento de APIs y Compatibilidad** | Evolución controlada de endpoints (`/v1`, `/v2`, `/v3`) sin romper consumidores existentes. | [`src/main.ts#L161-L166`](src/main.ts#L161-L166) (`app.enableVersioning`, `VersioningType.URI`) | Habilitado prefijo `/api` con `defaultVersion: ['1', '2', '3']` y soporte dual v2/v3 en contratos B2B. | Mantiene funcionando clientes heredados v1/v2 mientras los socios nuevos operan con contratos canónicos v3. |
| **Documentación Dinámica (Swagger / OpenAPI y ReDoc)** | Generación interactiva y de lectura de la especificación OpenAPI directamente desde decoradores y DTOs. | [`src/main.ts#L180-L200`](src/main.ts#L180-L200) (`SwaggerModule.setup`) | Swagger UI publicado en `/api/docs` (JSON en `/api/docs-json`) y vista de lectura ReDoc publicada en `/api/redoc`. | Facilita pruebas interactivas para docentes y compañeros integradores con esquema `Bearer` y `X-Api-Key`. |

---

### Semana 3 · gRPC y Protocol Buffers (Proto3 sobre HTTP/2)

| Tema / Concepto | Definición Breve | Carpeta / Archivo y Sección Exacta | Cómo se Aplicó en Booking | Qué Aporta / Qué Hace en el Sistema |
| :--- | :--- | :--- | :--- | :--- |
| **gRPC sobre HTTP/2 y Contrato Proto3 Binario** | Framework RPC de alto rendimiento que usa multiplexación HTTP/2 y serialización binaria `.proto` más compacta que JSON. | [`src/proto/inventory.proto`](src/proto/inventory.proto), [`src/main.ts#L206-L233`](src/main.ts#L206-L233) (`Transport.GRPC`, puerto `50051`) | NestJS arranca como aplicación híbrida escuchando HTTP/REST y el microservicio gRPC `InventoryStockService` en el puerto `50051`. | Recibe actualizaciones de inventario desde tiendas socias con baja latencia sin saturar el pool HTTP/1.1. |
| **Modos RPC: Unario y Client Streaming** | *Unary RPC* es 1 petición → 1 respuesta; *Client Streaming* permite ráfagas continuas del cliente en un canal abierto hasta un resumen final. | [`src/modules/inventory/inventory-grpc.controller.ts#L37-L80`](src/modules/inventory/inventory-grpc.controller.ts) (`PushStockUpdate`, `StreamInventoryChanges`, `GetSlotAvailability`) | Expone `PushStockUpdate` (puntual), `StreamInventoryChanges` (ráfagas delta) y `GetSlotAvailability` (consulta), validando `service_id` + `x-api-key` en metadata. | Absorbe ventas masivas externas en tiempo real y propaga deltas de stock hacia `InventoryService` y el Event Bus. |
| **Consistencia Monotónica por Timestamp** | Descarte determinista de paquetes atrasados comparando `timestamp` contra el último evento procesado. | [`src/proto/inventory.proto#L56-L78`](src/proto/inventory.proto#L56-L78), [`src/modules/inventory/inventory.service.ts`](src/modules/inventory/inventory.service.ts) | Rechaza actualizaciones obsoletas devolviendo `STALE_TIMESTAMP_IGNORED` cuando llega un evento fuera de orden. | Evita que un mensaje retrasado de red sobreescriba un aforo más reciente ya confirmado. |

---

### Semana 4 · GraphQL, BFF y Resolución Anti-N+1 con DataLoader

| Tema / Concepto | Definición Breve | Carpeta / Archivo y Sección Exacta | Cómo se Aplicó en Booking | Qué Aporta / Qué Hace en el Sistema |
| :--- | :--- | :--- | :--- | :--- |
| **Esquema, Queries, Mutations y Tipos** | Lenguaje de consulta declarativo sobre grafo donde el cliente solicita exactamente los campos que necesita evitando *overfetching* y *underfetching*. | [`src/modules/graphql/graphql-bff.module.ts`](src/modules/graphql/graphql-bff.module.ts), [`src/modules/graphql/graphql-bff.resolver.ts`](src/modules/graphql/graphql-bff.resolver.ts), [`src/schema.gql`](src/schema.gql) | Expone `/graphql` (Apollo Server) con Queries (`catalogoUnificado`, `misReservas`, `obtenerFacturaCompleta`, `obtenerPaquetesDisponibles`) y Mutations (`checkoutOrquestado`, `cancelarReservaConSaga`, `checkInDigital`). | Ofrece un punto único BFF para obtener vistas compuestas de las 4 verticales en una sola petición HTTP. |
| **Problema N+1 y DataLoader Batch** | Evita ejecutar una consulta por cada ítem padre agrupando claves y consultando por lotes en una sola operación. | [`src/modules/graphql/dataloaders/reservas.dataloader.ts`](src/modules/graphql/dataloaders/reservas.dataloader.ts) (`ReservasDataLoader.batchLoadReservas`) | DataLoader con `Scope.REQUEST` ejecuta `Promise.all` con `WHERE cliente_id::text = ANY($1)` sobre los 4 esquemas verticales. | Elimina tormentas de consultas SQL manteniendo la separación física entre los 4 esquemas. |
| **Seguridad en Capa GraphQL** | Protección contra abuso de mutaciones, payloads maliciosos y consultas excesivas. | [`src/modules/graphql/security/gql-throttler.guard.ts`](src/modules/graphql/security/gql-throttler.guard.ts), [`src/modules/graphql/security/gql-sanitizer.ts`](src/modules/graphql/security/gql-sanitizer.ts) | Aplica `@UseGuards(GqlThrottlerGuard)` en mutaciones sensibles y sanitización (`sanitizeString`, `sanitizeObject`) sobre argumentos. | Previene denegación de servicio e inyección en el endpoint BFF `/graphql`. |

---

### Semana 5 (+ SOA) · SOA Práctica, ESB y Mensajería Empresarial

| Tema / Concepto | Definición Breve | Carpeta / Archivo y Sección Exacta | Cómo se Aplicó en Booking | Qué Aporta / Qué Hace en el Sistema |
| :--- | :--- | :--- | :--- | :--- |
| **Principios SOA: Reutilización, Encapsulamiento e Independencia Tecnológica** | Exponer capacidades de negocio interoperables detrás de contratos estándar sin acoplar al consumidor con el lenguaje o BD interna. | [`src/modules/nodes/nodes.service.ts`](src/modules/nodes/nodes.service.ts), [`src/modules/atracciones/acl/`](src/modules/atracciones/acl/), [`src/modules/autos/acl/`](src/modules/autos/acl/) | Booking integra backends heterogéneos (Node.js, Python/FastAPI, C#/.NET) encapsulados tras contratos REST OpenAPI y gRPC. | Cada equipo mantiene total autonomía tecnológica y despliega su nodo en Azure o Render sin romper a Booking. |
| **Integración SOAP/XML Legacy (Wrapper)** | Adaptación entre sistemas modernos REST/JSON y servicios XML/SOAP tradicionales usando envoltorios *Envelope*. | [`src/modules/atracciones/soap-wrapper.service.ts`](src/modules/atracciones/soap-wrapper.service.ts) (`SoapWrapperService.translateToSoap`) | Traduce payloads JSON REST a XML `<soapenv:Envelope>` y parsea respuestas XML heredadas de vuelta a JSON. | Demuestra interoperabilidad con sistemas empresariales legados orientados a contratos XML/WSDL. |
| **ESB (Enrutamiento, Transformación y Orquestación)** | Bus empresarial que media entre servicios heterogéneos, enruta mensajes y reemplaza acoplamientos directos. | [`src/modules/esb/interna/esb-internal-router.service.ts`](src/modules/esb/interna/esb-internal-router.service.ts) (`EsbInternalRouterService`), [`src/modules/esb/esb.module.ts`](src/modules/esb/esb.module.ts) | La Capa Interna ensambla vistas entre esquemas (`ensamblarVistaMisReservas`) y coordina Sagas; la Capa Externa transforma DTOs vía ACLs. | Centraliza las reglas transversales de negocio evitando SQL `JOIN`s prohibidos entre dominios. |
| **Colas vs Tópicos (RabbitMQ y Kafka)** | Las *colas* reparten trabajo puntual entre consumidores; los *tópicos Pub/Sub* transmiten flujos de eventos a múltiples suscriptores. | [`src/modules/event-bus/rabbitmq/rabbitmq-event-bus.service.ts`](src/modules/event-bus/rabbitmq/rabbitmq-event-bus.service.ts), [`src/modules/event-bus/kafka/kafka-event-bus.service.ts`](src/modules/event-bus/kafka/kafka-event-bus.service.ts) | RabbitMQ declara Exchange Topic `booking.events` y 6 colas durables; Kafka gestiona tópicos particionados de catálogo y telemetría. | Separa la mensajería transaccional de la analítica en streaming sin bloquear el checkout. |

---

### Semana 6 · Arquitectura Orientada a Eventos (EDA), Sagas y Brokers

| Tema / Concepto | Definición Breve | Carpeta / Archivo y Sección Exacta | Cómo se Aplicó en Booking | Qué Aporta / Qué Hace en el Sistema |
| :--- | :--- | :--- | :--- | :--- |
| **Coreografía vs Orquestación** | En *coreografía* cada servicio reacciona libremente a eventos; en *orquestación* un coordinador central dirige pasos y errores. | [`src/modules/esb/interna/saga-orchestrator.service.ts`](src/modules/esb/interna/saga-orchestrator.service.ts), [`src/modules/event-bus/consumer/rabbitmq-consumer.service.ts`](src/modules/event-bus/consumer/rabbitmq-consumer.service.ts) | Enfoque híbrido: **Saga Orquestada** para el checkout crítico multi-vertical + **EDA asíncrona** para post-venta, facturas y stock. | Combina visibilidad/rollback determinista en pagos con escalabilidad desacoplada en tareas posteriores. |
| **Patrón Saga (Compensaciones LIFO y Consistencia Eventual)** | Alternativa al bloqueo 2PC para transacciones distribuidas: si falla un paso, compensa en orden inverso los pasos previos. | [`src/modules/esb/interna/saga-orchestrator.service.ts`](src/modules/esb/interna/saga-orchestrator.service.ts), [`src/modules/esb/entities/saga-transaccion.entity.ts`](src/modules/esb/entities/saga-transaccion.entity.ts), [`saga-paso-journal.entity.ts`](src/modules/esb/entities/saga-paso-journal.entity.ts) | Persiste cada paso en `saga_pasos_journal` (o memoria con `SAGA_STORE=memory`); ante rechazo externo reembolsa 100% y libera cupo. | Garantiza que nunca quede dinero cobrado si un socio falla al confirmar la reserva. |
| **Desacoplamiento Espacial, Temporal, Semántico y Evolutivo** | Emisor y receptor no necesitan conocerse, estar en línea al mismo tiempo ni compartir esquema interno. | [`src/modules/event-bus/bridge/kafka-rabbit-bridge.service.ts`](src/modules/event-bus/bridge/kafka-rabbit-bridge.service.ts), [`src/modules/webhooks/`](src/modules/webhooks/) | Productores emiten eventos CloudEvents vía bridge con `EVENT_BUS_MODE` / `TELEMETRY_SINK` conmutables (`memory` vs broker real). | Permite sumar nuevos suscriptores (facturación, auditoría, finanzas) sin modificar el código del emisor. |

---

### Semana 7 · Esquemas, Compatibilidad, Registry y Validación en Runtime

| Tema / Concepto | Definición Breve | Carpeta / Archivo y Sección Exacta | Cómo se Aplicó en Booking | Qué Aporta / Qué Hace en el Sistema |
| :--- | :--- | :--- | :--- | :--- |
| **Schema-First vs Code-First y Formatos (OpenAPI, JSON Schema, Proto3)** | *Schema-first* parte del contrato (`.yaml`/`.proto`/`.json`); *Code-first* lo infiere desde clases/decoradores. | [`contracts/schemas/`](contracts/schemas/), [`src/proto/inventory.proto`](src/proto/inventory.proto), [`src/modules/graphql/models/`](src/modules/graphql/models/) | Convive Schema-first (OpenAPI YAML + JSON Schema + `.proto`) para contratos B2B con Code-first (GraphQL NestJS + `dto/` TypeScript) para el BFF. | Asegura rigor contractual hacia afuera y agilidad de desarrollo dentro del núcleo NestJS. |
| **Schema Registry y Gobernanza por Dominio** | Catálogo centralizado de versiones de esquemas para evitar cambios silenciosos incompatibles. | [`contracts/`](contracts/), [`src/modules/contracts/contracts.controller.ts`](src/modules/contracts/contracts.controller.ts), `src/modules/*/contract.yaml` | Cada módulo expone su `contract.yaml` y `ContractsController` sirve los YAML/JSON Schema oficiales de Atracciones, Autos, Vuelos y Alojamientos. | Da a cada socio una fuente única y descargable del contrato vigente. |
| **Validación Automática y Backward Compatibility** | Validar payloads en tiempo de ejecución contra el esquema oficial y evitar *breaking changes* en versiones activas. | [`src/core/validation/ajv-validation.pipe.ts`](src/core/validation/ajv-validation.pipe.ts) (`AjvValidationPipe`), [`src/core/validation/validation-pipe.ts`](src/core/validation/validation-pipe.ts), [`test/contract/contract-schemas.spec.ts`](test/contract/contract-schemas.spec.ts) | Monta globalmente `ValidationPipe` (`whitelist`, `forbidNonWhitelisted`, `transform`) junto a `AjvValidationPipe` (`ajv-formats`) sobre `contracts/schemas/`. | Bloquea payloads malformados antes de tocar la base de datos o enviar llamadas erróneas a los socios. |

---

### Semana 8 · API Gateways (Norte–Sur) y Service Mesh (Este–Oeste)

| Tema / Concepto | Definición Breve | Carpeta / Archivo y Sección Exacta | Cómo se Aplicó en Booking | Qué Aporta / Qué Hace en el Sistema |
| :--- | :--- | :--- | :--- | :--- |
| **API Gateway Norte–Sur (Kong Declarativo y BFF)** | Punto perimetral único entre clientes externos y el backend: enrutamiento, rate limiting, correlación e inyección de cabeceras. | [`deploy/kong.yml`](deploy/kong.yml), [`src/modules/graphql/graphql-bff.service.ts`](src/modules/graphql/graphql-bff.service.ts) | Configuración Kong DB-less (`_format_version: "3.0"`) con plugins `correlation-id`, `rate-limiting` y `request-transformer` para `/api` y cada vertical. | Protege el borde perimetral contra abuso externo y estandariza cabeceras desde el primer salto. |
| **Service Mesh Este–Oeste (Sidecar Proxy e Istio)** | Capa de infraestructura dedicada al tráfico interno entre microservicios con mTLS, observabilidad y detección de anomalías (*outlier detection*). | [`src/modules/service-mesh/interceptors/sidecar-proxy.interceptor.ts`](src/modules/service-mesh/interceptors/sidecar-proxy.interceptor.ts), [`service-mesh.service.ts`](src/modules/service-mesh/service-mesh.service.ts), [`deploy/istio-mesh.yaml`](deploy/istio-mesh.yaml) | Emula sidecars Envoy inyectando `X-Mesh-mTLS`, `X-Mesh-Sidecar` y Circuit Breaker interno por nodo + manifiesto Istio (`PeerAuthentication STRICT`, `DestinationRule`). | Aísla fallos internos entre `MS_CORE`, `MS_ESB`, `MS_PAG`, `MS_STK`, `MS_FAC`, `MS_CLI` y `MS_PROV`. |

---

### Semana 9 · Pruebas de Integración, Contract Testing, Mocks y CI/CD

| Tema / Concepto | Definición Breve | Carpeta / Archivo y Sección Exacta | Cómo se Aplicó en Booking | Qué Aporta / Qué Hace en el Sistema |
| :--- | :--- | :--- | :--- | :--- |
| **Pirámide de Pruebas (Unitarias, Integración, E2E y Móvil)** | Base amplia de tests unitarios rápidos, capa media de integración/contratos y punta de flujos E2E y widgets Flutter. | `src/**/*.spec.ts`, [`test/integration/`](test/integration/), [`test/e2e/e2e-flows.spec.ts`](test/e2e/e2e-flows.spec.ts), [`booking_flutter/test/`](booking_flutter/test/) | Jest para unitarias/integración/E2E (vuelos, pagos, nodos, alojamientos, webhooks, seguridad) + suite Flutter widget/model (`flutter test`). | Detecta regresiones en reglas de negocio (cancelación 24h/48h, cooldown 2h, Sagas) antes de desplegar. |
| **Contract Testing (AJV / Pact / Consumer–Provider)** | Verifica que productor y consumidor cumplan el mismo esquema sin depender de tener todos los entornos arriba a la vez. | [`test/contract/contract-schemas.spec.ts`](test/contract/contract-schemas.spec.ts), [`test/contracts/atracciones-consumer.pact.spec.ts`](test/contracts/atracciones-consumer.pact.spec.ts), [`package.json#L29-L30`](package.json#L29-L30) | Scripts `npm run test:contracts` y `npm run test:pact` validan respuestas contra JSON Schema y contratos consumidor-proveedor. | Evita rupturas cuando un socio modifica campos o códigos HTTP de sus endpoints. |
| **Mocking, Performance y CI/CD Automático** | Simulación controlada de servicios externos, pruebas de carga y automatización de build/test/deploy por commit. | [`test/mocks/mock-graphql.js`](test/mocks/mock-graphql.js), [`test/performance/autocannon-benchmark.js`](test/performance/autocannon-benchmark.js), [`.github/workflows/deploy-azure.yml`](.github/workflows/deploy-azure.yml), [`.github/workflows/flutter-apk.yml`](.github/workflows/flutter-apk.yml) | Workflows automáticos en `main` ejecutan compilación, Jest (`vuelos`, `pagos`, `nodes`), despliegue a Azure y compilación/publicación de `booking.apk`. | Garantiza entregas repetibles y un APK siempre compilado tras pasar `flutter analyze` y `flutter test`. |

---

### Semana 10 · Observabilidad, OpenTelemetry, Trazas y Logs JSONL

| Tema / Concepto | Definición Breve | Carpeta / Archivo y Sección Exacta | Cómo se Aplicó en Booking | Qué Aporta / Qué Hace en el Sistema |
| :--- | :--- | :--- | :--- | :--- |
| **Los 3 Pilares (Logs, Métricas y Trazas) sin Saturar BD** | Logs discretos inmutables, métricas agregadas de latencia/error y trazas causales de punta a punta; nunca guardar tráfico HTTP en PostgreSQL. | [`src/core/logger/winston-logger.service.ts`](src/core/logger/winston-logger.service.ts), [`src/core/logger/structured-http-request.middleware.ts`](src/core/logger/structured-http-request.middleware.ts), [`src/modules/observabilidad/observabilidad.service.ts`](src/modules/observabilidad/observabilidad.service.ts) | Escribe logs diarios estructurados JSONL en `logs/` con enmascaramiento de secretos/tarjetas; `buscarLogsFisicosPorCorrelationId` acota lectura a 7 días y 5 MB max. | Mantiene diagnóstico forense rápido sin consumir conexiones ni cuota de PostgreSQL en Azure/Supabase. |
| **OpenTelemetry y Context Propagation (`traceparent` W3C)** | Estándar de instrumentación abierta para propagar `trace_id`, `span_id` y correlación asíncrona entre saltos. | [`src/tracing.ts`](src/tracing.ts) (línea 2 de `src/main.ts`), [`src/core/tracing/trace-context.service.ts`](src/core/tracing/trace-context.service.ts), [`trace-context.interceptor.ts`](src/core/tracing/trace-context.interceptor.ts) | `AsyncLocalStorage` mantiene el contexto vivo e `instrumentAxios()` propaga `X-Correlation-Id` y `traceparent` hacia los socios; OTel HTTP exporter activable bajo demanda (`OTEL_ENABLED=true`). | Permite rastrear una petición desde Flutter/React pasando por el ESB hasta el socio externo y regresar. |
| **KPIs, SLI, SLO, Error Budget y Panel Embebido** | Indicadores cuantitativos de confiabilidad (p95, tasa de éxito, disponibilidad y presupuesto de fallo). | [`src/modules/vuelos/socios/vuelos-slo.ts`](src/modules/vuelos/socios/vuelos-slo.ts), [`vuelos-observabilidad.ts`](src/modules/vuelos/socios/vuelos-observabilidad.ts), [`src/modules/observabilidad/observabilidad.controller.ts`](src/modules/observabilidad/observabilidad.controller.ts) | Define metas SLO concretas (`busqueda_disponible 99.5%`, `busqueda_rapida 95% < 3s`, `reembolso_total 100%`) y reconstruye el grafo DAG de trazas en `/api/v2/observabilidad/trazas/:correlationId`. | Sustituye stacks pesados en tiers gratuitos dando visibilidad directa de latencias, burn rate y salud LED. |

#### Cómo se ve esto en el proyecto (Semana 10)

- **Ejemplo real:** una reserva de alojamiento con socio recorre `disponibilidad → clientes → /alojamientos/availability → /alojamientos/orders/create → copia local`. Cada salto lleva el mismo `X-Correlation-Id` y un `traceparent`; si el socio responde 400, el log JSONL y el *proceso en vivo* del panel admin muestran en qué paso falló y qué devolvió el socio (`invalidParams`).
- **Logs:** JSONL diarios en `logs/` (con secretos enmascarados), nunca en PostgreSQL.
- **Métricas:** `GET /api/v1/observabilidad/metrics` (formato Prometheus).
- **Trazas/spans:** `src/tracing.ts` exporta spans OTLP a Jaeger **solo si `OTEL_ENABLED=true`**. En Azure viene apagado: hoy en producción se ven las trazas por *correlation id* desde el panel admin, y los spans en Jaeger se ven levantando el stack local (ver [sección 9](#9-cómo-ver-trazas-spans-y-métricas)).
- **Pendiente honesto:** no hay un Jaeger/Tempo desplegado en la nube; los SLO completos están definidos para vuelos y el resto de verticales reutilizan el proceso en vivo.

---

### Semana 11 · Seguridad en Integraciones (OAuth2 M2M, JWT, RBAC, BOLA, HMAC y Zero Trust)

| Tema / Concepto | Definición Breve | Carpeta / Archivo y Sección Exacta | Cómo se Aplicó en Booking | Qué Aporta / Qué Hace en el Sistema |
| :--- | :--- | :--- | :--- | :--- |
| **OAuth 2.0 M2M (`client_credentials`), Scopes y Rotación** | Autenticación máquina-a-máquina entre servicios con tokens efímeros JWT y permisos granulares (*scopes*). | [`src/core/oauth2/oauth2-internal.service.ts`](src/core/oauth2/oauth2-internal.service.ts), [`oauth2.controller.ts`](src/core/oauth2/oauth2.controller.ts), [`client-credentials.guard.ts`](src/core/oauth2/guards/client-credentials.guard.ts), [`require-scopes.decorator.ts`](src/core/oauth2/decorators/require-scopes.decorator.ts) | Endpoint `POST /api/v1/oauth2/token` valida secretos bcrypt/env de `client_esb_orchestrator` y clientes verticales, emite Bearer M2M y soporta `OAUTH2_JWT_PREVIOUS_SECRET` para rotación sin caída. | Garantiza confianza criptográfica verificable entre microservicios internos bajo Zero Trust. |
| **JWT, RBAC Seguro y Mitigación BOLA / IDOR** | Autorización basada en roles confiables del servidor y validación estricta de que el usuario solo acceda a sus propios recursos. | [`src/core/guards/supabase-auth.guard.ts`](src/core/guards/supabase-auth.guard.ts), [`roles.guard.ts`](src/core/guards/roles.guard.ts), [`resource-ownership.guard.ts`](src/core/guards/resource-ownership.guard.ts) (`assertResourceOwnership`) | `RolesGuard` lee exclusivamente `app_metadata.role` (bloqueando manipulación de `user_metadata`) y `ResourceOwnershipGuard` protege reservas y facturas por cliente/email. | Impide escalación de privilegios y acceso cruzado a reservas o facturas de otros viajeros (OWASP API1). |
| **Criptografía Práctica: Vouchers HMAC, mTLS y Brokers Seguros** | Integridad verificable mediante firma simétrica HMAC-SHA256 con comparación en tiempo constante y cifrado de transporte. | [`src/core/security/voucher-qr-signer.service.ts`](src/core/security/voucher-qr-signer.service.ts) (`timingSafeEqual`), [`src/modules/webhooks/webhooks.service.ts`](src/modules/webhooks/webhooks.service.ts), [`deploy/rabbitmq-definitions.json`](deploy/rabbitmq-definitions.json) | Firma vouchers QR con HS256 (`VoucherQrSignerService`), valida firmas HMAC + anti-SSRF en webhooks entrantes y endurece RabbitMQ/Kafka (`SSL/SASL` y sin `guest/guest`). | Evita QR falsificados en check-in y protege colas y callbacks contra suplantación. |
| **Defensa de Borde, Seguridad Móvil y Auditoría Inmutable** | Rate limiting por IP/rol, control de acceso IP, almacenamiento cifrado móvil y bitácora de eventos de seguridad. | [`src/core/security/edge-rate-limit.middleware.ts`](src/core/security/edge-rate-limit.middleware.ts), [`ip-access-control.middleware.ts`](src/core/security/ip-access-control.middleware.ts), [`security-audit.service.ts`](src/core/security/security-audit.service.ts), [`booking_flutter/lib/services/sesion_storage.dart`](booking_flutter/lib/services/sesion_storage.dart) | Rate limiting diferenciado público (`600/min`) vs admin (`1200/min`), auditoría `auth.access.denied_*` con redacción de secretos, y `SecureSesionStorage` (`flutter_secure_storage`) + refresh 401 único en `ApiClient`. | Protege la API contra abuso y resguarda tokens del turista cifrados en Android Keystore. |

#### Cómo se ve esto en el proyecto (Semana 11)

- **Ejemplo real:** la app Flutter guarda la sesión en `flutter_secure_storage` (Android Keystore), manda `Authorization: Bearer <JWT de Supabase>` y, si recibe 401, refresca el token una sola vez. El backend valida el rol desde `app_metadata.role`, así que un usuario no puede volverse ADMIN editando su perfil.
- **BOLA:** `ResourceOwnershipGuard` impide ver o cancelar reservas/facturas de otro cliente aunque se adivine el id.
- **Entre servicios:** OAuth2 `client_credentials` (`POST /api/v1/oauth2/token`) con scopes, y los vouchers QR van firmados con HMAC.
- **Buenas prácticas para el equipo:** nunca pegar tokens Bearer en chats ni capturas; si se filtró uno, cerrar sesión para invalidarlo.
- **Pendiente honesto:** el APK se firma hoy con la llave *debug* del runner (faltan los secretos `ANDROID_KEYSTORE_*`), por eso cada actualización exige desinstalar; mTLS se demuestra en el Service Mesh interno, no entre Azure y los socios.

---

### Semana 12 · Interoperabilidad Técnica, Sintáctica y Semántica

| Tema / Concepto | Definición Breve | Carpeta / Archivo y Sección Exacta | Cómo se Aplicó en Booking | Qué Aporta / Qué Hace en el Sistema |
| :--- | :--- | :--- | :--- | :--- |
| **Interoperabilidad Técnica, Sintáctica y Semántica** | *Técnica*: conectividad HTTP/2, REST, TLS. *Sintáctica*: JSON/XML/Proto3. *Semántica*: que "confirmado asistido", precios con IVA o estados signifiquen lo mismo entre sistemas. | [`src/modules/atracciones/acl/dilan-atracciones.adapter.ts`](src/modules/atracciones/acl/dilan-atracciones.adapter.ts), [`src/modules/autos/acl/autos-circuit-breaker.adapter.ts`](src/modules/autos/acl/autos-circuit-breaker.adapter.ts), [`src/modules/vuelos/socios/vuelos-socios.service.ts`](src/modules/vuelos/socios/vuelos-socios.service.ts) | Normaliza campos dispares (`pickup_date` vs `retiro.fecha`, `CONFIRMADO_ASISTIDO` vs `CHECKIN_COMPLETED`/`PICKED_UP`, teléfonos `09XXXXXXXX` vs `+593`, cálculos base vs IVA 15%). | Logra que el usuario en React o Flutter vea catálogos, precios y estados unificados sin notar que provienen de 8+ backends distintos. |
| **Estándares Abiertos (CloudEvents, OpenAPI, XML/SOAP, HAL/_links)** | Uso de sobres y convenciones reconocidas por la industria para intercambiar datos entre organizaciones independientes. | [`src/modules/webhooks/dto/inbound-cloud-event.dto.ts`](src/modules/webhooks/dto/inbound-cloud-event.dto.ts), [`src/modules/atracciones/soap-wrapper.service.ts`](src/modules/atracciones/soap-wrapper.service.ts), [`contracts/`](contracts/) | Webhooks usan especificación CloudEvents; APIs REST usan OpenAPI 3 + RFC 7807 + `_links`; sistemas legados usan wrapper SOAP/XML. | Reduce fricción al incorporar nuevos socios B2B durante las pruebas integradoras. |

---

### Semana 13 · ESB vs Microservicios: Enfoque Híbrido

| Tema / Concepto | Definición Breve | Carpeta / Archivo y Sección Exacta | Cómo se Aplicó en Booking | Qué Aporta / Qué Hace en el Sistema |
| :--- | :--- | :--- | :--- | :--- |
| **Cuándo usar ESB vs Microservicios ("Smart Pipes vs Smart Endpoints")** | Un ESB puro centraliza todo pero puede ser cuello de botella; microservicios puros ("dumb pipes") distribuyen toda coordinación pero complican Sagas y vistas compuestas. | [`src/modules/esb/`](src/modules/esb/) vs módulos autónomos `src/modules/*` y socios externos | **Decisión arquitectónica híbrida:** los socios y verticales conservan autonomía ("smart endpoints"), el **ESB** se limita a orquestar Sagas + ensamblar esquemas sin `JOIN`s, y el **Event Bus** saca carga pesada fuera del ESB. | Evita el antipatrón de "ESB monolítico bloqueante" manteniendo coordinación transaccional clara y demostrable. |

---

### Semana 14 · Integración de Datos, ETL/ELT, Outbox CDC y Deduplicación

| Tema / Concepto | Definición Breve | Carpeta / Archivo y Sección Exacta | Cómo se Aplicó en Booking | Qué Aporta / Qué Hace en el Sistema |
| :--- | :--- | :--- | :--- | :--- |
| **ETL vs ELT y Calidad / Deduplicación de Datos** | *ETL* limpia/transforma antes de almacenar; *ELT* ingesta y transforma luego; ambos exigen validar calidad, formatos y duplicados. | [`src/modules/clientes/customer-merge.service.ts`](src/modules/clientes/customer-merge.service.ts) (`CustomerMergeService`), [`src/core/entities/cliente-socio-mapeo.entity.ts`](src/core/entities/cliente-socio-mapeo.entity.ts) | Valida cédula ecuatoriana (algoritmo Módulo 10) vs pasaporte, normaliza teléfonos y resuelve identidad JIT entre cliente local y su ID en sistemas externos (`cliente-socio-mapeo`). | Evita crear clientes duplicados en las tiendas de los socios y unifica el historial de "Mis Reservas". |
| **CDC (Change Data Capture) mediante Outbox + Feeds** | Capturar cambios de estado persistidos en BD para propagarlos de forma confiable hacia otros consumidores sin *polling* ciego de tablas internas. | [`src/modules/atracciones/entities/evento-outbox.entity.ts`](src/modules/atracciones/entities/evento-outbox.entity.ts), feeds `/eventos` en atracciones y autos, [`KafkaRabbitBridgeService`](src/modules/event-bus/bridge/kafka-rabbit-bridge.service.ts) | Cada mutación crítica deja registro en outbox/auditoría y se publica hacia RabbitMQ/Kafka propagando cambios de catálogo y órdenes. | Garantiza consistencia eventual y trazabilidad entre bases de datos físicamente separadas. |

#### Cómo se ve esto en el proyecto (Semana 14)

- **Ejemplo real:** al reservar con un socio, el cliente local se cruza con su id en el sistema del socio (`cliente-socio-mapeo`) para no duplicarlo; la cédula se valida con Módulo 10 y el teléfono se normaliza antes de enviarlo.
- **Fuente de verdad:** en *Mis Reservas* (Flutter) la lista del servidor manda para alojamientos; la copia local solo cubre los primeros minutos tras reservar y se descarta si el servidor ya respondió (evita estados incoherentes entre web y móvil).
- **CDC:** outbox + feeds `/eventos` + puente Kafka/RabbitMQ propagan cambios entre esquemas separados.
- **Pendiente honesto:** no hay un *data warehouse*/ELT analítico; la integración de datos es operacional (deduplicación, mapeo y outbox).

---

### Semana 15 · Resiliencia, Tolerancia a Fallos y Patrones de Fiabilidad

| Tema / Concepto | Definición Breve | Carpeta / Archivo y Sección Exacta | Cómo se Aplicó en Booking | Qué Aporta / Qué Hace en el Sistema |
| :--- | :--- | :--- | :--- | :--- |
| **Idempotencia, Timeouts y Conexiones Persistentes** | Garantizar mismo efecto ante reintentos, cortar esperas largas y reutilizar sockets TCP/TLS hacia BD o socios remotos. | [`src/common/guards/idempotency-key.guard.ts`](src/common/guards/idempotency-key.guard.ts), [`src/core/http/conexiones-persistentes.ts`](src/core/http/conexiones-persistentes.ts), [`booking_flutter/lib/offline/cola_reservas.dart`](booking_flutter/lib/offline/cola_reservas.dart) | Exige `Idempotency-Key` UUID v4 en mutaciones, guarda `idempotencyKey` fija en cola offline de Flutter, configura pool keep-alive PostgreSQL (`src/app.module.ts#L62`) y timeout estricto de 5000 ms en adaptadores. | Impide cobros dobles y evita que un socio lento agote descriptores o conexiones en Azure B1. |
| **Circuit Breaker, Fallback y Kill-Switch** | Aislar automáticamente o manualmente nodos degradados devolviendo modo degradado operativo. | [`dilan-atracciones.adapter.ts`](src/modules/atracciones/acl/dilan-atracciones.adapter.ts), [`autos-circuit-breaker.adapter.ts`](src/modules/autos/acl/autos-circuit-breaker.adapter.ts), [`alojamientos-circuit-breaker.adapter.ts`](src/modules/alojamientos/acl/alojamientos-circuit-breaker.adapter.ts), [`connector-health.service.ts`](src/modules/admin/connector-health.service.ts) | Abre circuito tras 3 fallos consecutivos (`OPEN` 30s → `HALF_OPEN`), soporta `MANUALLY_OPEN` (Kill-Switch desde Admin) y activa fallbacks locales en caché. | Cumple **CE01**: aunque caigan todos los nodos externos, Booking Central sigue operativo. |
| **Dead Letter Queues (DLQ)** | Cola de aislamiento para mensajes que fallan reiteradamente en el bus para inspección y reproceso posterior sin perder datos. | [`src/modules/event-bus/rabbitmq/rabbitmq-event-bus.service.ts#L19-L79`](src/modules/event-bus/rabbitmq/rabbitmq-event-bus.service.ts) (`QUEUES.DEAD_LETTER`, `q.dead_letter`) | Configura `'x-dead-letter-routing-key': 'q.dead_letter'` en todas las colas del Topic Exchange `booking.events`. | Evita bucles infinitos de mensajes venenosos (*poison pills*) y habilita auditoría operativa. |
| **Chaos Engineering (Inyección Controlada de Fallos)** | Inyectar latencia o fallos simulados de forma controlada para verificar compensaciones antes de producción. | [`src/modules/pagos/pagos.service.ts#L20-L25`](src/modules/pagos/pagos.service.ts) (`ModoSimuladorPago`), [`src/modules/esb/interna/saga-orchestrator.service.ts#L27`](src/modules/esb/interna/saga-orchestrator.service.ts) (`simular_fallo_en_paso`) | Modos configurables (`RECHAZO_FONDOS`, `TIMEOUT_RED`, `ERROR_INTERNO`, `FRAUDE`, `INVENTARIO_AGOTADO`) protegidos por guards (`SimulatorConfigurationGuard`) para disparar rollbacks LIFO reales en pruebas/demo. | Permite demostrar en vivo ante el docente cómo la Saga compensa automáticamente un fallo sin quedar inconsistente. |

#### Cómo se ve esto en el proyecto (Semana 15)

- **Ejemplo real:** si el socio de alojamiento rechaza la orden (400/422), la saga compensa lo ya hecho y el usuario ve «El hotel X rechazó los datos: …» en vez de un error genérico; la reserva no queda a medias.
- **Idempotencia:** la cola offline de Flutter conserva la misma `Idempotency-Key`, así un reintento sin señal no duplica la reserva ni el cobro.
- **Circuit breaker + kill-switch:** tras 3 fallos el adaptador abre 30 s y responde con caché/fallback; el admin puede abrirlo a mano.
- **Pendiente honesto:** los reintentos con *backoff* se aplican en la app y en colas, no en todos los adaptadores HTTP.

---

### Semana 16 · Proyecto Final Multi-Dominio y Marketplace Móvil Flutter (Reto 3)

| Tema / Concepto | Definición Breve | Carpeta / Archivo y Sección Exacta | Cómo se Aplicó en Booking | Qué Aporta / Qué Hace en el Sistema |
| :--- | :--- | :--- | :--- | :--- |
| **Arquitectura Híbrida Segregada (Web Admin + Móvil Cliente)** | Separar la interfaz operativa/administrativa de alto control del cliente móvil orientado al consumidor final consumiendo el mismo core API. | [`frontend/src/`](frontend/src/) (React 18 Admin + Web), [`booking_flutter/lib/`](booking_flutter/lib/) (Flutter Android/Web) | React conserva los paneles de Service Mesh, Sagas LIFO, Flota/Cooldown 2h, Finanzas y Facturación; Flutter brinda búsqueda, reserva, check-in QR y Mis Reservas móvil sobre contratos OpenAPI v3 congelados. | Cero regresiones en APIs de producción mientras se entrega una experiencia nativa Android completa en APK. |
| **Seguridad, Resiliencia Offline y Despliegue Automatizado Móvil** | Manejo de tokens cifrados, reintento transparente 401, colas sin conexión y publicación continua de binarios. | [`booking_flutter/lib/services/api_client.dart`](booking_flutter/lib/services/api_client.dart), [`sesion_storage.dart`](booking_flutter/lib/services/sesion_storage.dart), [`cola_reservas.dart`](booking_flutter/lib/offline/cola_reservas.dart), [`voucher_qr_screen.dart`](booking_flutter/lib/screens/reservas/voucher_qr_screen.dart), [`.github/workflows/flutter-apk.yml`](.github/workflows/flutter-apk.yml) | Almacena sesión cifrada con Android Keystore, sincroniza reservas en segundo plano, valida reglas de negocio (fechas, cooldown 2h, cancelación 24h/48h) y compila `booking.apk` automáticamente tras `flutter analyze` y `flutter test`. | Completa la integración extremo a extremo (BD → Microservicios → ESB/Mesh/EventBus → Gateway → Web & APK). |

#### Cómo se ve esto en el proyecto (Semana 16)

- **Ejemplo real:** un mismo backend sirve a la web React (admin + marketplace) y a la app Flutter; cada push a `main` que toque `booking_flutter/` ejecuta `flutter analyze` + `flutter test` y publica `booking.apk` en el release `apk-movil-latest` (con `version.json` para forzar actualización).
- **Multi-dominio:** atracciones, autos, alojamientos y vuelos comparten modelo de `Reserva`, facturación con IVA 15 % y estados unificados (`CANCELADO`, `CONFIRMADO_ASISTIDO`, check-out).
- **Pendiente honesto:** no hay build de iOS (requiere macOS/runner de Apple y cuenta de desarrollador); la alternativa sin Mac es la versión web de Flutter.

---

## 8. Guía Rápida de Defensa Oral, Despliegue Local y Producción

### Preguntas Clave que suele hacer el Ingeniero (Respuestas Directas)

1. **¿Cómo unen datos de Clientes, Facturas y Reservas sin `JOIN`s SQL?**  
   *Respuesta:* Por principio *Database-per-Service* hay 12 esquemas aislados en [`01_master_migration_12_schemas.sql`](database/01_master_migration_12_schemas.sql). El ESB Interno ([`EsbInternalRouterService`](src/modules/esb/interna/esb-internal-router.service.ts)) y GraphQL ([`ReservasDataLoader`](src/modules/graphql/dataloaders/reservas.dataloader.ts)) ejecutan consultas paralelas por esquema y ensamblan los objetos en memoria.
2. **¿Qué diferencia hay entre el ESB, el Event Bus y el Service Mesh en este proyecto?**  
   *Respuesta:* El **ESB** ([`src/modules/esb/`](src/modules/esb/)) orquesta reglas de negocio y Sagas LIFO; el **Service Mesh** ([`src/modules/service-mesh/`](src/modules/service-mesh/)) gobierna la red Este–Oeste entre los 7 nodos internos (mTLS, latencia, `traceparent`, Circuit Breaker de sidecar); el **Event Bus** ([`src/modules/event-bus/`](src/modules/event-bus/)) transporta mensajes asíncronos desacoplados con RabbitMQ (colas transaccionales + DLQ) y Kafka (catálogo/telemetría).
3. **¿Qué pasa si un socio externo (Atracciones, Autos, Hoteles o Aerolínea) se cae en pleno checkout?**  
   *Respuesta:* El adaptador ACL ([`src/modules/*/acl/`](src/modules/atracciones/acl/)) corta a los `5000 ms` (`TIMEOUT_MS`) y tras 3 fallos abre su Circuit Breaker (`OPEN`, 30s) respondiendo con fallbacks locales; si ya se había cobrado al usuario durante un checkout compuesto, [`SagaOrchestratorService`](src/modules/esb/interna/saga-orchestrator.service.ts) ejecuta compensación LIFO, reembolsa el 100% en `PagosService`, emite `saga.compensate` a RabbitMQ y responde `409 Conflict`.
4. **¿Por qué usan REST, gRPC y GraphQL juntos?**  
   *Respuesta:* **REST OpenAPI (`v1/v2/v3`)** para compatibilidad B2B estándar con socios y móvil; **gRPC binario HTTP/2 (`:50051`)** para ingesta masiva y streaming de stock en tiempo real ([`inventory.proto`](src/proto/inventory.proto)); **GraphQL (`/graphql`)** como BFF agregador con `DataLoader` Anti-N+1 para consultas compuestas sin múltiples rondas HTTP.
5. **¿Dónde guardan las trazas y logs HTTP de red?**  
   *Respuesta:* **Nunca en PostgreSQL.** [`WinstonPhysicalLoggerService`](src/core/logger/winston-logger.service.ts) los escribe en disco en formato JSONL diario dentro de `logs/` redactando tokens/tarjetas, propagando `X-Correlation-Id` y `traceparent` ([`src/tracing.ts`](src/tracing.ts)); solo la auditoría transaccional de negocio y diarios de Saga se persisten en `schema_auditoria`.

---

### Comandos de Ejecución Local, Pruebas y Despliegue

#### Prerrequisitos
- Node.js 22+ (`engines.node >= 22` en [`package.json`](package.json))
- Docker y Docker Compose (opcional para PostgreSQL 16 local en [`docker-compose.yml`](docker-compose.yml))
- Flutter SDK (para ejecutar o compilar [`booking_flutter/`](booking_flutter/))

#### Ejecución Local
```bash
# 1. Levantar PostgreSQL local (opcional si no se usa Supabase)
docker-compose up -d

# 2. Instalar dependencias y arrancar Backend (HTTP :3000 + gRPC :50051)
npm install
npm run start:dev
# Swagger UI: http://localhost:3000/api/docs | ReDoc: http://localhost:3000/api/redoc

# 3. Arrancar Frontend Web React Admin & Marketplace
cd frontend
npm install
npm run dev
# Web: http://localhost:5173

# 4. Ejecutar / compilar Marketplace Móvil Flutter (RDA3)
cd ../booking_flutter
flutter pub get
flutter run -d chrome      # o flutter run en emulador/dispositivo Android
flutter build apk --release
```

#### Verificación de Pruebas y Despliegue
```bash
# Compilar backend y correr pruebas
npm run build
npm test
npm run test:contracts
npm run test:pact

# Pruebas de aplicación móvil Flutter
cd booking_flutter
flutter analyze --no-pub --no-fatal-infos
flutter test --no-pub
```

- **Producción Backend Azure:** desplegado automáticamente vía [`.github/workflows/deploy-azure.yml`](.github/workflows/deploy-azure.yml) (`https://booking-core-api.azurewebsites.net`) y manual vía `npm run deploy:azure`.
- **Contenedor GCE + Caddy TLS (HTTP + gRPC `:50051`):** [`deploy/docker-compose.yml`](deploy/docker-compose.yml), [`deploy/Caddyfile`](deploy/Caddyfile) y [`.github/workflows/deploy-gcp.yml`](.github/workflows/deploy-gcp.yml).
- **Release Automático APK Móvil:** [`.github/workflows/flutter-apk.yml`](.github/workflows/flutter-apk.yml) publica `booking.apk` en el tag `apk-movil-latest`.

### Documentación Complementaria en el Repositorio
- [`CUADERNO_RDA2_22_PAGINAS.md`](CUADERNO_RDA2_22_PAGINAS.md) — 22 fichas técnicas detalladas del proyecto (RDA2).
- [`CUADERNO_SEMANAS_10_A_16_INTEGRACION.md`](CUADERNO_SEMANAS_10_A_16_INTEGRACION.md) — Dossier teórico-práctico de Semanas 10 a 16.
- [`RDA3/Indicaciones/PLAN_IMPLEMENTACION_SEGURIDAD_RDA3.md`](RDA3/Indicaciones/PLAN_IMPLEMENTACION_SEGURIDAD_RDA3.md) — Plan maestro de seguridad Zero Trust y OAuth 2.0.
- [`docs Paúl Rosero/context/preguntas.md`](docs%20Pa%C3%BAl%20Rosero/context/preguntas.md) — Banco de preguntas y respuestas para defensa oral.

---

## 9. Cómo Ver Trazas, Spans y Métricas

Hay **dos caminos**: lo que ya funciona en producción sin instalar nada, y el stack completo de spans (Jaeger) que se levanta a propósito.

### 9.1 Lo que ya está en producción (sin instalar nada)

| Qué quieres ver | Dónde | Quién puede |
| :--- | :--- | :--- |
| Proceso en vivo de una reserva (paso a paso, en qué salto falló) | Web → `/admin` → **🔬 Servicios & Prov.** → Vuelos / Autos / Atracciones / Alojamientos → *Proceso en vivo* | Usuario con rol `ADMIN` |
| Objetivos SLO, burn rate y salud | Web → `/admin` → **📊 Observabilidad & Finanzas** | `ADMIN` |
| Traza completa por correlation id (JSON, grafo DAG) | `GET https://booking-core-api.azurewebsites.net/api/v1/observabilidad/trazas/<correlationId>` | JWT con rol `ADMIN` o `MANTENIMIENTO` |
| SLO en JSON | `GET .../api/v1/observabilidad/slo` | `ADMIN` o `MANTENIMIENTO` |
| Métricas formato Prometheus | `GET .../api/v1/observabilidad/metrics` | Público |

El *correlation id* sale en la cabecera de respuesta `X-Correlation-Id` (pestaña *Network* del navegador) y en los logs JSONL.

### 9.2 Spans reales en Jaeger (local, para la demo)

```bash
# 1. Levantar Jaeger + Prometheus + Grafana
docker compose -f docker-compose.observability.yml up -d

# 2. Encender OpenTelemetry en el backend (en .env o en la terminal)
export OTEL_ENABLED=true
export OTEL_SERVICE_NAME=booking-core-api
export OTEL_EXPORTER_OTLP_ENDPOINT=http://localhost:4318
export OTEL_TRACES_SAMPLER_ARG=1
npm run start:dev      # en consola debe salir: [otel] trazas activas → http://localhost:4318/v1/traces

# 3. Generar tráfico (Swagger http://localhost:3000/api/docs, la web en :5173 o la app Flutter apuntando al backend local)
```

| Herramienta | URL | Qué se ve |
| :--- | :--- | :--- |
| **Jaeger** | http://localhost:16686 | Service `booking-core-api` → *Find Traces* → cada traza con sus spans (petición entrante y llamadas salientes a socios, con duración) |
| **Prometheus** | http://localhost:9090 | Raspa `/api/v1/observabilidad/metrics` cada 15 s ([`deploy/prometheus.yml`](deploy/prometheus.yml)) |
| **Grafana** | http://localhost:3001 (`admin` / `booking_obs_admin` por defecto) | Agregar datasources Prometheus (`http://prometheus:9090`) y Jaeger (`http://jaeger:16686`) para dashboards |

### 9.3 Spans en la nube (opcional)

Azure App Service no puede alojar Jaeger, así que los spans se mandan a un backend OTLP externo. No se sube ningún archivo: solo se configuran variables en **Azure Portal → App Service `booking-core-api` → Configuración → Variables de entorno** (y se reinicia):

| Variable | Valor |
| :--- | :--- |
| `OTEL_ENABLED` | `true` |
| `OTEL_EXPORTER_OTLP_ENDPOINT` | URL OTLP HTTP del proveedor (sin `/v1/traces`; el código lo agrega) |
| `OTEL_EXPORTER_OTLP_HEADERS` | Credencial del proveedor, p. ej. `Authorization=Basic <token>` (el exporter de OpenTelemetry la lee sola) |
| `OTEL_TRACES_SAMPLER` + `OTEL_TRACES_SAMPLER_ARG` | `parentbased_traceidratio` y `0.1` (10 % de las trazas) para no gastar cuota; sin `OTEL_TRACES_SAMPLER` el ratio no se aplica y se envía el 100 % |

Opciones: **Grafana Cloud** (plan gratuito con Tempo; se ve en *Explore → Tempo*), **Jaeger en una VM** (p. ej. el contenedor de GCE de [`deploy/docker-compose.yml`](deploy/docker-compose.yml) exponiendo 4318 detrás de Caddy) o **Azure Application Insights** (requiere su propio exporter/distro). Si algo falla al arrancar, la API sigue funcionando y solo avisa `[otel] no se pudo iniciar` en consola.
