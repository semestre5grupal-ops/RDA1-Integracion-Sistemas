import { BadRequestException, Injectable, UnauthorizedException } from '@nestjs/common';
import { createHmac, timingSafeEqual } from 'crypto';

export interface VoucherQrPayload {
  /** ID interno de la reserva */
  rid: string;
  /** Código de reserva / PNR */
  pnr: string;
  /** Vertical (vuelos, autos, alojamientos, atracciones) */
  v: string;
  /** Issued at (epoch segundos) */
  iat: number;
  /** Expiration (epoch segundos) */
  exp: number;
}

export interface SignedVoucherQrResult {
  token: string;
  alg: 'HS256';
  expires_at: string;
  payload: VoucherQrPayload;
}

/**
 * Servicio criptográfico para emisión y verificación de Vouchers QR de Check-in (Semana 11 §11.4).
 * Evita QR en texto plano clonables o manipulables: firma el payload mínimo (sin PII sensible)
 * con HMAC-SHA256 y expiración temporal, validando con `crypto.timingSafeEqual`.
 */
@Injectable()
export class VoucherQrSignerService {
  private getSecret(): string {
    const secret = process.env.VOUCHER_QR_HMAC_SECRET?.trim();
    if (secret) return secret;
    if (process.env.NODE_ENV === 'production') {
      throw new UnauthorizedException('VOUCHER_QR_HMAC_SECRET no configurado en producción.');
    }
    return 'dev-only-voucher-qr-hmac-secret-change-in-env';
  }

  signVoucher(input: {
    reservaId: string;
    pnr: string;
    vertical: string;
    ttlSeconds?: number;
  }): SignedVoucherQrResult {
    const rid = String(input.reservaId || '').trim();
    const pnr = String(input.pnr || '').trim();
    const v = String(input.vertical || 'general').trim().toLowerCase();
    if (!rid || !pnr) {
      throw new BadRequestException('reservaId y pnr son obligatorios para firmar un voucher QR.');
    }

    const nowSec = Math.floor(Date.now() / 1000);
    const ttl = Math.min(Math.max(Math.trunc(input.ttlSeconds ?? 86_400), 60), 30 * 86_400);
    const payload: VoucherQrPayload = {
      rid,
      pnr,
      v,
      iat: nowSec,
      exp: nowSec + ttl,
    };

    const encodedPayload = Buffer.from(JSON.stringify(payload), 'utf8').toString('base64url');
    const signature = createHmac('sha256', this.getSecret())
      .update(encodedPayload, 'utf8')
      .digest('base64url');

    return {
      token: `${encodedPayload}.${signature}`,
      alg: 'HS256',
      expires_at: new Date(payload.exp * 1000).toISOString(),
      payload,
    };
  }

  verifyVoucher(token: string): { valid: true; payload: VoucherQrPayload } {
    if (!token || typeof token !== 'string') {
      throw new BadRequestException('Token QR ausente o inválido.');
    }
    const parts = token.trim().split('.');
    if (parts.length !== 2 || !parts[0] || !parts[1]) {
      throw new UnauthorizedException('Formato de voucher QR firmado inválido.');
    }

    const [encodedPayload, providedSig] = parts;
    const expectedSig = createHmac('sha256', this.getSecret())
      .update(encodedPayload, 'utf8')
      .digest('base64url');

    const a = Buffer.from(providedSig, 'utf8');
    const b = Buffer.from(expectedSig, 'utf8');
    if (a.length !== b.length || !timingSafeEqual(a, b)) {
      throw new UnauthorizedException('Firma HMAC del voucher QR inválida (posible alteración o clonación).');
    }

    let payload: VoucherQrPayload;
    try {
      payload = JSON.parse(Buffer.from(encodedPayload, 'base64url').toString('utf8'));
    } catch {
      throw new BadRequestException('Payload de voucher QR corrupto.');
    }

    if (!payload?.rid || !payload?.pnr || typeof payload.exp !== 'number') {
      throw new BadRequestException('Claims incompletos en voucher QR.');
    }

    const nowSec = Math.floor(Date.now() / 1000);
    if (payload.exp <= nowSec) {
      throw new UnauthorizedException('El voucher QR ha expirado.');
    }

    return { valid: true, payload };
  }
}
