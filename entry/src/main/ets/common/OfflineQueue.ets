import { common } from '@kit.AbilityKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { util } from '@kit.ArkTS';
import { ApiClient } from './ApiClient';
import { OfflineDraft } from './Models';

export interface FlushResult {
  sent: number;
  failed: number;
  remaining: number;
}

/**
 * 弱网 / 断网离线草稿队列：照片与现场速记先落盘应用沙箱，恢复网络一键/自动续传。
 */
export class OfflineQueue {
  private static instance: OfflineQueue | null = null;
  private queueDir: string = '';
  private indexFile: string = '';
  private items: OfflineDraft[] = [];

  static getInstance(): OfflineQueue {
    if (OfflineQueue.instance === null) {
      OfflineQueue.instance = new OfflineQueue();
    }
    return OfflineQueue.instance;
  }

  async init(context: common.Context): Promise<void> {
    this.queueDir = `${context.filesDir}/offline_queue`;
    this.indexFile = `${this.queueDir}/index.json`;
    if (!fs.accessSync(this.queueDir)) {
      fs.mkdirSync(this.queueDir, true);
    }
    this.loadIndex();
  }

  private loadIndex(): void {
    try {
      if (!fs.accessSync(this.indexFile)) {
        this.items = [];
        return;
      }
      const raw = fs.readTextSync(this.indexFile);
      const parsed = JSON.parse(raw) as OfflineDraft[];
      this.items = Array.isArray(parsed) ? parsed : [];
    } catch {
      this.items = [];
    }
  }

  private saveIndex(): void {
    const f = fs.openSync(this.indexFile, fs.OpenMode.CREATE | fs.OpenMode.TRUNC | fs.OpenMode.WRITE_ONLY);
    try {
      fs.writeSync(f.fd, JSON.stringify(this.items));
    } finally {
      fs.closeSync(f);
    }
  }

  list(): OfflineDraft[] {
    return this.items.slice();
  }

  count(): number {
    return this.items.length;
  }

  enqueueNote(project: string, activity: string, content: string, errMsg: string = ''): OfflineDraft {
    const draft: OfflineDraft = {
      id: util.generateRandomUUID(false),
      kind: 'note',
      project,
      activity,
      content,
      filePath: '',
      fileName: '',
      shotDate: '',
      createdAt: Date.now(),
      lastError: errMsg,
    };
    this.items.push(draft);
    this.saveIndex();
    return draft;
  }

  enqueuePhoto(
    project: string,
    activity: string,
    filePath: string,
    fileName: string,
    shotDate: string,
    errMsg: string = ''
  ): OfflineDraft {
    const draft: OfflineDraft = {
      id: util.generateRandomUUID(false),
      kind: 'photo',
      project,
      activity,
      content: '',
      filePath,
      fileName,
      shotDate,
      createdAt: Date.now(),
      lastError: errMsg,
    };
    this.items.push(draft);
    this.saveIndex();
    return draft;
  }

  getSandboxPhotoPath(ext: string = '.jpg'): string {
    const id = util.generateRandomUUID(false).replace(/-/g, '').substring(0, 12);
    return `${this.queueDir}/photo_${Date.now()}_${id}${ext}`;
  }

  async flushAll(): Promise<FlushResult> {
    const api = ApiClient.getInstance();
    const keep: OfflineDraft[] = [];
    let sent = 0;
    let failed = 0;

    for (let i = 0; i < this.items.length; i++) {
      const it = this.items[i];
      try {
        if (it.kind === 'note') {
          await api.addFieldNote(it.project, it.activity, it.content, 'harmony_voice');
        } else if (it.kind === 'photo' && it.filePath.length > 0 && fs.accessSync(it.filePath)) {
          await api.uploadPhotoFile(it.project, it.activity, it.fileName, it.filePath, it.shotDate);
          try {
            fs.unlinkSync(it.filePath);
          } catch {
            // 清理临时缓存失败不影响结果
          }
        }
        sent += 1;
      } catch (e) {
        failed += 1;
        const err = e as Error;
        it.lastError = err.message ? err.message : '网络异常';
        keep.push(it);
      }
    }

    this.items = keep;
    this.saveIndex();
    return { sent, failed, remaining: keep.length };
  }
}
