import Agenda from 'agenda';
import { resizeImage } from './jobs/thumbnail';
import http from 'http';
import { register } from './metrics';

// Expose the metrics
const metricsPort = Number(process.env.METRICS_PORT) || 9091;

http.createServer(async (req, res) => {
  if (req.url === '/healthz') {
    res.writeHead(200, { 'Content-Type': 'application/json' });
    res.end(JSON.stringify({ status: 'ok' }));
    return;
  }
  if (req.url === '/metrics') {
    res.writeHead(200, { 'Content-Type': register.contentType });
    res.end(await register.metrics());
    return;
  }
  res.writeHead(404);
  res.end();
}).listen(metricsPort, () => {
  console.log(`Worker metrics/health server listening on port ${metricsPort}`);
});

// eslint-disable-next-line @typescript-eslint/no-explicit-any
const agenda = new (Agenda as any)({
  db: {
    address: process.env.MONGO_URL,
    collection: 'agenda',
    options: {
      useNewUrlParser: true,
      useUnifiedTopology: true
    }
  }
});

const TASK_TYPES = {
  RESIZE_IMAGE: 'resize'
};

agenda.define(TASK_TYPES.RESIZE_IMAGE, resizeImage);

agenda.on('error', (err: Error) => {
  console.error('Agenda MongoDB connection error:', err);
  process.exit(1);
});

export { agenda, TASK_TYPES };
