# Plan de Implementación de Seguridad Zero Trust y OAuth 2.0 (RDA3)

> **Asignatura:** Integración de Sistemas — Semana 11 / Reto 3 (RDA3)  
> **Sistema Central:** Booking Central (NestJS API Gateway, ESB, Microservicios Federados y App Móvil Flutter `booking_flutter/`)  
> **Referencia Académica:** *Semana 11: Seguridad en integraciones* y *Semana 10: Observabilidad y trazas distribuidas* (Damián Nicolalde — PUCE)  
> **Estado:** Implementado y Verificado con Pruebas Automatizadas

---

## 1. Remediación de Vulnerabilidades Críticas (Fase 0)
- **Eliminación de backdoors y JWT sin firma (`src/modules/clientes/clientes.controller.ts`):** Se eliminaron las claves hardcodeadas (`admin-secret`, `Admin123!`, `internal-service-secret`) y la decodificación manual Base64 de JWT. Ahora `POST /clientes/merge` valida criptográficamente contra `SesionSupabaseService` o contra API Keys registradas en BD, y `GET /clientes/:clienteId/mapeos` exige `SupabaseAuthGuard` con control BOLA.
- **Cierre de escalación de privilegios (`src/core/guards/roles.guard.ts`):** Se eliminó la lectura de `user_metadata.role` (modificable por el usuario en Supabase). Los roles se resuelven exclusivamente desde `app_metadata.role` y `ADMIN_EMAILS`, mapeando usuarios autenticados sin rol explícito a `Rol.CLIENTE` y rechazando roles revocados/desconocidos con `403 Forbidden`.
- **Protección de Service Mesh (`src/modules/service-mesh/service-mesh.controller.ts` y `deploy/kong.yml`):** Se protegió `@Controller('admin/mesh')` con `SupabaseAuthGuard` + `RolesGuard` (`ADMIN`, `MANTENIMIENTO`), se enmascaran secretos al exportar `kong.yml` y se sustituyeron API Keys hardcodeadas por placeholders de variables de entorno.
- **Enmascaramiento de credenciales de broker (`src/modules/event-bus/rabbitmq/rabbitmq-event-bus.service.ts`):** La URL de conexión AMQP se sanitiza (`amqp://***:***@host`) antes de escribir logs.

## 2. Servidor de Autorización OAuth 2.0 M2M (Fase 1)
- **Módulo:** `src/core/oauth2/` (`oauth2.controller.ts`, `oauth2-internal.service.ts`, `guards/client-credentials.guard.ts`, `decorators/require-scopes.decorator.ts`).
- **Endpoint:** `POST /api/v1/oauth2/token` (y alias `v2`) con `grant_type=client_credentials`, autenticación por `Authorization: Basic` o cuerpo `x-www-form-urlencoded`.
- **Menor privilegio:** Catálogo de clientes (`client_esb_orchestrator`, `client_vuelos_service`, `client_autos_service`, `client_alojamientos_service`, `client_atracciones_service`) con scopes mínimos y secretos cargados por entorno (compatibles con hash `bcrypt` o `timingSafeEqual`).
- **Rotación sin downtime (Semana 11 §11.4):** Firma con `OAUTH2_JWT_SIGNING_SECRET` (TTL 5–15 min) y verificación dual con `OAUTH2_JWT_PREVIOUS_SECRET` durante ventanas de rotación.

## 3. Seguridad Norte-Sur y Cliente Móvil Flutter (Fase 2)
- **Almacenamiento seguro (`booking_flutter/lib/services/sesion_storage.dart`):** `SecureSesionStorage` sobre `flutter_secure_storage` (Keystore/Keychain) con migración automática desde `SharedPreferences`.
- **Interceptor HTTP 401 (`booking_flutter/lib/services/api_client.dart` y `lib/main.dart`):** Inyección centralizada de `Authorization: Bearer` y `X-Correlation-Id: corr-app-<uuid>`, reintento único con `refresh_token` ante HTTP `401` y purga determinista de sesión con redirección a `/login`.
- **Validación de claims en Gateway (`src/core/guards/supabase-auth.guard.ts`):** Verificación previa de `sub`, `exp`, `aud` e `iss` antes de validar/cachear en Supabase.

## 4. Control de Acceso RBAC + Mitigación BOLA/IDOR (Fase 3)
- **`ResourceOwnershipGuard` y `assertResourceOwnership` (`src/core/guards/resource-ownership.guard.ts`):** Regla híbrida RBAC + ABAC (OWASP API1) que impide que un usuario `CLIENTE` consulte o modifique recursos de otro UUID/email, devolviendo `403 Forbidden` y emitiendo `auth.access.denied_bola`.
- **Endpoints protegidos en `src/modules/esb/esb.controller.ts`:** `POST /esb/checkout-saga`, `GET /esb/aggregate/mis-reservas/:cliente`, `GET /esb/aggregate/facturas/:facturaId` y `POST /esb/internal/payments-authorize` (`@RequireScopes('payments:process')`).

## 5. Criptografía y Vouchers QR Firmados (Fase 4)
- **Hashing:** `pgcrypto` Blowfish/bcrypt (cost 10) en `admin.service.ts` con política mínima unificada de 8 caracteres + `bcrypt` en servidor OAuth2 M2M.
- **Vouchers QR HMAC-SHA256 (`src/core/security/voucher-qr-signer.service.ts`):** Firma y verificación (`timingSafeEqual`) con expiración y cero PII en payload, expuesta en `POST /api/v1/reservas/voucher-qr/sign` y `/verify`, renderizada en `booking_flutter/lib/screens/reservas/voucher_qr_screen.dart`.

## 6. Hardening de Brokers y Auditoría Inmutable (Fase 5)
- **RabbitMQ & Kafka:** Usuarios dedicados sin `guest/guest` en `docker-compose.demo.yml`, permisos granulares por cola/exchange en `deploy/rabbitmq-definitions.json`, y soporte TLS/SASL configurable en `kafka-event-bus.service.ts`.
- **Auditoría JSONL correlacionada con OpenTelemetry (`src/core/security/security-audit.service.ts` y `security-audit.middleware.ts`):** Registro append-only en `logs/security/audit-YYYY-MM-DD.jsonl` previo a Guards y en respuestas `401`/`403`, incluyendo `correlation_id`, `trace_id`, `ip_origen` y redacción estricta de secretos.
