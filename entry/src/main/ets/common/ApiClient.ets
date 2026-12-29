import { http } from '@kit.NetworkKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { AppConfig } from './AppConfig';
import {
  AssetItem,
  ClientEvent,
  CreateUnitResp,
  DashboardData,
  DeleteAssetResp,
  FactsPatchResp,
  InboxUploadResp,
  LogEntry,
  LoginResp,
  PersonItem,
  ProjectListResp,
  ProjectSummary,
  ServiceUnit,
  UnitFactsPatch,
  UnitWorkspace,
} from './Models';

export class ApiError extends Error {
  status: number;
  constructor(status: number, message: string) {
    super(message);
    this.status = status;
  }
}

interface ErrorDetail {
  message?: string;
}

interface JsonMap {
  detail?: string;
  error?: ErrorDetail;
  text?: string;
  events?: ClientEvent[];
  items?: ClientEvent[];
}

interface UnitListResp {
  items: ServiceUnit[];
}

interface PeopleListResp {
  items: PersonItem[];
}

interface RevealResp {
  phone?: string;
}

interface LoginBody {
  username: string;
  password: string;
  client_type: string;
  device_id: string;
}

interface CreateUnitBody {
  title: string;
  unit_kind: string;
}

interface InboxTextBody {
  raw_text: string;
  auto_apply: boolean;
}

interface AssetTagsBody {
  matched_items: string[];
}

interface WorkflowBody {
  action: string;
  comment: string;
}

interface PersonNoteBody {
  content: string;
}

interface ClientLogsBody {
  client_id: string;
  app_version: string;
  os_info: string;
  entries: LogEntry[];
}

/**
 * 统一 HTTP 客户端：自动拼接 /sw-api 与 x-token，401 自动清理登录态并触发回登录回调。
 */
export class ApiClient {
  private static instance: ApiClient | null = null;
  private onUnauthorized: (() => void) | null = null;
  private handlingUnauthorized: boolean = false;

  static getInstance(): ApiClient {
    if (ApiClient.instance === null) {
      ApiClient.instance = new ApiClient();
    }
    return ApiClient.instance;
  }

  setUnauthorizedHandler(cb: (() => void) | null): void {
    this.onUnauthorized = cb;
  }

  private async handleUnauthorized(): Promise<void> {
    if (this.handlingUnauthorized) {
      return;
    }
    this.handlingUnauthorized = true;
    try {
      await AppConfig.getInstance().clearSession();
      if (this.onUnauthorized !== null) {
        this.onUnauthorized();
      }
    } catch {
      // 清理会话异常时仍继续通知上层
    }
  }

  private buildHeaders(contentType: string = 'application/json'): Record<string, string> {
    const cfg = AppConfig.getInstance();
    const headers: Record<string, string> = {
      'Content-Type': contentType,
    };
    if (cfg.token.length > 0) {
      headers['x-token'] = cfg.token;
    }
    return headers;
  }

  private async request<T>(
    method: http.RequestMethod,
    path: string,
    body?: object,
    timeoutMs: number = 30000,
    authRequired: boolean = true
  ): Promise<T> {
    const cfg = AppConfig.getInstance();
    const url = `${cfg.apiRoot()}${path}`;
    const req = http.createHttp();
    try {
      const opts: http.HttpRequestOptions = {
        method,
        header: this.buildHeaders('application/json'),
        expectDataType: http.HttpDataType.STRING,
        connectTimeout: 10000,
        readTimeout: timeoutMs,
      };
      if (body !== undefined) {
        opts.extraData = JSON.stringify(body);
      }
      const resp = await req.request(url, opts);
      const raw = typeof resp.result === 'string' ? resp.result : '';
      if (resp.responseCode === 401 && authRequired) {
        await this.handleUnauthorized();
        throw new ApiError(401, '登录已过期，请重新登录');
      }
      if (resp.responseCode >= 400) {
        let msg = `请求失败 (${resp.responseCode})`;
        try {
          const errObj = JSON.parse(raw) as JsonMap;
          if (errObj.detail && errObj.detail.length > 0) {
            msg = errObj.detail;
          } else if (errObj.error && errObj.error.message) {
            msg = errObj.error.message;
          }
        } catch {
          if (raw.length > 0 && raw.length < 180) {
            msg = raw;
          }
        }
        throw new ApiError(resp.responseCode, msg);
      }
      if (raw.length === 0) {
        return JSON.parse('{}') as T;
      }
      try {
        return JSON.parse(raw) as T;
      } catch {
        throw new ApiError(resp.responseCode, '服务端返回非 JSON 数据');
      }
    } finally {
      req.destroy();
    }
  }

  private async uploadMultipart<T>(
    path: string,
    fields: Array<http.MultiFormData>,
    timeoutMs: number = 60000
  ): Promise<T> {
    const cfg = AppConfig.getInstance();
    const url = `${cfg.apiRoot()}${path}`;
    const req = http.createHttp();
    try {
      const headers: Record<string, string> = {
        'Content-Type': 'multipart/form-data',
      };
      if (cfg.token.length > 0) {
        headers['x-token'] = cfg.token;
      }
      const resp = await req.request(url, {
        method: http.RequestMethod.POST,
        header: headers,
        multiFormDataList: fields,
        expectDataType: http.HttpDataType.STRING,
        connectTimeout: 15000,
        readTimeout: timeoutMs,
      });
      const raw = typeof resp.result === 'string' ? resp.result : '';
      if (resp.responseCode === 401) {
        await this.handleUnauthorized();
        throw new ApiError(401, '登录已过期，请重新登录');
      }
      if (resp.responseCode >= 400) {
        throw new ApiError(resp.responseCode, raw.length > 0 && raw.length < 200 ? raw : `上传失败 (${resp.responseCode})`);
      }
      if (raw.length === 0) {
        return JSON.parse('{}') as T;
      }
      try {
        return JSON.parse(raw) as T;
      } catch {
        throw new ApiError(resp.responseCode, '服务端返回非 JSON 数据');
      }
    } finally {
      req.destroy();
    }
  }

  async login(username: string, password: string): Promise<LoginResp> {
    const cfg = AppConfig.getInstance();
    const payload: LoginBody = {
      username,
      password,
      client_type: 'harmony',
      device_id: cfg.clientId,
    };
    const res = await this.request<LoginResp>(http.RequestMethod.POST, '/api/login', payload, 15000, false);
    this.handlingUnauthorized = false;
    return res;
  }

  async logout(): Promise<void> {
    try {
      const body: Record<string, string> = {};
      await this.request<object>(http.RequestMethod.POST, '/api/logout', body, 8000, false);
    } catch {
      // 忽略网络错误，始终清理本地会话
    }
    await AppConfig.getInstance().clearSession();
  }

  async getDashboard(): Promise<DashboardData> {
    return this.request<DashboardData>(http.RequestMethod.GET, '/api/v7/dashboard');
  }

  async listProjects(): Promise<ProjectSummary[]> {
    const res = await this.request<ProjectListResp>(http.RequestMethod.GET, '/api/v7/projects');
    if (Array.isArray(res.items)) {
      return res.items;
    }
    return [];
  }

  async listUnits(projectId: string): Promise<ServiceUnit[]> {
    const ep = encodeURIComponent(projectId);
    const res = await this.request<UnitListResp>(http.RequestMethod.GET, `/api/v7/projects/${ep}/units`);
    if (Array.isArray(res.items)) {
      return res.items;
    }
    return [];
  }

  async createUnit(
    projectId: string,
    title: string,
    unitKind: string = 'activity'
  ): Promise<ServiceUnit | null> {
    const ep = encodeURIComponent(projectId);
    const body: CreateUnitBody = { title, unit_kind: unitKind };
    const res = await this.request<CreateUnitResp>(
      http.RequestMethod.POST,
      `/api/v7/projects/${ep}/units`,
      body
    );
    return res.unit !== undefined && res.unit !== null ? res.unit : null;
  }

  async getUnitWorkspace(unitId: string): Promise<UnitWorkspace> {
    const eu = encodeURIComponent(unitId);
    return this.request<UnitWorkspace>(http.RequestMethod.GET, `/api/v7/units/${eu}`);
  }

  async patchUnitFacts(unitId: string, patch: UnitFactsPatch): Promise<FactsPatchResp> {
    const eu = encodeURIComponent(unitId);
    return this.request<FactsPatchResp>(
      http.RequestMethod.PUT,
      `/api/v7/units/${eu}/facts`,
      patch
    );
  }

  async uploadInboxFile(
    unitId: string,
    fileName: string,
    filePath: string,
    mimeType: string = 'image/jpeg'
  ): Promise<InboxUploadResp> {
    const eu = encodeURIComponent(unitId);
    const fields: Array<http.MultiFormData> = [
      { name: 'auto_apply', contentType: 'text/plain', data: 'true' },
      {
        name: 'files',
        contentType: mimeType,
        remoteFileName: fileName,
        filePath,
      },
    ];
    return this.uploadMultipart<InboxUploadResp>(`/api/v7/units/${eu}/inbox`, fields, 90000);
  }

  async uploadInboxText(unitId: string, rawText: string): Promise<InboxUploadResp> {
    const eu = encodeURIComponent(unitId);
    const body: InboxTextBody = { raw_text: rawText, auto_apply: true };
    return this.request<InboxUploadResp>(
      http.RequestMethod.POST,
      `/api/v7/units/${eu}/inbox`,
      body
    );
  }

  async updateAssetTags(assetId: string, matchedItems: string[]): Promise<AssetItem> {
    const ea = encodeURIComponent(assetId);
    const body: AssetTagsBody = { matched_items: matchedItems };
    return this.request<AssetItem>(
      http.RequestMethod.PUT,
      `/api/v7/assets/${ea}/tags`,
      body
    );
  }

  async deleteUnitAsset(unitId: string, assetId: string): Promise<DeleteAssetResp> {
    const eu = encodeURIComponent(unitId);
    const ea = encodeURIComponent(assetId);
    return this.request<DeleteAssetResp>(
      http.RequestMethod.DELETE,
      `/api/v7/units/${eu}/assets/${ea}`
    );
  }

  async workflowApprove(unitId: string, comment: string = '鸿蒙端审阅通过'): Promise<object> {
    const eu = encodeURIComponent(unitId);
    const body: WorkflowBody = { action: 'approve', comment };
    return this.request<object>(
      http.RequestMethod.POST,
      `/api/v7/units/${eu}/workflow`,
      body
    );
  }

  async downloadPreviewToCache(assetId: string, cacheDir: string): Promise<string> {
    const cfg = AppConfig.getInstance();
    const safeId = assetId.replace(/[^a-zA-Z0-9_-]/g, '_');
    if (safeId.length === 0 || /^_+$/.test(safeId)) {
      throw new ApiError(400, '非法资产 ID');
    }
    const cachePath = `${cacheDir}/prev_${safeId}.jpg`;
    try {
      if (fs.accessSync(cachePath)) {
        return cachePath;
      }
    } catch {
      // 缓存不存在，继续下载
    }
    try {
      if (!fs.accessSync(cacheDir)) {
        fs.mkdirSync(cacheDir, true);
      }
    } catch {
      // 缓存目录已存在
    }
    const url = `${cfg.apiRoot()}/api/v7/assets/${encodeURIComponent(assetId)}/preview`;
    const req = http.createHttp();
    try {
      const headers: Record<string, string> = { 'x-token': cfg.token };
      const opts: http.HttpRequestOptions = {
        method: http.RequestMethod.GET,
        header: headers,
        expectDataType: http.HttpDataType.ARRAY_BUFFER,
        connectTimeout: 10000,
        readTimeout: 30000,
      };
      const resp = await req.request(url, opts);
      if (resp.responseCode === 401) {
        await this.handleUnauthorized();
        throw new ApiError(401, '登录已过期，请重新登录');
      }
      if (resp.responseCode >= 400) {
        throw new ApiError(resp.responseCode, `预览下载失败 (${resp.responseCode})`);
      }
      if (!(resp.result instanceof ArrayBuffer)) {
        throw new ApiError(500, '预览数据格式异常');
      }
      const data: ArrayBuffer = resp.result;
      if (data.byteLength <= 0) {
        throw new ApiError(500, '预览数据为空');
      }
      const tmpPath = `${cachePath}.tmp`;
      try {
        const f = fs.openSync(tmpPath, fs.OpenMode.CREATE | fs.OpenMode.TRUNC | fs.OpenMode.WRITE_ONLY);
        try {
          fs.writeSync(f.fd, data);
        } finally {
          fs.closeSync(f);
        }
        fs.renameSync(tmpPath, cachePath);
      } catch (e) {
        try {
          if (fs.accessSync(tmpPath)) {
            fs.unlinkSync(tmpPath);
          }
        } catch {
          // 清理临时文件失败忽略
        }
        throw e;
      }
      this.prunePreviewCache(cacheDir, 80);
      return cachePath;
    } finally {
      req.destroy();
    }
  }

  private prunePreviewCache(cacheDir: string, maxCount: number): void {
    try {
      const names = fs.listFileSync(cacheDir);
      const previews: string[] = [];
      for (let i = 0; i < names.length; i++) {
        const name = names[i];
        if (name.startsWith('prev_') && name.endsWith('.jpg')) {
          previews.push(name);
        }
      }
      if (previews.length <= maxCount) {
        return;
      }
      const times: Map<string, number> = new Map<string, number>();
      for (let i = 0; i < previews.length; i++) {
        const full = `${cacheDir}/${previews[i]}`;
        try {
          const st = fs.statSync(full);
          times.set(previews[i], st.mtime);
        } catch {
          times.set(previews[i], 0);
        }
      }
      previews.sort((a: string, b: string) => {
        const ta = times.get(a);
        const tb = times.get(b);
        const va = ta !== undefined ? ta : 0;
        const vb = tb !== undefined ? tb : 0;
        return va - vb;
      });
      const removeCount = previews.length - maxCount;
      for (let i = 0; i < removeCount; i++) {
        try {
          fs.unlinkSync(`${cacheDir}/${previews[i]}`);
        } catch {
          // 忽略单个文件删除失败
        }
      }
    } catch {
      // 缓存淘汰失败不影响主流程
    }
  }

  async transcribeAudioFile(fileName: string, filePath: string): Promise<string> {
    const fields: Array<http.MultiFormData> = [
      { name: 'language', contentType: 'text/plain', data: 'zh' },
      {
        name: 'file',
        contentType: 'audio/mp4',
        remoteFileName: fileName,
        filePath,
      },
    ];
    const res = await this.uploadMultipart<JsonMap>('/api/sw/transcribe', fields, 60000);
    return res.text ? res.text.trim() : '';
  }

  async listPeople(query: string = '', followDue: boolean = false): Promise<PersonItem[]> {
    const params: string[] = ['limit=50'];
    if (query.trim().length > 0) {
      params.push(`q=${encodeURIComponent(query.trim())}`);
    }
    if (followDue) {
      params.push('follow_due=true');
    }
    const res = await this.request<PeopleListResp>(
      http.RequestMethod.GET,
      `/api/people?${params.join('&')}`
    );
    if (Array.isArray(res.items)) {
      return res.items;
    }
    return [];
  }

  async revealPersonPhone(personId: number): Promise<string> {
    const body: Record<string, string> = {};
    const res = await this.request<RevealResp>(
      http.RequestMethod.POST,
      `/api/people/${personId}/reveal`,
      body
    );
    return res.phone ? res.phone : '';
  }

  async addPersonNote(personId: number, content: string): Promise<object> {
    const body: PersonNoteBody = { content };
    return this.request<object>(http.RequestMethod.POST, `/api/people/${personId}/notes`, body);
  }

  async uploadClientLogs(entries: LogEntry[]): Promise<void> {
    const cfg = AppConfig.getInstance();
    if (!cfg.hasSession() || entries.length === 0) {
      return;
    }
    const body: ClientLogsBody = {
      client_id: cfg.clientId,
      app_version: '0.2.0',
      os_info: 'harmonyos-arm64',
      entries,
    };
    await this.request<object>(
      http.RequestMethod.POST,
      '/api/client/logs',
      body,
      10000,
      false
    );
  }

  async pollClientEvents(): Promise<ClientEvent[]> {
    const cfg = AppConfig.getInstance();
    if (!cfg.hasSession()) {
      return [];
    }
    const res = await this.request<JsonMap>(
      http.RequestMethod.GET,
      `/api/client/events/poll?client_id=${encodeURIComponent(cfg.clientId)}`,
      undefined,
      10000,
      false
    );
    if (Array.isArray(res.events)) {
      return res.events;
    }
    if (Array.isArray(res.items)) {
      return res.items;
    }
    return [];
  }
}
