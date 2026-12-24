import type { IncomingMessage, Server } from 'node:http';
import { WebSocket, WebSocketServer } from 'ws';
import { RealtimeHub, RealtimeEvent } from './realtime.hub';

/** Interface the gateway needs from the trip service, kept narrow for testing. */
export interface RealtimeAuthorizer {
  owner(session: unknown): string;
}

const MAX_MESSAGE_BYTES = 4_096;
const MAX_MESSAGES_PER_WINDOW = 20;
const MESSAGE_WINDOW_MS = 10_000;
const MAX_BUFFERED_BYTES = 1_000_000;
const MAX_CONNECTIONS_PER_OWNER = 2;

/**
 * Push-only WebSocket channel. Clients never mutate trip state here: every
 * action goes through the authorized REST endpoints. This socket delivers
 * events (new offer, assignment, status change) and answers ping.
 */
export class RealtimeGateway {
  constructor(
    private readonly hub: RealtimeHub,
    private readonly authorizer: RealtimeAuthorizer,
  ) {}

  attach(server: Server): WebSocketServer {
    const wss = new WebSocketServer({ noServer: true });
    const connections = new Map<string, WebSocket[]>();
    server.on('upgrade', (request: IncomingMessage, socket, head) => {
      const url = new URL(request.url ?? '/', 'http://127.0.0.1');
      if (url.pathname !== '/realtime') {
        socket.destroy();
        return;
      }
      const origin = request.headers.origin;
      if (origin && !['http://127.0.0.1:8787', 'http://localhost:8787'].includes(origin)) {
        socket.destroy();
        return;
      }
      let owner: string;
      try {
        owner = this.authorizer.owner(url.searchParams.get('session'));
      } catch {
        socket.destroy();
        return;
      }
      wss.handleUpgrade(request, socket, head, (ws) => {
        const open = connections.get(owner) ?? [];
        while (open.length >= MAX_CONNECTIONS_PER_OWNER) {
          const oldest = open.shift()!;
          oldest.close(4000, 'Conexión duplicada reemplazada');
        }
        open.push(ws);
        connections.set(owner, open);
        this.handle(ws, owner);
        ws.on('close', () => {
          const current = connections.get(owner) ?? [];
          const index = current.indexOf(ws);
          if (index >= 0) current.splice(index, 1);
          if (current.length === 0) connections.delete(owner);
        });
      });
    });
    return wss;
  }

  private handle(ws: WebSocket, owner: string): void {
    let windowStart = Date.now();
    let messages = 0;
    const send = (event: RealtimeEvent) => {
      if (ws.readyState !== WebSocket.OPEN) return;
      if (ws.bufferedAmount > MAX_BUFFERED_BYTES) {
        ws.close(4009, 'El cliente no está leyendo eventos');
        return;
      }
      ws.send(JSON.stringify({ type: 'event', event }));
    };
    const unsubscribe = this.hub.subscribe(owner, send);
    ws.on('close', unsubscribe);
    ws.on('error', unsubscribe);
    ws.on('message', (raw, isBinary) => {
      const now = Date.now();
      if (now - windowStart > MESSAGE_WINDOW_MS) {
        windowStart = now;
        messages = 0;
      }
      if (++messages > MAX_MESSAGES_PER_WINDOW) {
        ws.close(4008, 'Demasiados mensajes');
        return;
      }
      const bytes = Array.isArray(raw) ? raw.reduce((n, part) => n + part.length, 0) : raw.byteLength;
      if (isBinary || bytes > MAX_MESSAGE_BYTES) return;
      let message: unknown;
      try {
        message = JSON.parse(raw.toString());
      } catch {
        return;
      }
      // Only ping is understood. Unknown or state-changing messages are ignored:
      // the socket never modifies trip state.
      if (
        typeof message === 'object' &&
        message !== null &&
        (message as { type?: unknown }).type === 'ping'
      ) {
        ws.send(JSON.stringify({ type: 'pong', at: new Date().toISOString() }));
      }
    });
    ws.send(
      JSON.stringify({
        type: 'welcome',
        seq: this.hub.currentSeq,
        at: new Date().toISOString(),
        note: 'Solo eventos. Las acciones se envían por la API REST autorizada.',
      }),
    );
  }
}
