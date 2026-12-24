import { BadRequestException, ConflictException } from '@nestjs/common';
import { randomUUID } from 'node:crypto';
import type { DatabaseSync } from 'node:sqlite';

export type LedgerDirection = 'debit' | 'credit';

export interface LedgerEntryInput {
  account: string;
  direction: LedgerDirection;
  amountMinor: number;
}

export interface LedgerMovement {
  transactionId: string;
  reference: string;
  kind: string;
  at: string;
  direction: LedgerDirection;
  amountMinor: number;
}

const ACCOUNT = /^[a-z][a-z0-9_:-]{2,90}$/;

/**
 * Minimal double-entry ledger. Every transaction must balance
 * (sum of debits equals sum of credits) and is unique by reference, which
 * makes retries idempotent. Amounts are integer MXN minor units.
 */
export class LedgerService {
  constructor(
    private readonly db: DatabaseSync,
    private readonly now: () => number = Date.now,
  ) {
    this.db.exec(`CREATE TABLE IF NOT EXISTS ledger_transactions(
        id TEXT PRIMARY KEY, reference TEXT NOT NULL UNIQUE, kind TEXT NOT NULL,
        created INTEGER NOT NULL);
      CREATE TABLE IF NOT EXISTS ledger_entries(
        id TEXT PRIMARY KEY, transaction_id TEXT NOT NULL REFERENCES ledger_transactions(id) ON DELETE CASCADE,
        account TEXT NOT NULL, direction TEXT NOT NULL CHECK(direction IN ('debit','credit')),
        amount INTEGER NOT NULL CHECK(amount > 0), created INTEGER NOT NULL);
      CREATE INDEX IF NOT EXISTS ledger_entries_account ON ledger_entries(account, created);`);
  }

  private validate(entries: LedgerEntryInput[]): void {
    if (!Array.isArray(entries) || entries.length < 2 || entries.length > 20)
      throw new BadRequestException('Un asiento requiere al menos dos partidas.');
    let debits = 0, credits = 0;
    for (const entry of entries) {
      if (!ACCOUNT.test(entry.account))
        throw new BadRequestException('Cuenta contable inválida.');
      if (!Number.isSafeInteger(entry.amountMinor) || entry.amountMinor <= 0)
        throw new BadRequestException('Importe contable inválido.');
      if (entry.direction === 'debit') debits += entry.amountMinor;
      else if (entry.direction === 'credit') credits += entry.amountMinor;
      else throw new BadRequestException('Dirección contable inválida.');
      if (!Number.isSafeInteger(debits) || !Number.isSafeInteger(credits))
        throw new BadRequestException('Importe contable fuera de rango.');
    }
    if (debits !== credits)
      throw new BadRequestException('El asiento no está balanceado.');
    if (debits === 0) throw new BadRequestException('El asiento está vacío.');
  }

  /** Posts a balanced transaction once per reference and returns the existing one on retry. */
  post(reference: string, kind: string, entries: LedgerEntryInput[]): { id: string; created: boolean } {
    if (typeof reference !== 'string' || reference.length < 3 || reference.length > 120)
      throw new BadRequestException('Referencia contable inválida.');
    const existing = this.db
      .prepare('SELECT id FROM ledger_transactions WHERE reference=?')
      .get(reference) as { id: string } | undefined;
    if (existing) return { id: existing.id, created: false };
    this.validate(entries);
    const id = randomUUID();
    this.db.exec('BEGIN IMMEDIATE');
    try {
      this.db
        .prepare('INSERT INTO ledger_transactions(id,reference,kind,created)VALUES(?,?,?,?)')
        .run(id, reference, kind, this.now());
      const insert = this.db.prepare(
        'INSERT INTO ledger_entries(id,transaction_id,account,direction,amount,created)VALUES(?,?,?,?,?,?)',
      );
      for (const entry of entries)
        insert.run(randomUUID(), id, entry.account, entry.direction, entry.amountMinor, this.now());
      this.db.exec('COMMIT');
    } catch (error) {
      if (this.db.isTransaction) this.db.exec('ROLLBACK');
      throw error;
    }
    return { id, created: true };
  }

  /** Liability convention: credits increase an account, debits decrease it. */
  balance(account: string): number {
    const row = this.db
      .prepare(
        "SELECT COALESCE(SUM(CASE direction WHEN 'credit' THEN amount ELSE -amount END),0) AS n FROM ledger_entries WHERE account=?",
      )
      .get(account) as { n: number };
    return row.n;
  }

  movements(account: string, limit = 50): LedgerMovement[] {
    const rows = this.db
      .prepare(
        `SELECT e.transaction_id,e.direction,e.amount,e.created,t.reference,t.kind
         FROM ledger_entries e JOIN ledger_transactions t ON t.id=e.transaction_id
         WHERE e.account=? ORDER BY e.created DESC, e.rowid DESC LIMIT ?`,
      )
      .all(account, limit) as Array<{
      transaction_id: string; direction: LedgerDirection; amount: number; created: number; reference: string; kind: string;
    }>;
    return rows.map((row) => ({
      transactionId: row.transaction_id,
      reference: row.reference,
      kind: row.kind,
      at: new Date(row.created).toISOString(),
      direction: row.direction,
      amountMinor: row.amount,
    }));
  }

  /** Reconciliation view: every transaction must have equal debits and credits. */
  reconcile(): { transactions: number; debits: number; credits: number; unbalanced: string[] } {
    const totals = this.db
      .prepare(
        `SELECT COUNT(DISTINCT t.id) AS transactions,
           COALESCE(SUM(CASE e.direction WHEN 'debit' THEN e.amount ELSE 0 END),0) AS debits,
           COALESCE(SUM(CASE e.direction WHEN 'credit' THEN e.amount ELSE 0 END),0) AS credits
         FROM ledger_transactions t JOIN ledger_entries e ON e.transaction_id=t.id`,
      )
      .get() as { transactions: number; debits: number; credits: number };
    const unbalanced = (
      this.db
        .prepare(
          `SELECT t.reference AS reference FROM ledger_transactions t JOIN ledger_entries e ON e.transaction_id=t.id
           GROUP BY t.id HAVING SUM(CASE e.direction WHEN 'debit' THEN e.amount ELSE -e.amount END) <> 0`,
        )
        .all() as Array<{ reference: string }>
    ).map((row) => row.reference);
    return { ...totals, unbalanced };
  }

  ensureNoOverdraft(account: string, amountMinor: number): void {
    if (this.balance(account) < amountMinor)
      throw new ConflictException('Saldo insuficiente para esta operación de sandbox.');
  }
}
