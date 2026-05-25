import { createAppServer } from './http.js';
import { logger } from './observability/logger.js';

const port = Number.parseInt(process.env.PORT ?? '8787', 10);
const host = process.env.HOST ?? '0.0.0.0';

const app = createAppServer();

await app.listen(port, host);

for (const signal of ['SIGINT', 'SIGTERM']) {
  process.on(signal, async () => {
    logger.info({ signal }, 'shutting down');
    await app.close();
    process.exit(0);
  });
}
