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
  private flushing: boolean = false;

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
      const arr: OfflineDraft[] = Array.isArray(parsed) ? parsed : [];
      const valid: OfflineDraft[] = [];
      for (let i = 0; i < arr.length; i++) {
        const it = arr[i];
        if (typeof it.unitId === 'string' && it.unitId.length > 0) {
          valid.push(it);
        }
      }
      this.items = valid;
    } catch {
      this.items = [];
    }
  }

  private saveIndex(): void {
    const tmpPath = `${this.indexFile}.tmp`;
    const f = fs.openSync(tmpPath, fs.OpenMode.CREATE | fs.OpenMode.TRUNC | fs.OpenMode.WRITE_ONLY);
    try {
      fs.writeSync(f.fd, JSON.stringify(this.items));
    } finally {
      fs.closeSync(f);
    }
    fs.renameSync(tmpPath, this.indexFile);
  }

  list(): OfflineDraft[] {
    return this.items.slice();
  }

  count(): number {
    return this.items.length;
  }

  enqueueNote(
    projectId: string,
    projectName: string,
    unitId: string,
    unitTitle: string,
    content: string,
    errMsg: string = ''
  ): OfflineDraft {
    const draft: OfflineDraft = {
      id: util.generateRandomUUID(false),
      kind: 'note',
      projectId,
      projectName,
      unitId,
      unitTitle,
      content,
      filePath: '',
      fileName: '',
      mimeType: '',
      createdAt: Date.now(),
      lastError: errMsg,
    };
    this.items.push(draft);
    this.saveIndex();
    return draft;
  }

  enqueuePhoto(
    projectId: string,
    projectName: string,
    unitId: string,
    unitTitle: string,
    filePath: string,
    fileName: string,
    mimeType: string = 'image/jpeg',
    errMsg: string = ''
  ): OfflineDraft {
    const draft: OfflineDraft = {
      id: util.generateRandomUUID(false),
      kind: 'photo',
      projectId,
      projectName,
      unitId,
      unitTitle,
      content: '',
      filePath,
      fileName,
      mimeType,
      createdAt: Date.now(),
      lastError: errMsg,
    };
    this.items.push(draft);
    this.saveIndex();
    return draft;
  }

  remove(id: string): boolean {
    let idx = -1;
    for (let i = 0; i < this.items.length; i++) {
      if (this.items[i].id === id) {
        idx = i;
        break;
      }
    }
    if (idx < 0) {
      return false;
    }
    const it = this.items[idx];
    if (it.kind === 'photo' && it.filePath.length > 0) {
      try {
        if (fs.accessSync(it.filePath)) {
          fs.unlinkSync(it.filePath);
        }
      } catch {
        // 清理本地缓存失败不影响索引移除
      }
    }
    this.items.splice(idx, 1);
    this.saveIndex();
    return true;
  }

  getSandboxPhotoPath(ext: string = '.jpg'): string {
    const id = util.generateRandomUUID(false).replace(/-/g, '').substring(0, 12);
    return `${this.queueDir}/photo_${Date.now()}_${id}${ext}`;
  }

  private removeCurrentById(id: string): void {
    for (let i = 0; i < this.items.length; i++) {
      if (this.items[i].id === id) {
        this.items.splice(i, 1);
        break;
      }
    }
    this.saveIndex();
  }

  private updateCurrentError(id: string, message: string): void {
    for (let i = 0; i < this.items.length; i++) {
      if (this.items[i].id === id) {
        this.items[i].lastError = message;
        break;
      }
    }
    this.saveIndex();
  }

  async flushAll(): Promise<FlushResult> {
    if (this.flushing) {
      return { sent: 0, failed: 0, remaining: this.items.length };
    }
    this.flushing = true;
    const api = ApiClient.getInstance();
    const snapshot = this.items.slice();
    let sent = 0;
    let failed = 0;

    try {
      for (let i = 0; i < snapshot.length; i++) {
        const it = snapshot[i];
        if (it.kind === 'note') {
          try {
            await api.uploadInboxText(it.unitId, it.content);
            this.removeCurrentById(it.id);
            sent += 1;
          } catch (e) {
            const err = e as Error;
            this.updateCurrentError(it.id, err.message ? err.message : '网络异常');
            failed += 1;
          }
          continue;
        }

        let photoExists = false;
        if (it.filePath.length > 0) {
          try {
            photoExists = fs.accessSync(it.filePath);
          } catch {
            photoExists = false;
          }
        }
        if (!photoExists) {
          this.updateCurrentError(it.id, '本地照片文件已丢失，请删除后重拍');
          failed += 1;
          continue;
        }

        try {
          const mime = it.mimeType.length > 0 ? it.mimeType : 'image/jpeg';
          await api.uploadInboxFile(it.unitId, it.fileName, it.filePath, mime);
          try {
            fs.unlinkSync(it.filePath);
          } catch {
            // 清理临时缓存失败不影响结果
          }
          this.removeCurrentById(it.id);
          sent += 1;
        } catch (e) {
          const err = e as Error;
          this.updateCurrentError(it.id, err.message ? err.message : '网络异常');
          failed += 1;
        }
      }
    } finally {
      this.flushing = false;
    }
    return { sent, failed, remaining: this.items.length };
  }
}
