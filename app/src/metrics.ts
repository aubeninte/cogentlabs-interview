import { Request, Response, NextFunction } from 'express';
import client from '@prometheus-io/client';

export const register = new client.Registry();
client.collectDefaultMetrics({ register });

// --- API SLIs (Availability & Latency) ---
export const httpRequestsTotal = new client.Counter({
  name: 'http_requests_total',
  help: 'Total number of HTTP requests',
  labelNames: ['method', 'route', 'status'],
  registers: [register],
});

export const httpRequestDuration = new client.Histogram({
  name: 'http_request_duration_seconds',
  help: 'HTTP request duration in seconds',
  labelNames: ['method', 'route', 'status'],
  buckets: [0.05, 0.1, 0.25, 0.5, 1, 2.5, 5],
  registers: [register],
});

// --- Worker SLIs (Processing Reliability & Duration) ---
export const thumbnailJobsTotal = new client.Counter({
  name: 'thumbnail_jobs_processed_total',
  help: 'Total number of thumbnail jobs processed',
  labelNames: ['status'], // 'success' | 'failed'
  registers: [register],
});

export const thumbnailJobDuration = new client.Histogram({
  name: 'thumbnail_job_duration_seconds',
  help: 'Thumbnail processing duration in seconds',
  buckets: [0.1, 0.5, 1, 2, 5, 10],
  registers: [register],
});

// Express middleware to record RED metrics
export const metricsMiddleware = (req: Request, res: Response, next: NextFunction): void => {
  if (req.path === '/metrics' || req.path === '/healthz') {
    return next();
  }

  const end = httpRequestDuration.startTimer();
  res.on('finish', () => {
    const route = req.route ? `${req.baseUrl}${req.route.path}` : req.path;
    const labels = {
      method: req.method,
      route,
      status: String(res.statusCode),
    };
    httpRequestsTotal.inc(labels);
    end(labels);
  });

  next();
};