import { Global, Module } from '@nestjs/common';
import { InMemoryRateLimitService } from './in-memory-rate-limit.service';
import { IpAccessControlMiddleware } from './ip-access-control.middleware';
import { EdgeRateLimitMiddleware } from './edge-rate-limit.middleware';
import { SecurityAuditService } from './security-audit.service';
import { SecurityAuditMiddleware } from './security-audit.middleware';
import { VoucherQrSignerService } from './voucher-qr-signer.service';
import { ResourceOwnershipGuard } from '../guards/resource-ownership.guard';

@Global()
@Module({
  providers: [
    InMemoryRateLimitService,
    IpAccessControlMiddleware,
    EdgeRateLimitMiddleware,
    SecurityAuditService,
    SecurityAuditMiddleware,
    VoucherQrSignerService,
    ResourceOwnershipGuard,
  ],
  exports: [
    InMemoryRateLimitService,
    IpAccessControlMiddleware,
    EdgeRateLimitMiddleware,
    SecurityAuditService,
    SecurityAuditMiddleware,
    VoucherQrSignerService,
    ResourceOwnershipGuard,
  ],
})
export class SecurityModule {}
