import { http } from '@kit.NetworkKit';
import { AppConfig } from './AppConfig';
import {
  ActivityItem,
  ClientEvent,
  CopilotChatResp,
  CopilotSuggestion,
  DashboardData,
  LogEntry,
  LoginResp,
  PersonItem,
  ProjectItem,
} from './Models';

export class ApiError extends Error {
  status: number;
  constructor(status: number, message: string) {
    super(message);
    this.status = status;
  }
}

interface JsonMap {
  items?: object[];
  projects?: ProjectItem[];
  activities?: ActivityItem[];
  data?: object;
  ok?: boolean;
  text?: string;
  phone?: string;
  detail?: string;
  error?: ErrorDetail;
  events?: ClientEvent[];
  suggestions?: CopilotSuggestion[];
}

interface ErrorDetail {
  message?: string;
}

/**
 * 统一 HTTP 客户端：自动拼接 /sw-api 与 x-token，401 自动清理登录态并触发回登录回调。
 */
export class ApiClient {
  private static instance: ApiClient | null = null;
  private onUnauthorized: (() => void) | null = null;

  static getInstance(): ApiClient {
    if (ApiClient.instance === null) {
      ApiClient.instance = new ApiClient();
    }
    return ApiClient.instance;
  }

  setUnauthorizedHandler(cb: () => void): void {
    this.onUnauthorized = cb;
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
        await cfg.clearSession();
        if (this.onUnauthorized !== null) {
          this.onUnauthorized();
        }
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
        return {} as T;
      }
      return JSON.parse(raw) as T;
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
      const headers = this.buildHeaders('multipart/form-data');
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
        await cfg.clearSession();
        if (this.onUnauthorized !== null) {
          this.onUnauthorized();
        }
        throw new ApiError(401, '登录已过期，请重新登录');
      }
      if (resp.responseCode >= 400) {
        throw new ApiError(resp.responseCode, raw.length > 0 && raw.length < 200 ? raw : `上传失败 (${resp.responseCode})`);
      }
      return (raw.length > 0 ? JSON.parse(raw) : {}) as T;
    } finally {
      req.destroy();
    }
  }

  async login(username: string, password: string): Promise<LoginResp> {
    const cfg = AppConfig.getInstance();
    const payload: Record<string, string> = {
      username,
      password,
      client_type: 'harmony',
      device_id: cfg.clientId,
    };
    return this.request<LoginResp>(http.RequestMethod.POST, '/api/login', payload, 15000, false);
  }

  async logout(): Promise<void> {
    try {
      await this.request<object>(http.RequestMethod.POST, '/api/logout', {}, 8000, false);
    } catch {
      // 忽略网络错误，始终清理本地会话
    }
    await AppConfig.getInstance().clearSession();
  }

  async getDashboard(): Promise<DashboardData> {
    return this.request<DashboardData>(http.RequestMethod.GET, '/api/dashboard');
  }

  async listProjects(): Promise<ProjectItem[]> {
    const res = await this.request<JsonMap>(http.RequestMethod.GET, '/api/projects');
    if (Array.isArray(res.items)) {
      return res.items as ProjectItem[];
    }
    if (Array.isArray(res.projects)) {
      return res.projects;
    }
    return [];
  }

  async listActivities(project: string): Promise<ActivityItem[]> {
    const ep = encodeURIComponent(project);
    const res = await this.request<JsonMap>(http.RequestMethod.GET, `/api/projects/${ep}/activities`);
    if (Array.isArray(res.items)) {
      return res.items as ActivityItem[];
    }
    if (Array.isArray(res.activities)) {
      return res.activities;
    }
    return [];
  }

  async getCopilotSuggestions(): Promise<CopilotSuggestion[]> {
    const res = await this.request<JsonMap>(http.RequestMethod.GET, '/api/copilot/suggestions');
    if (Array.isArray(res.items)) {
      return res.items as CopilotSuggestion[];
    }
    return [];
  }

  async copilotChat(
    message: string,
    sessionId: string,
    activeProject: string,
    activeActivity: string
  ): Promise<CopilotChatResp> {
    const payload: Record<string, Object> = {
      message,
      stream: false,
    };
    if (sessionId.length > 0) {
      payload['session_id'] = sessionId;
    }
    if (activeProject.length > 0) {
      payload['active_project'] = activeProject;
    }
    if (activeActivity.length > 0) {
      payload['active_activity'] = activeActivity;
    }
    return this.request<CopilotChatResp>(http.RequestMethod.POST, '/api/copilot/chat', payload, 90000);
  }

  async confirmCopilotAction(actionId: string): Promise<object> {
    return this.request<object>(
      http.RequestMethod.POST,
      `/api/copilot/actions/${encodeURIComponent(actionId)}/confirm`,
      {},
      60000
    );
  }

  async undoCopilotAction(actionId: string): Promise<object> {
    return this.request<object>(
      http.RequestMethod.POST,
      '/api/copilot/undo',
      { action_id: actionId },
      30000
    );
  }

  async addFieldNote(
    project: string,
    activity: string,
    content: string,
    source: string = 'harmony_text'
  ): Promise<object> {
    const ep = encodeURIComponent(project);
    const ea = encodeURIComponent(activity);
    return this.request<object>(
      http.RequestMethod.POST,
      `/api/projects/${ep}/activities/${ea}/field-notes`,
      { content, source }
    );
  }

  async uploadPhotoFile(
    project: string,
    activity: string,
    fileName: string,
    filePath: string,
    shotDate: string
  ): Promise<object> {
    const fields: Array<http.MultiFormData> = [
      { name: 'project', contentType: 'text/plain', data: project },
      { name: 'activity', contentType: 'text/plain', data: activity },
      { name: 'shot_date', contentType: 'text/plain', data: shotDate },
      {
        name: 'files',
        contentType: 'image/jpeg',
        remoteFileName: fileName,
        filePath,
      },
    ];
    return this.uploadMultipart<object>('/api/sw/photos/upload', fields, 90000);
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
    const res = await this.request<JsonMap>(http.RequestMethod.GET, `/api/people?${params.join('&')}`);
    if (Array.isArray(res.items)) {
      return res.items as PersonItem[];
    }
    return [];
  }

  async revealPersonPhone(personId: number): Promise<string> {
    const res = await this.request<JsonMap>(http.RequestMethod.GET, `/api/people/${personId}/reveal`);
    return res.phone ? res.phone : '';
  }

  async addPersonNote(personId: number, content: string): Promise<object> {
    return this.request<object>(http.RequestMethod.POST, `/api/people/${personId}/notes`, { content });
  }

  async uploadClientLogs(entries: LogEntry[]): Promise<void> {
    const cfg = AppConfig.getInstance();
    if (!cfg.hasSession() || entries.length === 0) {
      return;
    }
    await this.request<object>(
      http.RequestMethod.POST,
      '/api/client/logs',
      {
        client_id: cfg.clientId,
        app_version: '0.1.0',
        os_info: 'harmonyos-arm64',
        entries,
      },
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
      return res.items as ClientEvent[];
    }
    return [];
  }
}
