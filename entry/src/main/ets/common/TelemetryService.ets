import { ApiClient } from './ApiClient';
import { ClientEvent, LogEntry } from './Models';

const MAX_BUFFER = 50;

/**
 * 脱敏日志自动上报 + 飞书/审阅提醒轮询（复用服务端 /api/client/*）。
 */
export class TelemetryService {
  private static instance: TelemetryService | null = null;
  private buffer: LogEntry[] = [];
  private pollTimer: number = -1;
  private onEvents: ((events: ClientEvent[]) => void) | null = null;

  static getInstance(): TelemetryService {
    if (TelemetryService.instance === null) {
      TelemetryService.instance = new TelemetryService();
    }
    return TelemetryService.instance;
  }

  private sanitize(msg: string): string {
    return msg
      .replace(/x-token["']?\s*[:=]\s*["']?[^\s"',]+/gi, 'x-token=***')
      .replace(/1[3-9]\d{9}/g, '1**********')
      .substring(0, 400);
  }

  log(level: 'info' | 'warn' | 'error', tag: string, message: string): void {
    this.buffer.push({
      level,
      tag,
      message: this.sanitize(message),
      ts: Date.now(),
    });
    if (this.buffer.length > MAX_BUFFER) {
      this.buffer.splice(0, this.buffer.length - MAX_BUFFER);
    }
    if (level === 'error' || this.buffer.length >= 10) {
      this.flush();
    }
  }

  flush(): void {
    if (this.buffer.length === 0) {
      return;
    }
    const batch = this.buffer.splice(0, this.buffer.length);
    ApiClient.getInstance().uploadClientLogs(batch).catch(() => {
      // 上报失败静默丢弃，避免日志风暴
    });
  }

  startPolling(cb: (events: ClientEvent[]) => void, intervalMs: number = 30000): void {
    this.stopPolling();
    this.onEvents = cb;
    this.pollTimer = setInterval(() => {
      ApiClient.getInstance().pollClientEvents().then((events) => {
        if (events.length > 0 && this.onEvents !== null) {
          this.onEvents(events);
        }
      }).catch(() => {});
    }, intervalMs);
  }

  stopPolling(): void {
    if (this.pollTimer !== -1) {
      clearInterval(this.pollTimer);
      this.pollTimer = -1;
    }
  }
}
