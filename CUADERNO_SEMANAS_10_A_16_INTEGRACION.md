# 📘 Cuaderno Técnico de Integración de Sistemas (Semanas 10 a 16)
## Dossier de Observabilidad, Seguridad, Interoperabilidad, Arquitectura, Datos, Resiliencia e Integración Multi-Dominio

**Proyecto:** Booking Central Prototipo (Vuelos, Autos, Alojamientos, Atracciones, Pagos, Facturación y App Móvil Flutter)  
**Repositorio:** `plantilla inicial` (`feat/flutter-paridad-frontend` / `main`)  
**Entorno Productivo:** Microsoft Azure App Services (`https://booking-core-api.azurewebsites.net`) + Supabase + Web + Flutter APK  
**Nota de alcance:** Documento redactado sin modificar ninguna clase o archivo fuente del proyecto. Complementa a [CUADERNO_RDA2_22_PAGINAS.md](CUADERNO_RDA2_22_PAGINAS.md) (Semanas 7–11) extendiendo el formato **Concepto → Instrucción → Aplicación Real → Errores y Soluciones** hasta la **Semana 16**.

---

## 📑 Índice General

- [Semana 10 – Observabilidad y Trazas Distribuidas](#semana-10--observabilidad-y-trazas-distribuidas)
- [Semana 11 – Seguridad en Integraciones](#semana-11--seguridad-en-integraciones)
- [Semana 12 – Interoperabilidad y Estándares](#semana-12--interoperabilidad-y-estándares)
- [Semana 13 – ESB vs. Microservicios: Cuándo y Cómo](#semana-13--esb-vs-microservicios-cuándo-y-cómo)
- [Semana 14 – Integración de Datos y ETL/ELT](#semana-14--integración-de-datos-y-etlelt)
- [Semana 15 – Resiliencia, Tolerancia a Fallos y Patrones de Fiabilidad](#semana-15--resiliencia-tolerancia-a-fallos-y-patrones-de-fiabilidad)
- [Semana 16 – Proyecto Final: Integración Multi-Dominio](#semana-16--proyecto-final-integración-multi-dominio)

---

# Semana 10 – Observabilidad y Trazas Distribuidas

## 10.1 Logs, Métricas y Trazas

### Definición del concepto
* **Los tres pilares de la observabilidad:**
  1. **Logs:** registros discretos e inmutables (idealmente estructurados en JSON/JSONL) de eventos puntuales con timestamp y contexto.
  2. **Métricas:** series temporales agregadas numéricamente (contadores, gauges, histogramas) ideales para alertas de latencia y tasa de error.
  3. **Trazas distribuidas (Traces):** seguimiento causal de una petición de extremo a extremo a través de múltiples servicios, compuesto por *spans* conectados por un `trace_id`.
* **Monitoreo vs. observabilidad:** el monitoreo responde *"¿está caído o lento según umbrales predefinidos?"* (síntomas conocidos); la observabilidad permite deducir *"¿por qué está fallando ahora?"* mediante correlación arbitraria de trazas, logs y métricas ante fallos desconocidos.
* **Costo de no tener observabilidad:** aumento del MTTR (Mean Time To Recovery), fallos silenciosos entre microservicios externos, cobros duplicados o sin registro ante timeouts y pérdida de confianza del usuario.
* **Sampling (`head-based` vs. `tail-based`):**
  * *Head-based:* decide al inicio de la petición si se graba la traza (ej. 10% o `OTEL_TRACES_SAMPLER_ARG=1`). Barato, pero puede descartar errores raros.
  * *Tail-based:* espera a que la traza termine para conservar el 100% de errores o peticiones lentas y muestrear solo las exitosas rápidas.

### Instrucción dada para incorporarlo al proyecto
> *"Implementa los 3 pilares de observabilidad sin saturar Azure: logs estructurados JSONL diarios en disco con redacción de secretos/tarjetas, métricas de salud y latencia por conector/vertical, y trazas activables bajo demanda para no penalizar el tier Basic B1."* *(Basado en `docs/RDA2/opencode/implementacion/prompts/I03-logs-jsonl.md` y `I08-trazas-dashboard.md`)*.

### Cómo se aplicó al proyecto
* **Logs estructurados JSONL:** `WinstonPhysicalLoggerService` (`src/core/logger/winston-logger.service.ts`) y `StructuredHttpRequestMiddleware` escriben logs diarios en `logs/<servicio>/YYYY-MM-DD.jsonl` con `correlation_id`, `trace_id`, `span_id`, `node_id`, `duration_ms` y método HTTP.
* **Métricas y salud:** `ObservabilidadService` (`src/modules/observabilidad/observabilidad.service.ts`), `vuelos-observabilidad.ts` y `vuelos-slo.ts` calculan latencias, tasa de error y estado LED (`🟢`, `🟡`, `🔴`).
* **Trazas + Sampling controlado:** `src/tracing.ts` configura `OTEL_TRACES_SAMPLER_ARG=1` en desarrollo/aula y apaga el exportador por defecto en producción (`OTEL_ENABLED=true` bajo demanda).

```mermaid
flowchart LR
    REQ["Request HTTP / Flutter / Web"] --> MW["StructuredHttpRequestMiddleware"]
    MW --> LOG["Logs JSONL (logs/service/YYYY-MM-DD.jsonl)"]
    MW --> TRACE["TraceContextService + OpenTelemetry"]
    MW --> MET["Métricas SLI/SLO (vuelos-slo.ts)"]
    LOG --> OBS["ObservabilidadService (Correlación + Grafo Saga)"]
    TRACE --> OBS
    MET --> OBS
```

### Errores encontrados y cómo se solucionaron
* **Error 1 — Errores 500 mudos de TypeORM:** excepciones no-HTTP (`QueryFailedError`) devolvían `"Error interno del servidor"` sin dejar rastro en consola ni en archivo.
  * *Solución:* en `Rfc7807ExceptionFilter` (`src/core/filters/rfc7807-exception.filter.ts`), los códigos `>= 500` registran el `stack` completo con `Logger.error`, mientras los `4xx` quedan en `debug` para no saturar los logs.
* **Error 2 — Lectura bloqueante de logs gigantes:** leer archivos `.jsonl` históricos completos colgaba la API de monitoreo.
  * *Solución:* `buscarLogsFisicosPorCorrelationId()` acota la lectura a los últimos **7 días**, omite archivos **> 5 MB** y corta al alcanzar el límite (`limit = 50`).

---

## 10.2 OpenTelemetry

### Definición del concepto
* **Componentes y anatomía de un trace:** OpenTelemetry (OTel) provee API, SDK (`NodeSDK`), exportadores (`OTLPTraceExporter`) e instrumentaciones automáticas. Un *Trace* (`trace_id` de 128 bits) es un árbol acíclico dirigido de *Spans* (`span_id` de 64 bits + `parent_span_id`, nombre, inicio/fin, atributos y estado).
* **Propagación de contexto:** estándar W3C Trace Context usando la cabecera HTTP `traceparent: 00-<trace_id>-<span_id>-<flags>` (y `correlationid` / `traceparent` en CloudEvents).
* **Tipos de span (`SpanKind`) y convenciones semánticas:** `SERVER` (entrada HTTP), `CLIENT` (llamada saliente Axios/BD), `PRODUCER` (publicación RabbitMQ/Kafka), `CONSUMER` (recepción de mensaje) e `INTERNAL` (pasos locales). Convenciones semánticas estándar: `http.method`, `http.status_code`, `net.peer.name`.
* **Instrumentación en NestJS (`tracing.ts`) e instrumentación manual:** en Node.js el SDK debe cargarse antes de importar módulos de red (`http`/`https`) para aplicar *monkey-patching* a tiempo; la instrumentación manual propaga o crea spans en límites asíncronos o ACLs.

### Instrucción dada para incorporarlo al proyecto
> *"Configura OpenTelemetry en NestJS en `src/tracing.ts` exportando vía OTLP HTTP hacia Jaeger, pero asegúrate de que venga apagado por defecto en Azure para no romper el arranque si no hay colector, y propaga automáticamente `traceparent` y `X-Correlation-Id` en Axios y CloudEvents."*

### Cómo se aplicó al proyecto
* En `src/main.ts` (línea 2), `import './tracing';` es la **primera importación** antes que `NestFactory`, `express` o `axios`.
* `src/tracing.ts` carga `.env`, evalúa `OTEL_ENABLED === 'true'`, inicializa `NodeSDK` con `OTLPTraceExporter` (`/v1/traces`) y `HttpInstrumentation`, y envuelve todo en `try/catch` para degradar elegantemente sin tumbar la API.
* `TraceContextService` (`src/core/tracing/trace-context.service.ts`) usa `AsyncLocalStorage<TraceContext>` para mantener vivo el contexto en código asíncrono, inyecta automáticamente `X-Correlation-Id`, `traceparent` y `node_id` mediante `instrumentAxios(...)` en adaptadores como `AutosCircuitBreakerAdapter`, y los adjunta en `createCloudEvent(...)`.

### Errores encontrados y cómo se solucionaron
* **Error 1 — Instrumentación HTTP ciega:** al importar `tracing.ts` después de NestJS/Axios, las peticiones salientes hacia los socios no generaban spans hijos.
  * *Solución:* mover `import './tracing'` a la primera línea de `src/main.ts` y registrar `dotenv.config()` dentro del propio `tracing.ts`.
* **Error 2 — `traceparent` malformado o todo ceros (`0000...`):** cabeceras entrantes corruptas rompían la correlación.
  * *Solución:* validación con regex `TRACEPARENT_V00` en `TraceContextService.createContext()`, rechazando IDs compuestos solo de ceros y generando un `trace_id` nuevo de 16 bytes seguros.

---

## 10.3 Jaeger + ELK + Grafana

### Definición del concepto
* **Jaeger (trazas):** backend y UI especializada en almacenar y graficar cascadas de tiempos (`waterfall`) por `trace_id`.
* **ELK/EFK (logs):** Elasticsearch/OpenSearch + Logstash/Fluentd + Kibana para indexación y búsqueda full-text sobre logs JSON.
* **Prometheus + Grafana (métricas):** Prometheus recolecta métricas (*pull* `/metrics`) y Grafana unifica dashboards de latencia, CPU, errores y trazas mediante *exemplars*.
* **Cómo se combinan:** Grafana detecta un pico de latencia p95 ➔ enlaza a Jaeger por `trace_id` ➔ con `correlation_id` se filtran los logs JSON detallados en Kibana o disco.
* **Autoalojado vs. SaaS:** autoalojado (Docker/Kubernetes) da control total y cero costo de licencia por GB, pero exige mantener almacenamiento e índices; SaaS (Datadog, Grafana Cloud, Azure Monitor) reduce operación a cambio de cuotas por ingestión/egress.

### Instrucción dada para incorporarlo al proyecto
> *"Como nuestro entorno productivo corre en Azure App Service B1 y PostgreSQL en Supabase con presupuesto estudiantil limitado, integra exportación OTLP compatible con Jaeger y construye un panel propio de observabilidad y trazas dentro de Booking Central."*

### Cómo se aplicó al proyecto
* `src/tracing.ts` apunta por defecto a `http://localhost:4318/v1/traces` (compatible directamente con **Jaeger all-in-one** en local vía OTLP HTTP).
* En lugar de levantar un cluster pesado de ELK/Grafana en Azure B1, el proyecto implementa su propio **Motor de Observabilidad Ligero**: `WinstonPhysicalLoggerService` (formato JSONL compatible con ingestión Logstash/Filebeat), `ObservabilidadService` (reconstrucción de grafos de nodos/aristas para el panel Admin) y `MonitoreoVuelos` en `frontend/` (visualización tipo diagrama de Gantt y métricas en vivo).

### Errores encontrados y cómo se solucionaron
* **Error 1 — Cuota y costos en nube estudiantil (`exceed_egress_quota` / límite de $100 en Azure):** usar servicios SaaS pesados o mantener réplicas/contenedores de monitoreo adicionales agotaba recursos (como le ocurrió al proyecto viejo de Supabase y a la suscripción de socios).
  * *Solución:* arquitectura **híbrida y opcional**: logs JSONL rotados localmente, panel de trazas embebido en Booking Central y `OTEL_ENABLED=false` por defecto en Azure, activándose solo con Jaeger en pruebas locales/demo.

---

## 10.4 KPIs de Integración: Latencia, Throughput, SLOs, SLIs

### Definición del concepto
* **Latencia y throughput:** la latencia mide el tiempo de respuesta (se evalúa en percentiles **p50, p95, p99**, no en promedios engañosos); el *throughput* mide peticiones o mensajes procesados por segundo (RPS / TPS).
* **SLI, SLO y SLA:**
  * **SLI (Indicator):** métrica cuantitativa real (ej. `% de búsquedas < 3s`).
  * **SLO (Objective):** meta interna de confiabilidad (ej. `99.5%` en ventana de 7 días).
  * **SLA (Agreement):** contrato formal con consecuencias externas.
* **Error budget:** margen de fallo tolerable = `1 - SLO` (para 99.5%, el presupuesto de error es `0.5%`).
* **Alertas por burn rate:** velocidad a la que se consume el *error budget* (`tasa_fallos_observada / tasa_fallos_permitida`). Un *burn rate* de `14.4x` indica consumo acelerado crítico.
* **Apdex:** índice de satisfacción de usuario `0..1`: `(Satisfied + 0.5 * Tolerating) / Total`.
* **SLOs reales en la industria:** pasarelas de pago (~99.99% disponibilidad), buscadores de inventario (~99.5%–99.9%, p95 < 2–3s).

### Instrucción dada para incorporarlo al proyecto
> *"Define SLIs, SLOs, cálculo de Error Budget y Burn Rate por ventanas (1h, 6h, 24h, 7d) en el módulo integrador de vuelos para detectar aerolíneas degradadas antes de que afecten al usuario."* *(Basado en `src/modules/vuelos/socios/vuelos-slo.ts`)*.

### Cómo se aplicó al proyecto
En `src/modules/vuelos/socios/vuelos-slo.ts` están implementados 4 SLOs reales evaluados en ventana móvil de **7 días** (`VENTANA_SLO_DIAS = 7`, `UMBRAL_BUSQUEDA_MS = 3000`):

| ID del SLO | Métrica (SLI) | Meta (SLO) | Presupuesto de Error (`1 - SLO`) | Regla de Severidad |
| :--- | :--- | :---: | :---: | :--- |
| `busqueda_disponible` | Búsquedas con respuesta | **99.5 %** | 0.5 % | `burnRate()` en `h1`, `h6`, `h24` |
| `busqueda_rapida` | Búsquedas `< 3000 ms` | **95.0 %** | 5.0 % | Alerta si consumo/burn rate alto |
| `compra_exitosa` | Cobros emitidos por aerolínea | **95.0 %** | 5.0 % | Crítico si cae bajo umbral |
| `reembolso_total` | Fallos post-cobro reembolsados | **100 %** | **0 % (Tolerancia cero)** | Un solo fallo = `critico` inmediato |

```mermaid
xychart-beta
    title "Presupuesto de Error Permitido por SLO (Ventana 7 dias)"
    x-axis ["busqueda_disponible (99.5%)", "busqueda_rapida (95%)", "compra_exitosa (95%)", "reembolso_total (100%)"]
    y-axis "Error Budget (%)" 0 --> 6
    bar [0.5, 5.0, 5.0, 0.0]
```

### Errores encontrados y cómo se solucionaron
* **Error 1 — Falsas alarmas con bajo tráfico:** con solo 1 o 2 peticiones de prueba y 1 timeout, el cumplimiento caía a `50%` disparando alerta crítica falsa.
  * *Solución:* introducir `MINIMO_EVENTOS = 5` (`estado = 'sin_datos'` si hay < 5 eventos), con excepción explícita para `reembolso_total` (`objetivo >= 1`), donde un único fallo de dinero no devuelto sí marca `critico` de inmediato.

---

## 10.5 Correlación de Trazas y Debugging Distribuido

### Definición del concepto
* **El `trace_id` / `correlation_id` como hilo conductor:** identificador propagado en cabeceras HTTP, eventos de cola y logs que permite unir todas las piezas de una misma transacción distribuida.
* **Encontrar el cuello de botella:** descomponer la latencia total en spans individuales para identificar exactamente qué socio externo o consulta SQL consumió el tiempo.
* **Fallos en cascada:** efecto dominó donde la lentitud de un nodo externo agota los *threads/sockets* del Gateway, bloqueando a todas las demás verticales.
* **Aplicación a la Saga y reconstrucción de un incidente:** reconstrucción cronológica de pasos directos y pasos compensatorios (LIFO) en fallos parciales.

### Instrucción dada para incorporarlo al proyecto
> *"Construye un endpoint de observabilidad que reciba un `correlation_id`, consulte la bitácora de la Saga (`SagaTransaccion` / `SagaPasoJournal`) junto a los logs `.jsonl`, y reconstruya el grafo de ejecución con tiempos y compensaciones."*

### Cómo se aplicó al proyecto
* `ObservabilidadService` (`src/modules/observabilidad/observabilidad.service.ts`) une los journals de `SagaOrchestratorService` con los registros de disco filtrados por `correlation_id`, generando un `TraceGraphResponse` con `nodes` (`SUCCESS`, `ERROR`, `COMPENSATED`), `edges` (`REST`, `GRPC`, `RABBITMQ_AMQP`, `KAFKA_STREAMING`) y `duration_ms`.
* `main.ts` garantiza que toda petición entrante sin `X-Correlation-Id` reciba uno autogenerado y lo devuelva al cliente en la cabecera de respuesta.

```mermaid
sequenceDiagram
    autonumber
    participant App as Flutter / Web (X-Correlation-Id)
    participant GW as Booking Gateway (ESB)
    participant Pago as PagosService
    participant Socio as Socio Externo (Azure/Render)
    participant Obs as ObservabilidadService

    App->>GW: POST /reservas (X-Correlation-Id: corr-123)
    GW->>Pago: Cobrar tarjeta (corr-123, traceparent)
    Pago-->>GW: OK (200ms)
    GW->>Socio: POST reserva ACL (Timeout 5000ms, corr-123)
    Socio--xGW: Timeout / 503 (5000ms)
    Note over GW,Pago: Compensacion LIFO automatica
    GW->>Pago: Reembolsar 100% (corr-123)
    GW-->>App: 502/504 + correlation_id: corr-123
    App->>Obs: Consulta por corr-123 -> Grafo + Gantt de incidente
```

### Errores encontrados y cómo se solucionaron
* **Error 1 — Desconexión entre reservas de socios externos y estado local en Flutter (`confirmado` vs `confirmado_asistido` / `cancelada`):** durante el sondeo periódico en `booking_flutter`, peticiones lentas en vuelo sobrescribían el estado recién cancelado (*rebote de estado*) y ocultaban reservas previas.
  * *Solución:* propagación de `correlation_id` para diagnosticar latencia por nodo, y control de versión/época + actualización reactiva *in-place* sin reemplazar la lista completa con respuestas incompletas o atrasadas.

---

# Semana 11 – Seguridad en Integraciones

## 11.1 OAuth2, JWT, mTLS y Scopes

### Definición del concepto
* **Autenticación sin perímetro:** en arquitecturas distribuidas y móviles no existe red interna confiable; cada petición debe portar identidad verificable criptográficamente.
* **OAuth2 y grant types:** *Authorization Code + PKCE* (móviles/SPAs), *Client Credentials* (máquina-a-máquina entre microservicios), *Refresh Token*.
* **Anatomía de un JWT:** tres segmentos Base64URL (`Header.Payload.Signature`). **Nota crítica:** el Payload no está cifrado, solo firmado; cualquiera puede decodificarlo en Base64.
* **HMAC (`HS256`) vs. RSA/ECDSA (`RS256`/`ES256`):** HMAC usa clave simétrica compartida (firma y verificación con el mismo secreto); RSA/ECDSA usa par asimétrico (el IdP firma con llave privada y los microservicios verifican con llave pública/JWKS).
* **Scopes y mTLS:** los *scopes* delimitan permisos granulares (`read:catalogo`, `write:reservas`); **mTLS** autentica mutuamente cliente y servidor mediante certificados X.509 en capa TLS (ideal B2B/service-to-service).

### Instrucción dada para incorporarlo al proyecto
> *"Implementa validación real de tokens JWT de Supabase en `SupabaseAuthGuard` sin confiar jamás en payloads Base64 sin firma, agrega caché segura de tokens válidos y protege los webhooks entrantes con firma criptográfica HMAC-SHA256."*

### Cómo se aplicó al proyecto
* **JWT vía IdP (Supabase Auth):** `SupabaseAuthGuard` (`src/core/guards/supabase-auth.guard.ts`) extrae el token `Bearer` y lo verifica contra `this.supabase.auth.getUser(token)` (con caché temporal en `supabase-token-cache.ts`), impidiendo tokens falsificados en Base64.
* **HMAC-SHA256 en Webhooks B2B:** `WebhooksService` (`src/modules/webhooks/webhooks.service.ts`) verifica la cabecera `x-webhook-signature` usando `createHmac` y comparación en tiempo constante `timingSafeEqual` sobre el `rawBody` capturado en `main.ts`.
* **API Keys por nodo:** cada conector socio (ej. `AutosCircuitBreakerAdapter`) envía `X-API-Key` propia por socio almacenada en variables de entorno o en `schema_proveedores.config_proveedor`.

### Errores encontrados y cómo se solucionaron
* **Error 1 — Falso 401 masivo en backend por mismatch de variables de Supabase:** `SupabaseAuthGuard` solo buscaba `VITE_SUPABASE_URL` y `SUPABASE_KEY`, mientras el `.env` del backend usaba `SUPABASE_URL` y `SUPABASE_PUBLISHABLE_KEY`, cayendo en `'https://placeholder.supabase.co'` y rechazando todas las rutas protegidas.
  * *Solución:* aceptar las tres convenciones (`VITE_*`, `SUPABASE_URL`, `SUPABASE_PUBLISHABLE_KEY` / `SUPABASE_KEY`) en orden de prioridad.
* **Error 2 — Firma HMAC inválida tras parseo JSON:** validar HMAC sobre `JSON.stringify(req.body)` fallaba por espacios o reordenamiento de llaves respecto al payload original del socio.
  * *Solución:* usar el hook `verify` de `app.useBodyParser('json', ...)` en `src/main.ts` para guardar `request.rawBody = Buffer.from(buffer)` únicamente en `/api/v2/webhooks`.
* **Error 3 — Login débil en Flutter:** la primera versión de `login_screen.dart` aceptaba contraseñas incorrectas en ciertos flujos locales; se corrigió en el commit `c9a6fd3` validando estrictamente contra Supabase Auth.

---

## 11.2 Autorización Basada en Roles (RBAC / ABAC)

### Definición del concepto
* **Autenticación vs. autorización:** Autenticación (401) responde *"¿quién eres?"*; Autorización (403) responde *"¿qué tienes permitido hacer?"*.
* **RBAC vs. ABAC:** RBAC asigna permisos a roles estáticos (`ADMIN`, `USER`, `OPERADOR`); ABAC evalúa atributos dinámicos (propietario del recurso, IP, horario, vertical, estado de reserva).
* **Guards y decoradores en NestJS:** metadata declarativa (`@SetMetadata` / `@Roles(...)`) leída en tiempo de ejecución vía `Reflector` dentro de un `CanActivate`.
* **Principio de menor privilegio:** cada usuario y cada app cliente recibe solo el acceso mínimo necesario (ej. el cliente móvil nunca accede a rutas administrativas).

### Instrucción dada para incorporarlo al proyecto
> *"Aplica RBAC estricto en los endpoints de administración, monitoreo, entregas de webhooks y gestión de flota mediante `@Roles(...)` y `RolesGuard`, asegurando también que las aplicaciones móviles nunca expongan ni consuman la consola administrativa."*

### Cómo se aplicó al proyecto
* **RBAC NestJS:** decorador `@Roles('ADMIN')` (`src/core/decorators/roles.decorator.ts`) combinado con `@UseGuards(SupabaseAuthGuard, RolesGuard)` (ej. en `WebhooksController.listDeliveries`). `RolesGuard` (`src/core/guards/roles.guard.ts`) normaliza roles desde `app_metadata.role` y valida contra `administradores.ts`, devolviendo `403 Forbidden` explícito si no coincide.
* **ABAC aplicado:** validación de propiedad en recursos (ej. `PaymentReferenceAccessGuard`, `Mis Reservas` filtradas al usuario autenticado, ventana de 24h/48h antes de cancelar).
* **Separación móvil/web:** tanto `booking_flutter` (y las guías RDA3 en `RDA3/Indicaciones/`) prohíben exponer paneles de administración en el APK final.

### Errores encontrados y cómo se solucionaron
* **Error 1 — Bypass de headers de evaluación en producción:** existían cabeceras técnicas (`x-admin-key`, `x-role`) para pruebas de cátedra; si quedaban abiertas en Azure cualquiera podía suplantar `ADMIN`.
  * *Solución:* en `SupabaseAuthGuard.allowEvaluationHeaders()`, solo se permiten si `NODE_ENV !== 'production'`, `SECURITY_ALLOW_TEST_AUTH === 'true'` y la IP origen es loopback (`127.0.0.1` / `::1`).
* **Error 2 — Fuga de reservas ajenas en móvil:** en las primeras pruebas móviles de "Mis Reservas" llegaban reservas de otros clientes del nodo.
  * *Solución:* filtrar por identidad/correo del usuario autenticado (commit `cc2ad51`) y reforzar reglas en los guards.

---

## 11.3 WAF y Zero Trust API Security

### Definición del concepto
* **Web Application Firewall (WAF):** defensa en el borde HTTP que filtra SQLi, XSS, bots maliciosos, payloads sobredimensionados y ráfagas antes de alcanzar la aplicación.
* **Del modelo perimetral a Zero Trust:** el modelo tradicional confiaba ciegamente en todo tráfico dentro de la VPC/red local; **Zero Trust** exige *"nunca confiar, siempre verificar"*: cada llamada (interna, webhook o móvil) se autentica, valida y limita por tasa.
* **WAF vs. validación en el código:** el WAF bloquea ataques genéricos en la frontera, pero **no conoce las reglas de negocio** (ej. edad mínima de conductor 18 años, máximo 30 boletos, formato de cédula ecuatoriana). Ambos son complementarios (defensa en profundidad).

### Instrucción dada para incorporarlo al proyecto
> *"Implementa defensa en profundidad: límites de tamaño de body, rate limiting por IP/vertical, sanitización contra XSS/HTML en DTOs, y validación estricta de entradas en backend y cliente."* *(Basado en `Pendientes/VULNERABILIDADES_ATRACCIONES_UX.md` y `src/main.ts`)*.

### Cómo se aplicó al proyecto
* **Control en borde de aplicación (NestJS):** `LIMITE_CUERPO = '5mb'` en `main.ts` (y 1 MB máximo para webhooks en `WebhooksService`), más `WebhooksRateLimitGuard`, `ChatbotRateLimitGuard`, `TelemetryRateLimitGuard` y `GqlThrottlerGuard` basados en `InMemoryRateLimitService` con cabecera `Retry-After` y `429 Too Many Requests`.
* **Validación en código:** `ValidationPipe` global, `AjvValidationPipe`, `@MaxLength(250)` y filtros anti-HTML/script en requerimientos especiales (`AtraccionDetail` / `ReservationDto`).

### Errores encontrados y cómo se solucionaron
* **Error 1 — `ValidationPipe` opacado por el límite por defecto de `body-parser` (100 KB):** facturas Base64 o payloads grandes morían con un `413` genérico antes de llegar al DTO.
  * *Solución:* configurar `bodyParser: false` en `NestFactory.create` y montar `app.useBodyParser('json', { limit: '5mb' })` en `src/main.ts` para que `@MaxLength` emita un `400` claro con RFC 7807.
* **Error 2 — Campos de búsqueda sin límite ni sanitización:** permitían cadenas infinitas o caracteres inválidos en buscadores web.
  * *Solución:* `maxLength={60}` en frontend y reglas de validación en DTOs documentadas en `VULNERABILIDADES_ATRACCIONES_UX.md`.

---

## 11.4 Cifrado TLS y Prácticas Criptográficas

### Definición del concepto
* **TLS, cadena de confianza y certificados autofirmados:** TLS cifra la comunicación en tránsito (HTTPS / AMQPS / gRPCS) autenticando al servidor mediante certificados firmados por una Autoridad Certificadora (CA). Certificados autofirmados solo deben usarse en desarrollo local, nunca aceptando `rejectUnauthorized: false` en producción.
* **Cifrado vs. hashing:**
  * *Cifrado (AES, RSA):* reversible con llave; protege datos que deben recuperarse (secretos en bóveda, tokens).
  * *Hashing (bcrypt, Argon2, SHA-256):* unidireccional; `bcrypt`/`Argon2` (con salt y costo adaptativo) se usan para contraseñas; `SHA-256` (con HMAC) para integridad/firmas rápidas.
* **Buenas prácticas criptográficas y rotación de claves:** nunca quemar secretos en Git (`.env` en `.gitignore`), comparación en tiempo constante (`timingSafeEqual`) para evitar *timing attacks*, rotación periódica de API keys y webhook secrets, nunca incluir `service_role` en apps móviles (APK decompilable).

### Instrucción dada para incorporarlo al proyecto
> *"Garantiza HTTPS obligatorio en producción Azure y clientes Android Release, compara firmas HMAC con `timingSafeEqual`, migra credenciales de usuarios conservando hashes `bcrypt`, y prohíbe secretos privados en clientes web/móvil."*

### Cómo se aplicó al proyecto
* **Tránsito cifrado:** todas las comunicaciones productivas hacia Booking Central (`https://booking-core-api.azurewebsites.net`), Supabase y nodos socios en Azure/Render usan **HTTPS/TLS** (con advertencia explícita en las guías RDA3 de que Android Release bloquea `http://` por *cleartext traffic*).
* **Hashing y comparación segura:** migración de usuarios en Supabase preservando `$2a$10$...` (`bcrypt`) en `auth.users`; verificación de webhooks con `crypto.timingSafeEqual` en `WebhooksService` (exigiendo longitud mínima `secret.length >= 16`).
* **Aislamiento de secretos:** `.env` ignorado en `.gitignore`; variables productivas inyectadas en Azure/Render; guías RDA3 §5.2 prohíben expresamente `service_role` en Flutter/RN/MAUI.

### Errores encontrados y cómo se solucionaron
* **Error 1 — Falla de login al migrar proyecto Supabase (`exceed_egress_quota`):** al cambiar al nuevo proyecto Supabase (`icpxceybcqkmkjuahkam`), la base `auth.users` estaba vacía y los usuarios recibían `"Correo o contraseña inválidos"`.
  * *Solución:* exportar vía SQL los registros `auth.users` + `auth.identities` conservando intactos sus hashes `bcrypt` originales sin conocer ni restablecer las contraseñas en texto plano.
* **Error 2 — APK en release incapaz de conectarse en Android:** falta de permiso `INTERNET` o intento de llamadas HTTP sin TLS.
  * *Solución:* documentado en las guías RDA3 la obligación de declarar `android.permission.INTERNET` y usar exclusivamente URLs `https://`.

---

## 11.5 Seguridad en Colas, Mensajería y Auditoría de Eventos

### Definición del concepto
* **Proteger el broker (TLS y credenciales):** conexiones hacia RabbitMQ (`amqps://`) y Apache Kafka (SASL/SCRAM + TLS) autenticadas por credenciales dedicadas con rotación, nunca con usuarios por defecto (`guest/guest`) expuestos a internet.
* **Control de acceso a colas y tópicos:** ACLs por servicio (un productor solo escribe en su exchange/tópico autorizado; cada consumidor solo lee sus colas).
* **Auditoría con logs estructurados y `correlation_id`:** cada evento publicado/consumido debe registrar quién lo originó, `event_id`, `correlation_id` y resultado, **redactando datos sensibles (PII/tarjetas/tokens)**.

### Instrucción dada para incorporarlo al proyecto
> *"Asegura el Event Bus dual (RabbitMQ + Kafka), garantiza que los logs de auditoría nunca escriban tokens Bearer ni números de tarjeta en disco, y persiste `correlation_id` en toda entrega de eventos."*

### Cómo se aplicó al proyecto
* **Redacción automática de secretos en auditoría:** `WinstonPhysicalLoggerService` (`src/core/logger/winston-logger.service.ts`) aplica `redact(payload)` sobre cualquier campo que coincida con `/authorization|access.?token|password|secret|api.?key|card.?number|cvv.../i` y enmascara números de tarjeta (`CARD_NUMBER`) y `Bearer ...` antes de escribir en `.jsonl`.
* **Trazabilidad en eventos:** `TraceContextService.createCloudEvent()` genera `CloudEvent v1.0` con `id` UUID, `correlationid`, `traceparent` y `node_id`; `KafkaRabbitBridgeService` registra evento `DUAL_EVENT_BUS_BRIDGED` en la bitácora de auditoría.
* **Validación e idempotencia:** `WebhooksService` valida firma HMAC, `Content-Type: application/cloudevents+json`, DTO estricto y registra `WebhookEntrega` en BD antes de encolar en RabbitMQ.

### Errores encontrados y cómo se solucionaron
* **Error 1 — Exposición accidental de tarjetas o tokens en logs de error HTTP:** al volcar el cuerpo de peticiones fallidas en auditoría quedaban tokens o datos de pago expuestos.
  * *Solución:* regex sanitizador centralizado en `winston-logger.service.ts` aplicado sistemáticamente en `logAudit()` y `logIntegration()`.

---

## 11.6 OWASP API Security Top 10 Aplicado al Curso

### Definición del concepto
Estándar de referencia para identificar y mitigar los 10 riesgos más críticos específicos de APIs REST/GraphQL/gRPC (BOLA, Broken Authentication, BOPLA, Unrestricted Resource Consumption, BFLA, SSRF, Misconfiguration, etc.).

### Instrucción dada para incorporarlo al proyecto
> *"Audita los endpoints de Booking Central frente al OWASP API Security Top 10 y documenta qué mecanismo concreto del código mitiga cada riesgo."*

### Cómo se aplicó al proyecto

| Código OWASP | Riesgo | Mitigación Concreta en Booking Central |
| :--- | :--- | :--- |
| **API1 — BOLA** | Acceso a reservas/facturas de otro usuario cambiando el ID | `PaymentReferenceAccessGuard`, filtrado de "Mis Reservas" por usuario autenticado |
| **API2 — Broken Auth** | Tokens JWT falsificados o bypass de login | `SupabaseAuthGuard` valida firma/sesión directamente contra Supabase (no Base64 local) |
| **API3 — BOPLA** | Inyección de campos extra (`role: admin`, precio alterado) | `ValidationPipe({ whitelist: true, forbidNonWhitelisted: true })` y DTOs estrictos |
| **API4 — Resource Consumption** | DoS por payloads gigantes o ráfagas de requests | Límite JSON 5 MB (1 MB webhooks), `InMemoryRateLimitService` (429 + `Retry-After`), `@Max(30)` boletos |
| **API5 — BFLA** | Usuario normal invocando rutas de administrador | `@Roles('ADMIN')` + `RolesGuard` en consola admin, monitoreo y entregas de webhooks |
| **API6 — Sensitive Business Flows** | Compras duplicadas o sobreventa por doble clic | `IdempotencyKeyGuard` (UUIDv4 obligatorio) + locks de aforo y cooldown 2h |
| **API7 — SSRF** | Gateway redirigiendo hacia IPs internas arbitrarias | Lista controlada de nodos socios en `config_proveedor` y `SOCIOS_PANEL`, solo ADMIN registra nodos |
| **API8 — Security Misconfiguration** | CORS `*` con credenciales o headers de test en prod | CORS con regex explícita de dominios permitidos; `SECURITY_ALLOW_TEST_AUTH` bloqueado en `production` |
| **API9 — Improper Inventory** | Endpoints fantasma o contratos desfasados | Swagger/OpenAPI v1/v2/v3 versionado (`VersioningType.URI`) y contratos YAML versionados |
| **API10 — Unsafe Consumption of APIs** | Confiar ciegamente en respuestas de socios externos | Adaptadores ACL con Timeout 5s, Circuit Breaker, `json_parse.dart` tolerante y sanitización |

### Errores encontrados y cómo se solucionaron
* **Error 1 — Uso de CORS comodín `*` con `withCredentials: true`:** los navegadores rechazaban las peticiones autenticadas.
  * *Solución:* en `src/main.ts`, lista explícita de orígenes (`localhost`, `127.0.0.1`, `*.vercel.app`, `*.onrender.com`, `*.azurewebsites.net`) y declaración explícita de cabeceras preflight como `X-Device-Fingerprint` e `Idempotency-Key`.

---

# Semana 12 – Interoperabilidad y Estándares

## 12.1 Diseño de Interoperabilidad Técnica, Sintáctica y Semántica

### Definición del concepto
1. **Interoperabilidad técnica (transporte/conectividad):** capacidad de intercambiar bits de forma confiable (HTTP/1.1 & HTTP/2, REST/JSON, gRPC/Protobuf, AMQP, Webhooks HTTPS).
2. **Interoperabilidad sintáctica (estructura y formato):** acuerdo en el esquema y codificación de mensajes (OpenAPI v3, Protobuf `.proto`, CloudEvents `1.0`, RFC 7807 `ProblemDetails`, fechas ISO-8601).
3. **Interoperabilidad semántica (significado inequívoco):** que dos sistemas entiendan exactamente lo mismo por un campo o estado (ej. qué significa `"CONFIRMED_ATTENDED"`, moneda USD, unidades de tiempo, estados de flota de autos).

### Instrucción dada para incorporarlo al proyecto
> *"Integra a Booking Central con múltiples equipos socios independientes (Atracciones, Autos, Alojamientos, Vuelos) mediante contratos estándar (OpenAPI v3, Protobuf, CloudEvents, RFC 7807) y capas Anti-Corrupción (ACL) sin obligar a los socios a reescribir sus bases de datos internas."*

### Cómo se aplicó al proyecto
* **Técnica:** REST sobre HTTPS (catálogo/reservas), gRPC sobre HTTP/2 puerto `50051` (`src/proto/inventory.proto`), RabbitMQ/Kafka para eventos y Webhooks inbound (`POST /api/v2/webhooks/:vertical`).
* **Sintáctica:** adopción de **CloudEvents 1.0** (`specversion`, `id`, `source`, `type`, `time`, `datacontenttype`), errores **RFC 7807** (`type`, `title`, `status`, `detail`, `code`, `invalidParams` en `Rfc7807ExceptionFilter`), y teléfonos en formato **E.164**.
* **Semántica:** capa **Anti-Corruption Layer (ACL)** (`AutosCircuitBreakerAdapter`, adaptadores de atracciones, alojamientos y vuelos) que traduce los estados propios de cada grupo (ej. `RESERVADA`, `AGOTADO`, `EN_LIMPIEZA`) al modelo canónico de Booking Central.

```mermaid
flowchart LR
    P1["Socio A: Autos (auto_id, precio_diario)"] --> ACL["Anti-Corruption Layer (ACL) + json_parse.dart"]
    P2["Socio B: Atracciones (vehicle_id/_id, time_slots)"] --> ACL
    P3["Socio C: Vuelos (offer_id, PNR, CloudEvents)"] --> ACL
    ACL --> CAN["Modelo Canonico Booking Central (UUID, ISO-8601, USD, RFC 7807)"]
```

### Errores encontrados y cómo se solucionaron
* **Error 1 — Colisión semántica de códigos PNR entre socios:** `RodadoEc` y `RutaLibre`/`AutoSpot` generaban prefijos `CARxxxxx` idénticos, causando que una cancelación se enrutara al socio equivocado.
  * *Solución:* en `AutosCircuitBreakerAdapter`, se removió la adivinanza por `pnrRegex` compartido y se implementó el mapa `socioPnrs` / `socioVehiculos` alimentado al consultar catálogo y crear la reserva.

---

## 12.2 Normalización de Intercambio de Datos

### Definición del concepto
Transformación determinista de payloads heterogéneos (tipos de datos inconsistentes, nombres de claves distintos, separadores decimales o formatos de fecha locales) hacia una representación unificada y predecible.

### Instrucción dada para incorporarlo al proyecto
> *"Los microservicios de los socios envían precios como número, string (`$1,250.50`) u objeto (`{total: 45}`), IDs como `id`, `_id`, `auto_id` o `vehicle_id`, y respuestas con o sin envoltorio `data`. Implementa normalización tolerante en backend y en Flutter sin romper nunca la pantalla."*

### Cómo se aplicó al proyecto
* **En Backend:** `ColumnNumericTransformer` (`src/common/transformers/column-numeric.transformer.ts`) para decimales PostgreSQL; normalización de UUIDs y teléfonos E.164 en los adaptadores ACL; `observabilidad.service.ts` mantiene compatibilidad dual inglés/español (`nodes`/`edges` y `nodos`/`aristas`).
* **En Flutter (`booking_flutter/lib/utils/json_parse.dart`):** funciones puras `parseDouble()`, `parseInt()`, `parseBool()` y normalizadores que nunca lanzan excepción ante mapas anidados, comas decimales (`"45,50"` vs `"1,250"`) o listas envueltas.
* **En Guías RDA3 (Sección 4.1):** código de referencia equivalente para Flutter (`json_utils.dart`), React Native (`normalizarServicioItem`) y .NET MAUI (`[JsonExtensionData]` + `JsonCampos`).

### Errores encontrados y cómo se solucionaron
* **Error 1 — Crash `TypeError` / `JsonException` al recibir IDs numéricos o precios en objeto:** un socio devolvía `"id": 7` o `"precio": {"total": 45}` y rompía los clientes tipados estáticamente.
  * *Solución:* eliminar casts directos (`as int`, `as Map`) y centralizar la normalización polimórfica en `json_parse.dart` (y documentar `[JsonExtensionData]` para C# MAUI).
* **Error 2 — `QueryFailedError: invalid input syntax for type uuid` en PostgreSQL:** cuando llegaban IDs o `Idempotency-Key` no-UUID, TypeORM fallaba con 500.
  * *Solución:* validación `isUuid` previa y normalización MD5 determinista a UUID en `atracciones.service.ts` con fallback por PNR (`V-05`).

---

## 12.3 Buenas Prácticas para Comunicación Entre Dominios Heterogéneos

### Definición del concepto
Conjunto de principios operativos que permiten evolucionar servicios independientes sin acoplamiento frágil: principio de tolerancia de Postel (*"sé conservador en lo que envías, liberal en lo que aceptas"*), versionado explícito, timeouts acotados, trazabilidad y contratos públicos.

### Instrucción dada para incorporarlo al proyecto
> *"Establece reglas claras para que los equipos socios evolucionen sus APIs o cambien de dominio en Azure sin requerir despliegues coordinados ni romper el cliente móvil."*

### Cómo se aplicó al proyecto
1. **Desacople de URLs en BD y Config:** `schema_proveedores.config_proveedor` almacena `base_url_rest` y `api_key` dinámicamente para poder actualizar nodos sin recompilar el núcleo.
2. **Versionado por URI en NestJS:** `VersioningType.URI` (`v1`, `v2`, `v3`) permitiendo coexistir webhooks `v2` con APIs `v1`/`v3`.
3. **Regla de Oro RDA3 (`RDA3/Indicaciones/`):** prohibición de cambiar contratos OpenAPI v3 ya aprobados en RDA2 cuando cada equipo crea su cliente móvil.

### Errores encontrados y cómo se solucionaron
* **Error 1 — Caída de nodo de Dilan por fin de créditos en Azure:** el nodo de atracciones cambió de dominio (`https://descubre-gateway.lemonrock-d96f5081.chilecentral.azurecontainerapps.io/api/v3`).
  * *Solución:* gracias a que el contrato OpenAPI, API Key y datos se mantuvieron idénticos (interoperabilidad preservada), solo fue necesario actualizar la URL en configuración y en el soporte de la app (`50d243f`), sin modificar la lógica de negocio.

---

# Semana 13 – ESB vs. Microservicios: Cuándo y Cómo

## 13.1 Justificación Técnica de la Arquitectura Adoptada

### Definición del concepto
* **ESB (Enterprise Service Bus):** arquitectura *hub-and-spoke* donde un bus central concentra enrutamiento, transformación de mensajes, orquestación y políticas hacia sistemas heterogéneos.
* **Microservicios (Smart Endpoints, Dumb Pipes):** servicios autónomos por dominio con base de datos propia que se comunican por protocolos ligeros (REST/gRPC) o eventos asíncronos.
* **Arquitectura Híbrida (Gateway + Orquestador Interno + Microservicios Autónomos):** combina un núcleo integrador con límites estrictos y servicios socios independientes.

### Instrucción dada para incorporarlo al proyecto
> *"Justifica técnicamente por qué Booking Central adopta un núcleo integrador NestJS con módulos desacoplados, ESB/Saga interno para transacciones multi-vertical y un Event Bus dual (RabbitMQ + Kafka) para conectar a los equipos socios."*

### Cómo se aplicó al proyecto
Booking Central actúa como **Plataforma Integradora B2B** sobre un ecosistema real de **4 equipos socios externos** (Atracciones, Autos, Alojamientos, Vuelos) más módulos internos (Pagos, Facturación, Finanzas, ESB). No se implementó un ESB propietario pesado (tipo MuleSoft/IBM IIB con lógica de negocio oculta en XML), sino un **API Gateway + Orquestador Saga ligero en NestJS** (`src/modules/esb/`) acompañado de **ACLs por vertical** y **Event Bus dual** (`RabbitMqEventBusService` para eventos transaccionales + `KafkaEventBusService` para telemetría y catálogo).

### Errores encontrados y cómo se solucionaron
* **Error 1 — Acoplamiento al intentar consumir directamente las bases de datos o Supabase de terceros:** en integraciones tempranas existía tentación de compartir tablas o credenciales de BD.
  * *Solución:* ADR-002 (`ADR-002-aislamiento-base-datos-por-microservicio.md`): aislamiento estricto de datos por microservicio y comunicación exclusiva vía APIs REST/gRPC/Webhooks.

---

## 13.2 Comparación Argumentada: Integración Centralizada vs. Distribuida

### Definición del concepto
* **Integración Centralizada (ESB / Orquestación):** un coordinador central conoce la secuencia de pasos y compensaciones (fácil de auditar y depurar, riesgo de convertirse en cuello de botella si acapara lógica ajena).
* **Integración Distribuida (Coreografía por Eventos):** cada microservicio reacciona autónomamente a eventos de dominio (alto desacoplamiento, pero difícil reconstruir transacciones complejas y ciclos infinitos).

### Instrucción dada para incorporarlo al proyecto
> *"Documenta en una matriz comparativa dónde usamos orquestación centralizada y dónde usamos coreografía distribuida dentro de Booking Central."*

### Cómo se aplicó al proyecto

| Dimensión | Orquestación Centralizada (Usada en Checkout Saga) | Coreografía Distribuida (Usada en Webhooks & Event Bus) |
| :--- | :--- | :--- |
| **Componente en repo** | `SagaOrchestratorService` (`src/modules/esb/interna/saga-orchestrator.service.ts`) | `WebhooksService` + `KafkaRabbitBridgeService` + `InventoryGrpcController` |
| **Flujo típico** | Checkout multi-vertical + Pago + Reembolso LIFO | Check-in en socio ➔ Webhook firmado ➔ RabbitMQ / Kafka ➔ Actualización de estado |
| **Ventaja en el proyecto** | Control estricto de dinero (`reembolso_total = 100%`) y bitácora única (`SagaPasoJournal`) | Los socios notifican cambios de stock o check-in sin bloquear el hilo principal |
| **Riesgo mitigado** | Timeouts de 5s (`executeWithTimeout`) y circuit breakers evitan bloqueos | Deduplicación idempotente (`EventConsumerIdempotencyService`, `WebhookEntrega`) |

```mermaid
flowchart TB
    subgraph Centralizada ["Orquestacion Centralizada (Checkout + Saga LIFO)"]
        SAGA["SagaOrchestratorService"] -->|1. Cobro| PAGOS["PagosService"]
        SAGA -->|2. Reserva| ACL["Adaptadores ACL (5s timeout)"]
        ACL -.->|Fallo: Compensacion LIFO| PAGOS
    end
    subgraph Distribuida ["Coreografia Distribuida (Eventos y Webhooks)"]
        SOCIO["Nodo Socio Externo"] -->|Webhook HMAC / gRPC| WH["WebhooksService / gRPC"]
        WH --> RMQ["RabbitMQ (Transaccional)"]
        WH --> KFK["Kafka (Telemetria y Catalogo)"]
    end
```

### Errores encontrados y cómo se solucionaron
* **Error 1 — Duplicidad de tráfico enviando órdenes y pagos también a Kafka:** en versiones iniciales `KafkaRabbitBridgeService` reenviaba eventos transaccionales (`ORDER`, `RESERVA`, `PAGO`) a Kafka innecesariamente.
  * *Solución:* alcance **I04** en `kafka-rabbit-bridge.service.ts` (líneas 34–45): RabbitMQ queda exclusivo para eventos transaccionales/Saga y Kafka solo recibe `CATALOGO_SYNC` y `TELEMETRY_EVENTS`.

---

## 13.3 Defensa de Decisiones de Diseño del Proyecto

### Definición del concepto
Capacidad de sustentar arquitectónicamente *por qué* se eligió una tecnología, patrón o protocolo frente a sus alternativas considerando costos, restricciones académicas/cloud y requisitos de confiabilidad (documentado mediante ADRs).

### Instrucción dada para incorporarlo al proyecto
> *"Consolida los argumentos técnicos para la defensa oral del proyecto (RDA2 y RDA3) basándote en los 7 ADRs y las decisiones reales de despliegue en Azure y Flutter."*

### Cómo se aplicó al proyecto
Los argumentos respaldados en `docs Paúl Rosero/architecture/ADR-001` a `ADR-007` y en la arquitectura RDA3 son:
1. **Híbrido gRPC + REST (`ADR-001`):** REST/JSON para interoperabilidad abierta con frontends web/móvil y socios heterogéneos; gRPC (`inventory.proto`, HTTP/2 binario) para sincronización rápida de deltas de stock.
2. **Aislamiento de BD (`ADR-002`):** cada microservicio socio gestiona su propio motor (MongoDB, PostgreSQL, SQL Server); Booking usa PostgreSQL con esquemas separados (`schema_proveedores`, `schema_auditoria`).
3. **Auditoría física JSONL (`ADR-003`):** reduce carga de escrituras en BD transaccional en tier gratuito/básico y facilita auditoría forense por `correlation_id`.
4. **Saga Compensatoria LIFO (`ADR-007`):** al no existir transacciones distribuidas 2PC sobre HTTP entre universidades/equipos distintos, la Saga con compensación inversa garantiza consistencia eventual financiera.
5. **Flutter multi-plataforma con paridad web (`RDA3`):** un único código base Dart compila para Android APK (GitHub Actions CI) y Web sin reescribir lógica por plataforma, manteniendo a los socios aislados en sus propios clientes HTTP (Flutter / RN / MAUI) sin tocar el backend.

### Errores encontrados y cómo se solucionaron
* **Error 1 — Propuestas de agentes de IA de añadir un "Carrito de Compras" en las apps móviles de socios:** rompía el modelo B2B atómico de Booking Central.
  * *Solución:* formalización de regla de arquitectura en `.agents/rules/reingenieria_paridad_movil_socios.md` y en las 3 guías RDA3 prohibiendo carritos en clientes socios y defendiendo reservas atómicas individuales con `Idempotency-Key`.

---

# Semana 14 – Integración de Datos y ETL/ELT

## 14.1 Mecanismos de Sincronización de Datos

### Definición del concepto
* **ETL (Extract, Transform, Load):** los datos se extraen del origen, se transforman/limpian en una capa intermedia y se cargan ya normalizados en el destino.
* **ELT (Extract, Load, Transform):** se cargan datos crudos en el destino y se transforman dentro del motor analítico.
* **Patrones de sincronización:** *Polling* programado, *Webhooks Push*, *Streaming / CDC* (Change Data Capture / gRPC deltas).

### Instrucción dada para incorporarlo al proyecto
> *"Implementa mecanismos combinados de sincronización (catálogo bajo demanda con transformación ACL, streaming de inventario por gRPC/Kafka y actualización de reservas vía Webhooks + polling resiliente en móvil)."*

### Cómo se aplicó al proyecto
El proyecto aplica un flujo **ETL en tiempo real (Micro-batch / Streaming)**:
* **Extract (E):** lectura REST de catálogos de múltiples nodos socios (`AutosCircuitBreakerAdapter`, `VuelosSociosService`, atracciones, alojamientos), eventos inbound `POST /api/v2/webhooks/:vertical` y `StreamInventoryChanges` vía gRPC.
* **Transform (T):** normalización de tipos, monedas, zonas horarias (Ecuador `-05:00`), teléfonos E.164, deduplicación por timestamp monotónico y mapeo de estados (`CONFIRMED` / `CONFIRMED_ATTENDED` / `CANCELLED`).
* **Load (L):** persistencia en PostgreSQL/Supabase (`schema_proveedores`, tabla de entregas `WebhookEntrega`, stock local), publicación en Kafka (`CATALOGO_SYNC`) y actualización de caché/UI en React y Flutter.

### Errores encontrados y cómo se solucionaron
* **Error 1 — Paquetes fuera de orden en sincronización de stock gRPC:** actualizaciones lentas llegaban después de actualizaciones más nuevas, sobrescribiendo cupos reales con stock viejo.
  * *Solución:* en `src/proto/inventory.proto` (línea 57), **Regla Monotónica por timestamp**: si `msg.timestamp < último_procesado`, Booking responde `STALE_TIMESTAMP_IGNORED` y descarta la escritura.

---

## 14.2 Análisis de Consistencia, Calidad y Flujo de Información

### Definición del concepto
* **Consistencia fuerte vs. eventual:** en sistemas distribuidos multi-empresa no hay bloqueos ACID globales; se garantiza **consistencia eventual acotada** mediante idempotencia, ordenamiento y conciliación.
* **Calidad de datos:** completitud, unicidad, validez de formato, oportunidad (*freshness*).

### Instrucción dada para incorporarlo al proyecto
> *"Asegura la integridad de los datos sincronizados entre los nodos socios, Booking Central y las apps cliente, evitando duplicados, estados inconsistentes tras check-in/cancelación y datos corruptos."*

### Cómo se aplicó al proyecto
* **Unicidad e idempotencia:** `WebhookEntrega` impone restricción `UNIQUE` en PostgreSQL (código `23505` capturado por `esUniqueViolation()` en `WebhooksService`), y `EventConsumerIdempotencyService` mantiene ventana TTL de **24 horas** (`86,400,000 ms`) para eventos CloudEvents consumidos.
* **Validación de calidad en ingesta:** DTOs con `class-validator` (`InboundCloudEventDto`), verificación de cédula ecuatoriana (`cedula_ecuador.dart`), y límites estrictos en pasajeros/boletos/fechas.
* **Freshness en UI:** sondeo periódico en `MisReservasScreen` y Pull-to-Refresh en catálogos.

### Errores encontrados y cómo se solucionaron
* **Error 1 — Estado desactualizado tras check-in en nodo externo:** al hacer check-in en el panel del socio externo, Booking/Flutter tardaba o no reflejaba el cambio a `CONFIRMADA_ASISTIDA`, o al cancelar rebotaba temporalmente a `CONFIRMED`.
  * *Solución:* conciliación directa por webhook + endpoint de estado y actualización reactiva *in-place* (commits `f9432f0`, `955f172`, `b7ac509`, `cc2ad51`) evitando sobrescribir reservas recientes con respuestas de sondeo atrasadas.
* **Error 2 — Fechas de autos permitiendo reservar sobre días ya ocupados:**
  * *Solución:* bloqueo explícito de fechas ocupadas y ocultamiento de autos no disponibles (commit `465508d`).

---

## 14.3 Tratamiento de Datos Integrados Provenientes de Múltiples Sistemas

### Definición del concepto
Estrategia de conciliación, mapeo de identidad (*Entity Resolution / Master Data Mapping*) y agregación cuando los mismos clientes, reservas o productos existen con IDs locales distintos en múltiples proveedores externos.

### Instrucción dada para incorporarlo al proyecto
> *"Mapea de forma unívoca cada reserva/PNR y cada cliente entre Booking Central y los sistemas externos de cada socio, consolidando múltiples catálogos en una sola vista de búsqueda y un solo historial."*

### Cómo se aplicó al proyecto
* **Mapeo de identidad de clientes (`ClienteSocioMapeo`):** la entidad `src/core/entities/cliente-socio-mapeo.entity.ts` relaciona el UUID de cliente en Booking Central con sus identificadores en los sistemas socios externos.
* **Enrutamiento preciso multi-socio:** `AutosCircuitBreakerAdapter` mantiene los índices `socioVehiculos` y `socioPnrs` + `config_proveedor` para saber exactamente a qué proveedor externo pertenece cada vehículo o PNR en consultas, check-ins y cancelaciones.
* **Agregación multi-vertical en Flutter (`booking_services.dart`):** combina ofertas de múltiples socios en listas unificadas ordenables y filtrables conservando la trazabilidad del `proveedor` origen.

```mermaid
flowchart LR
    C["Usuario Booking (UUID + Email)"] --> MAP["ClienteSocioMapeo + socioPnrs"]
    MAP -->|RentaFacil| RF["PNR RFxxxxxx"]
    MAP -->|RodadoEc| RD["PNR CARxxxxx"]
    MAP -->|AutoSpot| AS["PNR CARxxxxx"]
    MAP -->|Atracciones| AT["PNR ATR-xxxx"]
```

### Errores encontrados y cómo se solucionaron
* **Error 1 — Migración de identidad entre proyectos Supabase:** al mover la app a un nuevo proyecto Supabase, los UUIDs de `auth.users` debían conservarse idénticos para no romper la relación con reservas y facturas históricas en PostgreSQL.
  * *Solución:* el script SQL de migración (`INSERT INTO auth.users (..., id, ...)`) preservó los **UUID originales** de cada uno de los 52 usuarios, manteniendo intacta la integridad referencial lógica.

---

# Semana 15 – Resiliencia, Tolerancia a Fallos y Patrones de Fiabilidad

## 15.1 Idempotencia

### Definición del concepto
Propiedad según la cual ejecutar una misma operación múltiples veces produce exactamente el mismo efecto en el estado del sistema que ejecutarla una sola vez (indispensable ante reintentos por timeouts móviles o entregas duplicadas *at-least-once* en colas).

### Instrucción dada para incorporarlo al proyecto
> *"Exige `Idempotency-Key` (UUIDv4) en todas las reservas y pagos, garantiza que la app móvil la genere una sola vez por intención de compra y deduplique eventos en Webhooks y Event Bus."*

### Cómo se aplicó al proyecto
* **Capa HTTP:** `IdempotencyKeyGuard` (`src/common/guards/idempotency-key.guard.ts`) valida presencia y formato UUIDv4 antes de ejecutar el controlador, devolviendo RFC 7807 `400 Bad Request` si falta.
* **Capa Móvil Offline (`booking_flutter/lib/offline/cola_reservas.dart`):** `ReservaPendiente` persiste la `idempotencyKey` junto con el payload; si falla la red y reintenta 5 veces, **siempre envía la misma clave**, evitando dobles cobros.
* **Capa Eventos:** `EventConsumerIdempotencyService` (caché TTL 24h) + `WebhookEntrega` unique constraint (devolviendo `200 OK` + cabecera `Idempotent-Replayed: true`).

### Errores encontrados y cómo se solucionaron
* **Error 1 — Generación de nueva `Idempotency-Key` dentro de interceptores HTTP:** cuando los clientes móviles generaban un UUID nuevo en cada reintento, un timeout provocaba una segunda reserva y descuento doble de cupos.
  * *Solución:* regla explícita en `cola_reservas.dart` y en las 3 guías RDA3 (§5.1): generar la clave **una sola vez por intento en pantalla/ViewModel/cola** y reutilizarla en reintentos.

---

## 15.2 Reintentos (Retries)

### Definición del concepto
Re-ejecución controlada de operaciones fallidas por errores transitorios (caída breve de red, timeout, HTTP `503`), utilizando límites máximos (`maxRetries`), *backoff* exponencial y **exclusivamente** sobre operaciones idempotentes (nunca sobre errores `4xx` de validación de negocio).

### Instrucción dada para incorporarlo al proyecto
> *"Implementa una cola persistente en Flutter que reintente automáticamente reservas fallidas por red hasta un máximo acotado cuando regrese la conexión, pero que detenga los reintentos inmediatamente si el servidor responde un rechazo de negocio."*

### Cómo se aplicó al proyecto
* En `booking_flutter/lib/offline/cola_reservas.dart`:
  * `esErrorDeRed(e)` distingue fallos transitorios (`TimeoutException`, `http.ClientException`) de errores de servidor (`ApiException`).
  * `ColaReservas` reintenta hasta `_maxIntentos = 5`; si el servidor rechaza por negocio (sin cupo, datos inválidos), marca `rechazada = true` para no reintentar en bucle.
* En backend: timeouts acotados (`TIMEOUT_MS = 5000` en `AutosCircuitBreakerAdapter`, `executeWithTimeout` en `SagaOrchestratorService`) combinados con compensación o reintento seguro.

### Errores encontrados y cómo se solucionaron
* **Error 1 — Bucle infinito de reintentos ante errores 400/409:** reintentar un error de cupo agotado saturaba al socio externo.
  * *Solución:* separación estricta en `ColaReservas` entre `esErrorDeRed` (reintentable) y `ApiException` (no reintentable -> `rechazada = true`).

---

## 15.3 Circuit Breaker

### Definición del concepto
Patrón de estabilidad inspirado en disyuntores eléctricos que monitorea fallos consecutivos hacia una dependencia externa y alterna entre tres estados:
* **CLOSED:** tráfico normal hacia el socio.
* **OPEN:** tras `N` fallos consecutivos, corta las llamadas de inmediato (*fail-fast*) durante un tiempo de enfriamiento sin esperar timeouts repetidos.
* **HALF_OPEN:** tras el cooldown, permite llamadas de prueba para verificar si el socio se recuperó.

### Instrucción dada para incorporarlo al proyecto
> *"Protege todos los conectores hacia nodos externos de compañeros con un Circuit Breaker y timeout estricto de 5 segundos para que si una API socia cae o se congela, Booking Central siga operando normalmente."*

### Cómo se aplicó al proyecto
* Implementado en `AutosCircuitBreakerAdapter` (`src/modules/autos/acl/autos-circuit-breaker.adapter.ts`) y `AlojamientosCircuitBreakerAdapter`:
  * `FAILURE_THRESHOLD = 3` fallos consecutivos ➔ abre circuito.
  * `RESET_TIMEOUT_MS = 30000` (30 segundos) ➔ pasa a `HALF_OPEN`.
  * `TIMEOUT_MS = 5000` (5 segundos reglamentarios Cátedra RDA2 CE01).
  * Notifica estado en tiempo real a `ConnectorHealthService` para encender el semáforo en el panel de administración.

```mermaid
stateDiagram-v2
    [*] --> CLOSED
    CLOSED --> OPEN : 3 fallos consecutivos o timeout 5s
    OPEN --> HALF_OPEN : Transcurren 30s (RESET_TIMEOUT_MS)
    HALF_OPEN --> CLOSED : Peticion de prueba exitosa
    HALF_OPEN --> OPEN : Peticion de prueba falla
```

### Errores encontrados y cómo se solucionaron
* **Error 1 — Congelamiento del buscador completo cuando un solo socio estaba apagado en Azure:** sin timeout corto ni disyuntor, una petición colgada tardaba 60–120s en liberar recursos.
  * *Solución:* `firstValueFrom(...pipe(timeout(5000)))` + cambio automático a estado `OPEN` al tercer fallo consecutivo.

---

## 15.4 Fallback

### Definición del concepto
Respuesta alternativa degradada o mecanismo de contingencia controlado cuando la ruta primaria falla o el circuito está abierto (caché válida, catálogo propio local o mensaje claro de indisponibilidad parcial sin romper toda la vista).

### Instrucción dada para incorporarlo al proyecto
> *"Aplica fallback inteligente en Booking Central para nunca congelar la plataforma cuando cae un socio externo, pero prohíbe estrictamente inventar datos o usar listas mock en las apps móviles clientes cuando su propia API está vacía."*

### Cómo se aplicó al proyecto
* **En Booking Central (Agregador Multi-Socio):** si un socio externo falla o está en `OPEN`, el adaptador reporta el nodo degradado en `ConnectorHealthService` y devuelve la porción disponible (inventario local + socios sanos) o aplica `fallbackValue` en `executeWithTimeout` cuando es lectura no crítica.
* **En Apps Móviles Socios (Regla RDA3 §1.1):** distinción explícita: si el endpoint devuelve `[]` o error, **NO se muestran listas falsas**; el fallback de UI es un estado vacío/error limpio con botón **"Reintentar"** y preservación de los últimos datos reales durante el sondeo silencioso.

### Errores encontrados y cómo se solucionaron
* **Error 1 — Mocks estáticos ocultando datos reales creados en Azure durante evaluaciones:** en pruebas iniciales de Flutter, un bloque `catch` devolvía una lista mockeada ocultando tanto errores reales como los nuevos ítems creados por los socios.
  * *Solución:* eliminación total de mocks de catálogo en `booking_flutter` y prohibición expresa en las 3 guías RDA3 y en `.agents/rules/reingenieria_paridad_movil_socios.md`.

---

## 15.5 Manejo de Errores en Integraciones

### Definición del concepto
Estandarización semántica de fallos entre sistemas distribuidos para que el cliente sepa exactamente si debe reintentar, corregir un campo del formulario o contactar soporte, sin filtrar *stack traces* internos.

### Instrucción dada para incorporarlo al proyecto
> *"Implementa RFC 7807 (Problem Details for HTTP APIs) de forma global en NestJS con códigos de negocio cerrados (`code`) e `invalidParams`, y asegúrate de que Flutter Web y Móvil muestren mensajes legibles al usuario."*

### Cómo se aplicó al proyecto
* `Rfc7807ExceptionFilter` (`src/core/filters/rfc7807-exception.filter.ts`) intercepta todas las excepciones y devuelve JSON estándar `{ type, title, status, detail, code, invalidParams }` usando la tabla `codigo_error` (`codigo-error.ts`).
* Diferencia errores semánticos con el mismo código HTTP (ej. `409 Conflict` por `SEAT_TAKEN` vs `CUTOFF_PASSED`).
* En Flutter y guías RDA3: los clientes decodifican prioritariamente `detail ?? message ?? title` para mostrar retroalimentación directa sin mensajes genéricos de framework.

### Errores encontrados y cómo se solucionaron
* **Error 1 — `type` y `title` idénticos usando placeholders (`httpstatuses.com`):** clientes automáticos no podían distinguir dos errores `409` distintos.
  * *Solución:* derivar `type` y `title` directamente de `codigoPorDefecto(status)` + `presentacionDe(codigo)` en `Rfc7807ExceptionFilter`, omitiendo `code` intencionalmente en `404`/`500` para cumplir estrictamente el esquema OpenAPI.

---

## 15.6 Robustez Frente a Fallos de Servicios

### Definición del concepto
Capacidad integral de un sistema distribuido para absorber fallos parciales, cortes de red móvil, sobrecarga o caídas de terceros manteniendo consistencia financiera y operatividad del resto del sistema (bulkheads/aislamiento, *graceful shutdown*, *keep-alive*, compensación LIFO).

### Instrucción dada para incorporarlo al proyecto
> *"Garantiza que las reservas pagadas que fallen en un proveedor externo se compensen al 100%, que las conexiones HTTP reutilicen sockets, y que la app Flutter funcione ante cortes intermitentes de red."*

### Cómo se aplicó al proyecto
* **Compensación LIFO en Saga (`SagaOrchestratorService`):** si falla la reserva tras cobrar en `PagosService`, se ejecuta la compensación inversa garantizando el SLO `reembolso_total = 100%`.
* **Conexiones HTTP persistentes (`src/core/http/conexiones-persistentes.ts`):** activado al inicio de `main.ts` para reutilizar sockets TCP/TLS hacia socios y Supabase.
* **Shutdown elegante:** `src/tracing.ts` escucha `SIGTERM` y `SIGINT` para vaciar trazas pendientes sin corrupción.
* **Resiliencia en Flutter:** `ColaReservas` en `SharedPreferences` + timeouts diferenciados (20s lectura, 45s reserva) + pruebas E2E automatizadas (`34f3cdf`, `d7b2935`).

### Errores encontrados y cómo se solucionaron
* **Error 1 — Fallos `429` de Maven Central bloqueando el CI del APK en GitHub Actions:** la compilación de `booking_flutter` fallaba en el runner por límites de descarga.
  * *Solución:* configuración de caché de Gradle en `.github/workflows/flutter-apk.yml` (commit `004a123`) y compilación automática en `main` (`3440579`).

---

# Semana 16 – Proyecto Final: Integración Multi-Dominio

## 16.1 Consolidación de Microservicios + API Gateway + Event Bus

### Definición del concepto
Integración unificada de múltiples dominios de negocio independientes bajo un punto de entrada gobernado (Gateway), respaldado por comunicación síncrona (REST + gRPC) y asíncrona (Event Bus dual) con observabilidad centralizada.

### Instrucción dada para incorporarlo al proyecto
> *"Consolida los 4 dominios federados (Atracciones, Autos, Alojamientos, Vuelos) junto con Pagos, Finanzas, Facturación, ESB/Saga, gRPC y Event Bus dual (RabbitMQ + Kafka) operando sobre Azure y Supabase."*

### Cómo se aplicó al proyecto
Booking Central consolida en producción:
* **Núcleo Gateway NestJS en Azure (`booking-core-api.azurewebsites.net`):** versionado (`v1`, `v2`, `v3`), Swagger OpenAPI, validación global y filtros RFC 7807.
* **4 Verticales Multi-Dominio Federadas:** conectores ACL hacia socios externos reales (RentaFacil, RodadoEc, AutoSpot, nodos de Atracciones incluyendo el gateway de Dilan en Azure Container Apps, Alojamientos y Aerolíneas).
* **Protocolos combinados:** REST/JSON (B2C y B2B), gRPC puerto `50051` (`InventoryStockService`), GraphQL (`src/modules/graphql/`), RabbitMQ (eventos transaccionales), Kafka (telemetría/sincronización catálogo) y Webhooks CloudEvents v1.0.

```mermaid
flowchart TB
    subgraph Clientes ["Capa de Clientes (RDA3)"]
        WEB["Web React + Vite (Vercel/Render)"]
        APP["Booking Flutter (Android APK / Web)"]
        SOCIOS_APP["Apps Moviles Socios (Flutter / RN / MAUI)"]
    end

    subgraph Gateway ["Booking Central Gateway - Azure App Service (NestJS)"]
        SEC["SupabaseAuthGuard + RolesGuard + RateLimit"]
        R7807["ValidationPipe + AJV + Rfc7807Filter"]
        ESB["SagaOrchestrator (LIFO) + Pagos/Facturacion"]
        ACL["ACLs (Circuit Breaker + Timeout 5s)"]
        OBS["OpenTelemetry + Winston JSONL + SLOs"]
    end

    subgraph Bus ["Event Bus Dual & Contratos"]
        RMQ["RabbitMQ (Transaccional)"]
        KFK["Apache Kafka (Catalogo & Telemetria)"]
        GRPC["gRPC Server :50051 (inventory.proto)"]
        WH["Webhooks HMAC-SHA256"]
    end

    subgraph Externos ["Microservicios Socios y Cloud"]
        SUPA["Supabase (PostgreSQL + Auth JWT)"]
        NODOS["Socios Azure / Render (Autos, Atracciones, Hoteles, Vuelos)"]
    end

    WEB --> SEC
    APP --> SEC
    SOCIOS_APP -->|Consume su propio nodo| NODOS
    SEC --> R7807 --> ESB --> ACL
    ACL <--> NODOS
    ESB --> RMQ
    ACL --> KFK
    NODOS -->|Push Stock| GRPC
    NODOS -->|CloudEvents| WH
    WH --> RMQ
    Gateway <--> SUPA
```

### Errores encontrados y cómo se solucionaron
* **Error 1 — Quiebre del build web en Vercel/Render por sensibilidad a mayúsculas/minúsculas en Linux:** en `frontend/src/components/admin/monitoreo/MonitoreoVuelos.jsx` un import `./GanttCompra` chocaba con `ganttCompra.js` en Linux.
  * *Solución:* corrección de casing y validación previa con `vite build` / `nest build`.

---

## 16.2 Integración Móvil

### Definición del concepto
Extensión de la plataforma B2B/B2C hacia clientes nativos Android/multiplataforma consumiendo las APIs productivas sin duplicar lógica de servidor ni romper contratos existentes.

### Instrucción dada para incorporarlo al proyecto
> *"Realiza la reingeniería inversa estricta 1:1 del frontend web hacia `booking_flutter` (Android APK + Web), dejando fuera la consola admin en las apps de socios y generando guías blindadas para Flutter, React Native y .NET MAUI."*

### Cómo se aplicó al proyecto
* **`booking_flutter/`:** app completa en Flutter con paridad visual/funcional respecto a `frontend/` (búsquedas por las 4 verticales, mapa de asientos en vuelos, checkout unificado, facturas, cola offline con `Idempotency-Key`, y CI/CD en `.github/workflows/flutter-apk.yml`).
* **Ecosistema Móvil de Socios (`RDA3/Indicaciones/`):** 3 guías homogéneas y blindadas ([Flutter](RDA3/Indicaciones/GUIA_MIGRACION_FLUTTER_SOCIOS_RDA3.md), [React Native](RDA3/Indicaciones/GUIA_MIGRACION_REACT_NATIVE_SOCIOS_RDA3.md), [.NET MAUI](RDA3/Indicaciones/GUIA_MIGRACION_MAUI_SOCIOS_RDA3.md)) que protegen los backends RDA2 y evitan carritos, mocks y fugas de secretos.

### Errores encontrados y cómo se solucionaron
* **Error 1 — Rebotes de estado, pérdida de tarjetas y CORS en pruebas web:** durante el sondeo en Chrome/móvil de "Mis Reservas", peticiones viejas revertían estados cancelados o asistidos y Chrome bloqueaba CORS.
  * *Solución:* reactividad *in-place* con control de versión (`epoch`), ocultamiento de QR inventado en Booking Central para mantener paridad 1:1 con `frontend/`, y documentación explícita en las guías RDA3 para no alterar CORS del backend ante pruebas locales en navegador.

---

## 16.3 Seguridad (Consolidación Final)

### Definición del concepto
Cierre integral de superficie de ataque en todos los estratos: identidad federada, autorización por rol/recurso, integridad criptográfica en eventos, saneamiento de entradas y resguardo de secretos.

### Instrucción dada para incorporarlo al proyecto
> *"Verifica de extremo a extremo la seguridad de la solución multi-dominio: tokens JWT reales, RBAC en rutas administrativas, HMAC en webhooks, rate limits activos y cero secretos filtrados en clientes o logs."*

### Cómo se aplicó al proyecto
* Autenticación JWT vía Supabase Auth en Web, Backend y Flutter (`AuthProvider` + `SupabaseAuthGuard`).
* Control RBAC (`RolesGuard`, `@Roles('ADMIN')`), bloqueo de headers de prueba en `production`, protección HMAC-SHA256 con `timingSafeEqual`, redacción de PII/tarjetas/tokens en `WinstonPhysicalLoggerService` y cumplimiento de los 10 puntos de **OWASP API Security**.

### Errores encontrados y cómo se solucionaron
* **Error 1 — Agotamiento de cuota en proyecto Supabase antiguo (`owseuntgcgvflqpnmwcc` -> `exceed_egress_quota`):** bloqueó autenticación en Web y móvil.
  * *Solución:* creación del nuevo proyecto Supabase (`icpxceybcqkmkjuahkam`), actualización de variables de entorno en Render/Vercel/Flutter y migración SQL limpia de los **52 usuarios** en `auth.users` y `auth.identities` preservando sus hashes `bcrypt`.

---

## 16.4 Monitoreo (Consolidación Final)

### Definición del concepto
Visibilidad operativa continua sobre la salud de todos los nodos socios, acuerdos de nivel de servicio (SLOs), consumo de presupuesto de error y trazabilidad distribuida por petición.

### Instrucción dada para incorporarlo al proyecto
> *"Consolida el monitoreo en vivo de conectores, SLOs/Burn Rate y consumo en Azure para sostener la demostración final del proyecto."*

### Cómo se aplicó al proyecto
* Dashboard de salud de nodos (`ConnectorHealthService` + `ObservabilidadService`) con semáforo LED (`🟢`/`🟡`/`🔴`).
* Evaluación continua de SLOs en `vuelos-slo.ts` y Gantt de compras en `frontend`.
* Trazas OpenTelemetry activables por entorno (`src/tracing.ts`) + bitácora `.jsonl` filtrable por `correlation_id`.
* Auditoría de recursos cloud en Azure (`Azure for Students`, App Service `booking-core-api` en plan `B1` en `rg-booking-puce`, monitoreo de consumo diario/mensual).

### Errores encontrados y cómo se solucionaron
* **Error 1 — Inestabilidad o suspensión de nodos socios por agotamiento de créditos gratuitos:**
  * *Solución:* detección inmediata vía semáforo y Circuit Breaker en el panel de monitoreo, y migración ágil de URLs (caso Dilan en Container Apps) sin afectar el resto de verticales.

---

## 16.5 Pruebas Automáticas

### Definición del concepto
Batería automatizada multi-nivel (unitarias, integración con módulos reales, pruebas de contrato HTTP/Pact, pruebas E2E en móvil y pipelines CI/CD con *quality gates*).

### Instrucción dada para incorporarlo al proyecto
> *"Ejecuta y consolida pruebas unitarias Jest (`.spec.ts`), pruebas de contrato HTTP por vertical, scripts de integración E2E (Saga, gRPC, RFC 7807) y pipeline automático de compilación de APK en GitHub Actions."*

### Cómo se aplicó al proyecto
* **Backend NestJS (`*.spec.ts`):** pruebas unitarias y HTTP en `src/core/filters/rfc7807-exception.filter.spec.ts`, `src/core/logger/jsonl-request-logging.spec.ts`, `src/modules/esb/saga-compensacion.spec.ts`, `src/modules/event-bus/i04-mensajeria-rabbit-kafka.spec.ts`, `src/modules/observabilidad/observabilidad-trazas.spec.ts`, `src/modules/webhooks/webhooks.service.spec.ts`, `src/modules/alojamientos/pruebas-http/*.spec.ts` y `src/modules/vuelos/socios/vuelos-observabilidad.spec.ts`.
* **Flutter (`booking_flutter`):** pruebas E2E contra el sistema real (`test/` con mock de `SharedPreferences` en commit `34f3cdf`) y compilación continua + release en `.github/workflows/flutter-apk.yml`.

### Errores encontrados y cómo se solucionaron
* **Error 1 — Pruebas E2E móviles fallando por dependencias de plataforma (`SharedPreferences`):**
  * *Solución:* inyección de `SharedPreferences.setMockInitialValues({})` en el suite de pruebas Flutter para correr de forma determinista tanto en local como en CI.

---

## 16.6 Defensa Técnica Final del Proyecto

### Definición del concepto
Sustentación integral de la arquitectura, protocolos, decisiones de ingeniería (ADRs), mitigación de riesgos y demostración en vivo de transacciones multi-dominio y móviles funcionando en la nube.

### Instrucción dada para incorporarlo al proyecto
> *"Prepara el guion de verificación y la matriz de defensa técnica demostrando el ciclo completo Web + Flutter + Azure + Socios + Observabilidad + Resiliencia sin puntos ciegos."*

### Cómo se aplicó al proyecto (Guion de Demostración y Defensa)

```mermaid
flowchart LR
    D1["1. Catalogo en Vivo (Web + Flutter)"] --> D2["2. Reserva Atomica (Idempotency-Key + X-Correlation-Id)"]
    D2 --> D3["3. Webhook Socio / Check-in -> Estado ASISTIDA"]
    D3 --> D4["4. Cancelacion (<24h bloqueada / >24h Saga LIFO)"]
    D4 --> D5["5. Resiliencia (Circuit Breaker 5s + Cola Offline)"]
    D5 --> D6["6. Trazabilidad (Grafo Observabilidad + Logs JSONL + SLOs)"]
```

| Pilar de Defensa | Evidencia Verificable en Vivo | Archivo / Módulo Clave |
| :--- | :--- | :--- |
| **Multi-Dominio & Contratos** | Búsqueda y reserva en 4 verticales + Swagger + `.proto` | `src/proto/inventory.proto`, `AutosCircuitBreakerAdapter` |
| **Observabilidad (Sem. 10)** | Consulta de `correlation_id` con grafo Saga, logs JSONL y SLOs | `src/tracing.ts`, `observabilidad.service.ts`, `vuelos-slo.ts` |
| **Seguridad (Sem. 11)** | Rechazo 401 sin JWT Supabase, 403 sin rol ADMIN, 401 HMAC inválido | `supabase-auth.guard.ts`, `roles.guard.ts`, `webhooks.service.ts` |
| **Interoperabilidad (Sem. 12)** | Parsing polimórfico entre 4 equipos y errores RFC 7807 | `json_parse.dart`, `rfc7807-exception.filter.ts` |
| **ESB vs Micros (Sem. 13)** | Saga LIFO + Event Bus RabbitMQ/Kafka sin BD compartida | `saga-orchestrator.service.ts`, `kafka-rabbit-bridge.service.ts` |
| **Datos / Resiliencia (Sem. 14–15)** | Circuit Breaker 5s, Idempotency-Key, Cola Offline Flutter | `cola_reservas.dart`, `idempotency-key.guard.ts` |
| **Cliente Móvil (Sem. 16)** | APK Flutter compilado por CI consumiendo Azure + socios en vivo | `booking_flutter/`, `.github/workflows/flutter-apk.yml` |
