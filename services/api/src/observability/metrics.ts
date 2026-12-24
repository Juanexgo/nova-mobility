import { Injectable } from '@nestjs/common';

const escape = (value: string) =>
  value.replace(/\\/g, '\\\\').replace(/"/g, '\\"').replace(/\n/g, '\\n');

/**
 * In-process Prometheus-style metrics for the local sandbox API.
 * Labels are limited to HTTP method and status: never sessions, queries,
 * coordinates, tokens or any user-provided value.
 */
@Injectable()
export class Metrics {
  private readonly startedAt = Date.now();
  private readonly requests = new Map<string, number>();
  private durationSum = 0;
  private durationCount = 0;

  observe(method: string, status: number, seconds: number): void {
    if (!Number.isFinite(seconds) || seconds < 0) return;
    const key = `${method}|${status}`;
    this.requests.set(key, (this.requests.get(key) ?? 0) + 1);
    this.durationSum += seconds;
    this.durationCount += 1;
  }

  render(): string {
    const lines = [
      '# HELP nova_http_requests_total Total HTTP requests handled by the local sandbox API.',
      '# TYPE nova_http_requests_total counter',
    ];
    for (const [key, count] of [...this.requests.entries()].sort()) {
      const [method, status] = key.split('|');
      lines.push(
        `nova_http_requests_total{method="${escape(method)}",status="${escape(status)}"} ${count}`,
      );
    }
    lines.push(
      '# HELP nova_http_request_duration_seconds HTTP request duration in seconds.',
      '# TYPE nova_http_request_duration_seconds summary',
      `nova_http_request_duration_seconds_sum ${this.durationSum.toFixed(6)}`,
      `nova_http_request_duration_seconds_count ${this.durationCount}`,
      '# HELP nova_process_uptime_seconds API process uptime in seconds.',
      '# TYPE nova_process_uptime_seconds gauge',
      `nova_process_uptime_seconds ${((Date.now() - this.startedAt) / 1000).toFixed(3)}`,
      '',
    );
    return lines.join('\n');
  }
}
