import { createServer, type IncomingMessage, type ServerResponse } from 'node:http';
import { logger } from './observability/logger.js';
import { createSignalingServer } from './websocket.js';

export type AppServer = {
  listen: (port: number, host: string) => Promise<void>;
  close: () => Promise<void>;
};

export function createAppServer(): AppServer {
  const httpServer = createServer(handleRequest);
  const signaling = createSignalingServer(httpServer);

  return {
    listen: (port, host) =>
      new Promise<void>((resolve) => {
        httpServer.listen(port, host, () => {
          logger.info({ host, port }, 'server listening');
          resolve();
        });
      }),
    close: async () => {
      await signaling.close();
      await new Promise<void>((resolve, reject) => {
        httpServer.close((error) => (error ? reject(error) : resolve()));
      });
    },
  };
}

function handleRequest(request: IncomingMessage, response: ServerResponse) {
  if (request.url === '/healthz') {
    sendJson(response, 200, {
      ok: true,
      service: 'remote-control-server',
      wsPath: '/ws',
    });
    return;
  }

  sendJson(response, 404, {
    ok: false,
    error: 'not_found',
  });
}

function sendJson(response: ServerResponse, statusCode: number, body: unknown) {
  response.statusCode = statusCode;
  response.setHeader('content-type', 'application/json; charset=utf-8');
  response.end(JSON.stringify(body));
}
