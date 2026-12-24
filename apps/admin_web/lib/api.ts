export const API_BASE =
  process.env.NEXT_PUBLIC_API_URL ?? 'http://127.0.0.1:8788';

export class ApiError extends Error {
  constructor(
    message: string,
    readonly status: number,
  ) {
    super(message);
    this.name = 'ApiError';
  }
}

async function request<T>(path: string, key: string, init: RequestInit = {}): Promise<T> {
  const response = await fetch(`${API_BASE}${path}`, {
    ...init,
    headers: {
      'Content-Type': 'application/json',
      'x-nova-admin': key,
      ...(init.headers ?? {}),
    },
    cache: 'no-store',
  });
  if (!response.ok) {
    let message = `Error ${response.status}`;
    try {
      const body = (await response.json()) as { message?: string | string[] };
      if (body?.message) {
        message = Array.isArray(body.message) ? body.message.join('. ') : String(body.message);
      }
    } catch {
      /* Non-JSON error body. */
    }
    if (response.status === 401) message = 'Clave de administración inválida.';
    if (response.status === 503)
      message = 'La API no tiene NOVA_ADMIN_KEY configurada. Reiníciala con una clave local.';
    throw new ApiError(message, response.status);
  }
  return response.json() as Promise<T>;
}

export interface Overview {
  incidents: Record<string, number>;
  tickets: Record<string, number>;
  auditEntries: number;
  drivers: { total: number; online: number; approved: number };
  payments: { total: number; captured: number; refunded: number; authorized: number };
  trips: { active: number; completed: number; cancelled: number; expired: number };
}

export interface Incident {
  id: string;
  tripId: string | null;
  category: string;
  severity: string;
  status: string;
  description: string;
  reporterRole: string | null;
  adminNote: string | null;
  createdAt: string;
  updatedAt: string;
}

export interface TicketMessage {
  id: string;
  author: 'user' | 'support';
  body: string;
  at: string;
}

export interface Ticket {
  id: string;
  tripId: string | null;
  status: string;
  subject: string;
  messages: TicketMessage[];
  createdAt: string;
  updatedAt: string;
}

export interface DriverSummary {
  name: string;
  phoneMasked: string;
  city: string;
  vehicle: string | null;
  category: string | null;
  verification: string;
  online: boolean;
  documents: number;
}

export interface PaymentSummary {
  id: string;
  tripId: string;
  method: string;
  status: string;
  amountMinor: number;
  createdAt: string;
}

export interface Reconciliation {
  transactions: number;
  debits: number;
  credits: number;
  unbalanced: string[];
}

export interface TripSummary {
  id: string;
  status: string;
  category: string;
  originLabel: string;
  destinationLabel: string;
  amountMinor: number;
  driverAssigned: boolean;
  createdAt: string;
}

export interface AuditEntry {
  id: string;
  actor: string;
  actorKind: string;
  action: string;
  target: string | null;
  metadata: Record<string, unknown>;
  at: string;
}

export const adminApi = {
  overview: (key: string) => request<Overview>('/admin/overview', key),
  incidents: (key: string) =>
    request<{ incidents: Incident[] }>('/admin/incidents', key).then((r) => r.incidents),
  setIncidentStatus: (key: string, id: string, status: string, note?: string) =>
    request<Incident>(`/admin/incidents/${encodeURIComponent(id)}/status`, key, {
      method: 'POST',
      body: JSON.stringify({ status, ...(note ? { note } : {}) }),
    }),
  tickets: (key: string) =>
    request<{ tickets: Ticket[] }>('/admin/tickets', key).then((r) => r.tickets),
  replyTicket: (key: string, id: string, message: string) =>
    request<Ticket>(`/admin/tickets/${encodeURIComponent(id)}/reply`, key, {
      method: 'POST',
      body: JSON.stringify({ message }),
    }),
  closeTicket: (key: string, id: string) =>
    request<Ticket>(`/admin/tickets/${encodeURIComponent(id)}/close`, key, {
      method: 'POST',
      body: '{}',
    }),
  drivers: (key: string) =>
    request<{ drivers: DriverSummary[] }>('/admin/drivers', key).then((r) => r.drivers),
  payments: (key: string) =>
    request<{ payments: PaymentSummary[]; reconciliation: Reconciliation }>('/admin/payments', key),
  trips: (key: string) =>
    request<{ trips: TripSummary[] }>('/admin/trips', key).then((r) => r.trips),
  audit: (key: string) =>
    request<{ entries: AuditEntry[] }>('/admin/audit', key).then((r) => r.entries),
};

export function money(minor: number): string {
  return `$${(minor / 100).toFixed(2)} MXN`;
}

export function shortDate(value: string): string {
  const date = new Date(value);
  return Number.isNaN(date.getTime())
    ? value
    : `${date.toLocaleDateString('es-MX')} ${date.toLocaleTimeString('es-MX', { hour: '2-digit', minute: '2-digit' })}`;
}
