import { Injectable, NestMiddleware } from '@nestjs/common';
import { NextFunction, Request, Response } from 'express';
import { SreMetricsService } from './sre-metrics.service';

@Injectable()
export class SreMetricsMiddleware implements NestMiddleware {
  constructor(private readonly sreMetrics: SreMetricsService) {}

  use(req: Request, res: Response, next: NextFunction): void {
    const startedAt = Date.now();
    const path = (req.originalUrl || req.url || '/').split('?')[0];

    res.on('finish', () => {
      if (path.endsWith('/metrics')) return;
      this.sreMetrics.recordRequest(path, res.statusCode, Date.now() - startedAt);
    });

    next();
  }
}
