'use client';

import { useCallback, useEffect, useState, type FormEvent, type ReactNode } from 'react';
import {
  API_BASE,
  ApiError,
  adminApi,
  money,
  shortDate,
  type AuditEntry,
  type DriverSummary,
  type Incident,
  type Overview,
  type PaymentSummary,
  type Reconciliation,
  type Ticket,
  type TripSummary,
} from '@/lib/api';

const TABS = [
  'Resumen',
  'Incidencias',
  'Tickets',
  'Conductores',
  'Pagos',
  'Viajes',
  'Auditoría',
] as const;
type Tab = (typeof TABS)[number];

export default function AdminPage() {
  const [key, setKey] = useState('');
  const [activeKey, setActiveKey] = useState<string | null>(null);
  const [tab, setTab] = useState<Tab>('Resumen');
  const [error, setError] = useState<string | null>(null);
  const [loading, setLoading] = useState(false);
  const [overview, setOverview] = useState<Overview | null>(null);
  const [incidents, setIncidents] = useState<Incident[]>([]);
  const [tickets, setTickets] = useState<Ticket[]>([]);
  const [drivers, setDrivers] = useState<DriverSummary[]>([]);
  const [payments, setPayments] = useState<PaymentSummary[]>([]);
  const [reconciliation, setReconciliation] = useState<Reconciliation | null>(null);
  const [trips, setTrips] = useState<TripSummary[]>([]);
  const [audit, setAudit] = useState<AuditEntry[]>([]);

  useEffect(() => {
    const stored = window.sessionStorage.getItem('nova.admin.key');
    if (stored) setActiveKey(stored);
  }, []);

  const load = useCallback(async (adminKey: string, current: Tab) => {
    setLoading(true);
    setError(null);
    try {
      switch (current) {
        case 'Resumen':
          setOverview(await adminApi.overview(adminKey));
          break;
        case 'Incidencias':
          setIncidents(await adminApi.incidents(adminKey));
          break;
        case 'Tickets':
          setTickets(await adminApi.tickets(adminKey));
          break;
        case 'Conductores':
          setDrivers(await adminApi.drivers(adminKey));
          break;
        case 'Pagos': {
          const result = await adminApi.payments(adminKey);
          setPayments(result.payments);
          setReconciliation(result.reconciliation);
          break;
        }
        case 'Viajes':
          setTrips(await adminApi.trips(adminKey));
          break;
        case 'Auditoría':
          setAudit(await adminApi.audit(adminKey));
          break;
      }
    } catch (e) {
      if (e instanceof ApiError) {
        setError(e.message);
        if (e.status === 401) {
          window.sessionStorage.removeItem('nova.admin.key');
          setActiveKey(null);
        }
      } else {
        setError(`No se pudo conectar con la API local en ${API_BASE}.`);
      }
    } finally {
      setLoading(false);
    }
  }, []);

  useEffect(() => {
    if (activeKey) void load(activeKey, tab);
  }, [activeKey, tab, load]);

  function login(event: FormEvent) {
    event.preventDefault();
    const trimmed = key.trim();
    if (trimmed.length < 16) {
      setError('La clave local debe tener al menos 16 caracteres.');
      return;
    }
    window.sessionStorage.setItem('nova.admin.key', trimmed);
    setActiveKey(trimmed);
    setKey('');
    setTab('Resumen');
    setError(null);
  }

  function logout() {
    window.sessionStorage.removeItem('nova.admin.key');
    setActiveKey(null);
    setOverview(null);
    setError(null);
  }

  async function perform(work: () => Promise<unknown>, after: Tab) {
    if (!activeKey) return;
    try {
      await work();
      await load(activeKey, after);
    } catch (e) {
      setError(e instanceof ApiError ? e.message : 'No se pudo completar la acción.');
    }
  }

  if (!activeKey) {
    return (
      <main className="flex min-h-screen items-center justify-center p-6">
        <form
          onSubmit={login}
          className="w-full max-w-md space-y-5 rounded-3xl border border-white/10 bg-zinc-900/70 p-8 shadow-2xl"
        >
          <div>
            <p className="text-xs uppercase tracking-[0.3em] text-blue-400">NOVA Mobility</p>
            <h1 className="mt-2 text-3xl font-semibold">Administración local</h1>
            <p className="mt-2 text-sm text-zinc-400">
              Consola de laboratorio. Usa la clave <code>NOVA_ADMIN_KEY</code>; no es un panel de producción.
            </p>
          </div>
          <input
            type="password"
            value={key}
            onChange={(event) => setKey(event.target.value)}
            placeholder="Clave de administración local"
            aria-label="Clave de administración local"
            autoFocus
            className="w-full rounded-2xl border border-white/10 bg-zinc-950 px-4 py-3 text-sm outline-none focus:border-blue-500"
          />
          {error && (
            <p role="alert" className="text-sm text-red-300">
              {error}
            </p>
          )}
          <button className="w-full rounded-2xl bg-blue-600 px-4 py-3 text-sm font-semibold text-white transition hover:bg-blue-500">
            Entrar
          </button>
          <p className="text-xs leading-relaxed text-zinc-500">
            La clave vive solo en esta pestaña (sessionStorage) y viaja por loopback a la API local. No se registra en
            la auditoría.
          </p>
        </form>
      </main>
    );
  }

  return (
    <div className="min-h-screen">
      <header className="border-b border-white/10 bg-zinc-950/80 px-6 py-4 backdrop-blur">
        <div className="mx-auto flex max-w-7xl flex-wrap items-center justify-between gap-4">
          <div>
            <p className="text-[10px] uppercase tracking-[0.35em] text-blue-400">NOVA Admin</p>
            <h1 className="text-lg font-semibold">Consola de laboratorio</h1>
          </div>
          <div className="flex items-center gap-3">
            <span className="rounded-full border border-amber-400/30 bg-amber-400/10 px-3 py-1 text-xs text-amber-200">
              Sandbox local
            </span>
            <button
              onClick={() => activeKey && void load(activeKey, tab)}
              disabled={loading}
              className="rounded-xl border border-white/10 px-3 py-2 text-xs font-semibold text-zinc-200 hover:bg-white/5 disabled:opacity-50"
            >
              Actualizar
            </button>
            <button
              onClick={logout}
              className="rounded-xl border border-white/10 px-3 py-2 text-xs font-semibold text-zinc-400 hover:bg-white/5"
            >
              Salir
            </button>
          </div>
        </div>
      </header>

      <div className="mx-auto flex max-w-7xl flex-col gap-6 px-6 py-6 lg:flex-row">
        <nav aria-label="Secciones" className="flex gap-2 overflow-x-auto lg:w-52 lg:flex-col">
          {TABS.map((item) => (
            <button
              key={item}
              onClick={() => setTab(item)}
              aria-current={tab === item ? 'page' : undefined}
              className={`whitespace-nowrap rounded-2xl px-4 py-2 text-left text-sm font-medium transition ${
                tab === item ? 'bg-blue-600 text-white' : 'text-zinc-400 hover:bg-white/5 hover:text-zinc-200'
              }`}
            >
              {item}
            </button>
          ))}
        </nav>

        <main className="min-w-0 flex-1 space-y-4">
          {error && (
            <p role="alert" className="rounded-2xl border border-red-400/30 bg-red-500/10 p-4 text-sm text-red-200">
              {error}
            </p>
          )}
          {loading && <p className="text-sm text-zinc-400">Cargando…</p>}

          {tab === 'Resumen' && <Summary data={overview} />}
          {tab === 'Incidencias' && (
            <Incidents
              items={incidents}
              busy={loading}
              onAction={(id, status, note) =>
                void perform(() => adminApi.setIncidentStatus(activeKey, id, status, note), 'Incidencias')
              }
            />
          )}
          {tab === 'Tickets' && (
            <Tickets
              items={tickets}
              busy={loading}
              onReply={(id, message) => void perform(() => adminApi.replyTicket(activeKey, id, message), 'Tickets')}
              onClose={(id) => void perform(() => adminApi.closeTicket(activeKey, id), 'Tickets')}
            />
          )}
          {tab === 'Conductores' && <Drivers items={drivers} />}
          {tab === 'Pagos' && <Payments items={payments} reconciliation={reconciliation} />}
          {tab === 'Viajes' && <Trips items={trips} />}
          {tab === 'Auditoría' && <Audit items={audit} />}
        </main>
      </div>
    </div>
  );
}

function Summary({ data }: { data: Overview | null }) {
  if (!data) return <Empty text="Sin datos del resumen." />;
  const cards: Array<[string, string | number, string]> = [
    ['Incidencias abiertas', (data.incidents.OPEN ?? 0) + (data.incidents.TRIAGED ?? 0), 'Requieren revisión'],
    ['Tickets activos', (data.tickets.OPEN ?? 0) + (data.tickets.ANSWERED ?? 0), 'Soporte local'],
    ['Conductores', `${data.drivers.online} en línea`, `${data.drivers.total} registrados · ${data.drivers.approved} aprobados`],
    ['Viajes activos', data.trips.active, `${data.trips.completed} completados`],
    ['Pagos capturados', data.payments.captured, `${data.payments.total} registrados · ${data.payments.refunded} reembolsados`],
    ['Eventos de auditoría', data.auditEntries, 'Sin datos personales libres'],
  ];
  return (
    <div className="grid gap-4 sm:grid-cols-2 xl:grid-cols-3">
      {cards.map(([label, value, detail]) => (
        <section key={label} className="rounded-3xl border border-white/10 bg-zinc-900/60 p-5">
          <p className="text-xs uppercase tracking-widest text-zinc-500">{label}</p>
          <p className="mt-2 text-3xl font-semibold">{value}</p>
          <p className="mt-1 text-xs text-zinc-400">{detail}</p>
        </section>
      ))}
    </div>
  );
}

function Incidents({
  items,
  busy,
  onAction,
}: {
  items: Incident[];
  busy: boolean;
  onAction: (id: string, status: string, note?: string) => void;
}) {
  if (items.length === 0) return <Empty text="Sin incidencias registradas." />;
  return (
    <div className="space-y-3">
      {items.map((incident) => (
        <article key={incident.id} className="rounded-3xl border border-white/10 bg-zinc-900/60 p-5">
          <div className="flex flex-wrap items-center gap-2">
            <Pill tone={incident.severity === 'critical' || incident.severity === 'high' ? 'red' : 'neutral'}>
              {incident.category} · {incident.severity}
            </Pill>
            <Pill tone="blue">{incident.status}</Pill>
            {incident.tripId && <span className="text-xs text-zinc-500">viaje {incident.tripId.slice(0, 8)}…</span>}
            {incident.reporterRole && <span className="text-xs text-zinc-500">rol: {incident.reporterRole}</span>}
          </div>
          <p className="mt-3 text-sm leading-relaxed">{incident.description}</p>
          {incident.adminNote && <p className="mt-2 text-xs text-zinc-400">Nota: {incident.adminNote}</p>}
          <div className="mt-3 flex flex-wrap items-center gap-2">
            <span className="text-xs text-zinc-500">{shortDate(incident.createdAt)}</span>
            {incident.status !== 'RESOLVED' && incident.status !== 'DISMISSED' && (
              <>
                <ActionButton disabled={busy} onClick={() => onAction(incident.id, 'TRIAGED', 'En revisión local.')}>
                  En revisión
                </ActionButton>
                <ActionButton disabled={busy} onClick={() => onAction(incident.id, 'RESOLVED', 'Resuelto en laboratorio.')}>
                  Resolver
                </ActionButton>
                <ActionButton subtle disabled={busy} onClick={() => onAction(incident.id, 'DISMISSED')}>
                  Descartar
                </ActionButton>
              </>
            )}
          </div>
        </article>
      ))}
    </div>
  );
}

function Tickets({
  items,
  busy,
  onReply,
  onClose,
}: {
  items: Ticket[];
  busy: boolean;
  onReply: (id: string, message: string) => void;
  onClose: (id: string) => void;
}) {
  if (items.length === 0) return <Empty text="Sin tickets de soporte." />;
  return (
    <div className="space-y-3">
      {items.map((ticket) => (
        <TicketCard key={ticket.id} ticket={ticket} busy={busy} onReply={onReply} onClose={onClose} />
      ))}
    </div>
  );
}

function TicketCard({
  ticket,
  busy,
  onReply,
  onClose,
}: {
  ticket: Ticket;
  busy: boolean;
  onReply: (id: string, message: string) => void;
  onClose: (id: string) => void;
}) {
  const [reply, setReply] = useState('');
  return (
    <article className="rounded-3xl border border-white/10 bg-zinc-900/60 p-5">
      <div className="flex flex-wrap items-center justify-between gap-2">
        <h2 className="font-semibold">{ticket.subject}</h2>
        <Pill tone="blue">{ticket.status}</Pill>
      </div>
      <div className="mt-3 space-y-2">
        {ticket.messages.map((message) => (
          <p
            key={message.id}
            className={`max-w-[85%] rounded-2xl px-3 py-2 text-sm ${
              message.author === 'support' ? 'bg-blue-600/20 text-blue-100' : 'ml-auto bg-white/5 text-zinc-200'
            }`}
          >
            <span className="block text-[10px] uppercase tracking-wider opacity-60">
              {message.author === 'support' ? 'Soporte' : 'Usuario'} · {shortDate(message.at)}
            </span>
            {message.body}
          </p>
        ))}
      </div>
      {ticket.status !== 'CLOSED' && (
        <div className="mt-3 flex flex-col gap-2 sm:flex-row">
          <input
            value={reply}
            onChange={(event) => setReply(event.target.value)}
            placeholder="Respuesta de soporte"
            aria-label={`Respuesta al ticket ${ticket.subject}`}
            className="min-w-0 flex-1 rounded-2xl border border-white/10 bg-zinc-950 px-4 py-2 text-sm outline-none focus:border-blue-500"
          />
          <ActionButton
            disabled={busy || reply.trim().length < 4}
            onClick={() => {
              onReply(ticket.id, reply.trim());
              setReply('');
            }}
          >
            Responder
          </ActionButton>
          <ActionButton subtle disabled={busy} onClick={() => onClose(ticket.id)}>
            Cerrar
          </ActionButton>
        </div>
      )}
    </article>
  );
}

function Drivers({ items }: { items: DriverSummary[] }) {
  if (items.length === 0) return <Empty text="Sin conductores registrados en este laboratorio." />;
  return (
    <Table
      headers={['Conductor', 'Teléfono', 'Vehículo', 'Categoría', 'Verificación', 'Estado', 'Docs']}
      rows={items.map((driver) => [
        driver.name,
        driver.phoneMasked,
        driver.vehicle ?? 'Sin vehículo',
        driver.category ?? '—',
        driver.verification,
        driver.online ? 'En línea' : 'Desconectado',
        `${driver.documents}/3`,
      ])}
    />
  );
}

function Payments({
  items,
  reconciliation,
}: {
  items: PaymentSummary[];
  reconciliation: Reconciliation | null;
}) {
  return (
    <div className="space-y-4">
      {reconciliation && (
        <div className="grid gap-4 sm:grid-cols-3">
          <Metric label="Asientos" value={reconciliation.transactions} />
          <Metric label="Débitos = Créditos" value={money(reconciliation.debits)} />
          <Metric
            label="Conciliación"
            value={reconciliation.unbalanced.length === 0 ? 'Balanceada' : `${reconciliation.unbalanced.length} descuadres`}
          />
        </div>
      )}
      {items.length === 0 ? (
        <Empty text="Sin pagos sandbox registrados." />
      ) : (
        <Table
          headers={['Pago', 'Viaje', 'Método', 'Estado', 'Importe', 'Fecha']}
          rows={items.map((payment) => [
            `${payment.id.slice(0, 8)}…`,
            `${payment.tripId.slice(0, 8)}…`,
            payment.method,
            payment.status,
            money(payment.amountMinor),
            shortDate(payment.createdAt),
          ])}
        />
      )}
    </div>
  );
}

function Trips({ items }: { items: TripSummary[] }) {
  if (items.length === 0) return <Empty text="Sin viajes registrados." />;
  return (
    <Table
      headers={['Viaje', 'Estado', 'Categoría', 'Trayecto', 'Importe', 'Conductor', 'Creado']}
      rows={items.map((trip) => [
        `${trip.id.slice(0, 8)}…`,
        trip.status,
        trip.category,
        `${trip.originLabel} → ${trip.destinationLabel}`,
        money(trip.amountMinor),
        trip.driverAssigned ? 'Asignado' : 'Sin asignar',
        shortDate(trip.createdAt),
      ])}
    />
  );
}

function Audit({ items }: { items: AuditEntry[] }) {
  if (items.length === 0) return <Empty text="Sin eventos de auditoría." />;
  return (
    <Table
      headers={['Acción', 'Actor', 'Tipo', 'Objetivo', 'Fecha']}
      rows={items.map((entry) => [
        entry.action,
        `${entry.actor.slice(0, 10)}…`,
        entry.actorKind,
        entry.target ? `${entry.target.slice(0, 8)}…` : '—',
        shortDate(entry.at),
      ])}
    />
  );
}

function Table({ headers, rows }: { headers: string[]; rows: Array<Array<string | number>> }) {
  return (
    <div className="overflow-x-auto rounded-3xl border border-white/10 bg-zinc-900/60">
      <table className="min-w-full text-left text-sm">
        <thead className="border-b border-white/10 text-[11px] uppercase tracking-wider text-zinc-500">
          <tr>
            {headers.map((header) => (
              <th key={header} className="px-4 py-3 font-medium">
                {header}
              </th>
            ))}
          </tr>
        </thead>
        <tbody>
          {rows.map((row, index) => (
            <tr key={index} className="border-b border-white/5 last:border-0">
              {row.map((cell, cellIndex) => (
                <td key={cellIndex} className="max-w-[28rem] truncate px-4 py-3 text-zinc-300">
                  {cell}
                </td>
              ))}
            </tr>
          ))}
        </tbody>
      </table>
    </div>
  );
}

function Metric({ label, value }: { label: string; value: string | number }) {
  return (
    <div className="rounded-3xl border border-white/10 bg-zinc-900/60 p-5">
      <p className="text-xs uppercase tracking-widest text-zinc-500">{label}</p>
      <p className="mt-2 text-xl font-semibold">{value}</p>
    </div>
  );
}

function Pill({ children, tone = 'neutral' }: { children: ReactNode; tone?: 'neutral' | 'blue' | 'red' }) {
  const styles = {
    neutral: 'border-white/10 bg-white/5 text-zinc-300',
    blue: 'border-blue-400/30 bg-blue-500/10 text-blue-200',
    red: 'border-red-400/30 bg-red-500/10 text-red-200',
  }[tone];
  return <span className={`rounded-full border px-2.5 py-1 text-[11px] font-medium ${styles}`}>{children}</span>;
}

function ActionButton({
  children,
  onClick,
  disabled,
  subtle,
}: {
  children: ReactNode;
  onClick: () => void;
  disabled?: boolean;
  subtle?: boolean;
}) {
  return (
    <button
      onClick={onClick}
      disabled={disabled}
      className={`rounded-xl px-3 py-1.5 text-xs font-semibold transition disabled:opacity-40 ${
        subtle
          ? 'border border-white/10 text-zinc-400 hover:bg-white/5'
          : 'bg-blue-600 text-white hover:bg-blue-500'
      }`}
    >
      {children}
    </button>
  );
}

function Empty({ text }: { text: string }) {
  return (
    <div className="rounded-3xl border border-dashed border-white/10 p-8 text-center text-sm text-zinc-500">{text}</div>
  );
}
