import { randomUUID } from 'node:crypto';

/**
 * In-process pub/sub for the loopback sandbox. A production deployment would
 * use Redis (or another broker) for fan-out; this lab uses one API process.
 */
export interface RealtimeEvent {
  id: string;
  /** Monotonic per hub. Clients ignore events whose seq they already applied. */
  seq: number;
  type: string;
  at: string;
  tripId?: string;
  payload?: Record<string, unknown>;
}

export type RealtimeListener = (event: RealtimeEvent) => void;

export class RealtimeHub {
  private seq = 0;
  private readonly listeners = new Map<string, Set<RealtimeListener>>();

  subscribe(owner: string, listener: RealtimeListener): () => void {
    let set = this.listeners.get(owner);
    if (!set) {
      set = new Set();
      this.listeners.set(owner, set);
    }
    set.add(listener);
    return () => {
      set!.delete(listener);
      if (set!.size === 0) this.listeners.delete(owner);
    };
  }

  get currentSeq(): number {
    return this.seq;
  }

  /** Publishes one event to each distinct owner. Owners are opaque session hashes, never shown to clients. */
  publish(
    owners: Array<string | null | undefined>,
    event: { type: string; tripId?: string; payload?: Record<string, unknown> },
  ): RealtimeEvent {
    const full: RealtimeEvent = {
      id: randomUUID(),
      seq: ++this.seq,
      type: event.type,
      at: new Date().toISOString(),
      ...(event.tripId ? { tripId: event.tripId } : {}),
      ...(event.payload ? { payload: event.payload } : {}),
    };
    for (const owner of new Set(owners.filter((value): value is string => !!value))) {
      for (const listener of this.listeners.get(owner) ?? []) {
        try {
          listener(full);
        } catch {
          /* A broken socket must not stop delivery to the other listeners. */
        }
      }
    }
    return full;
  }
}
