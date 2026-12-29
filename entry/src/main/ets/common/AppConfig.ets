import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { util } from '@kit.ArkTS';

const STORE_NAME = 'sw_harmony_config';
export const DEFAULT_BASE_URL = 'https://shegong.me';
export const STALE_CONTEXT_MS = 4 * 3600 * 1000;

/**
 * 应用本地配置与会话持久化（30 天长效 token + 4 小时防传串上下文）。
 */
export class AppConfig {
  private static instance: AppConfig | null = null;
  private prefs: preferences.Preferences | null = null;

  baseUrl: string = DEFAULT_BASE_URL;
  token: string = '';
  username: string = '';
  realName: string = '';
  role: string = '';
  clientId: string = '';
  lastProjectId: string = '';
  lastProjectName: string = '';
  lastUnitId: string = '';
  lastUnitTitle: string = '';
  lastActiveAt: number = 0;

  static getInstance(): AppConfig {
    if (AppConfig.instance === null) {
      AppConfig.instance = new AppConfig();
    }
    return AppConfig.instance;
  }

  async init(context: common.Context): Promise<void> {
    this.prefs = await preferences.getPreferences(context, STORE_NAME);
    this.baseUrl = (await this.prefs.get('baseUrl', DEFAULT_BASE_URL)) as string;
    this.token = (await this.prefs.get('token', '')) as string;
    this.username = (await this.prefs.get('username', '')) as string;
    this.realName = (await this.prefs.get('realName', '')) as string;
    this.role = (await this.prefs.get('role', '')) as string;
    this.clientId = (await this.prefs.get('clientId', '')) as string;
    this.lastProjectId = (await this.prefs.get('lastProjectId', '')) as string;
    this.lastProjectName = (await this.prefs.get('lastProjectName', '')) as string;
    this.lastUnitId = (await this.prefs.get('lastUnitId', '')) as string;
    this.lastUnitTitle = (await this.prefs.get('lastUnitTitle', '')) as string;
    this.lastActiveAt = (await this.prefs.get('lastActiveAt', 0)) as number;

    if (this.clientId.length === 0) {
      this.clientId = 'hm-' + util.generateRandomUUID(false).replace(/-/g, '').substring(0, 8);
      await this.prefs.put('clientId', this.clientId);
      await this.prefs.flush();
    }
  }

  hasSession(): boolean {
    return this.token.length > 0;
  }

  isContextStale(): boolean {
    if (this.lastProjectId.length === 0 || this.lastUnitId.length === 0) {
      return false;
    }
    if (this.lastActiveAt <= 0) {
      return false;
    }
    return (Date.now() - this.lastActiveAt) > STALE_CONTEXT_MS;
  }

  normalizeBaseUrl(raw: string): string {
    let url = raw.trim().replace(/\/+$/, '');
    if (url.length === 0) {
      return DEFAULT_BASE_URL;
    }
    if (!url.startsWith('https://') && !url.startsWith('http://')) {
      url = 'https://' + url;
    }
    if (url.endsWith('/sw-api')) {
      url = url.substring(0, url.length - 7);
    }
    return url;
  }

  async setBaseUrl(raw: string): Promise<void> {
    this.baseUrl = this.normalizeBaseUrl(raw);
    if (this.prefs !== null) {
      await this.prefs.put('baseUrl', this.baseUrl);
      await this.prefs.flush();
    }
  }

  async saveSession(token: string, username: string, role: string, realName: string = ''): Promise<void> {
    this.token = token;
    this.username = username;
    this.role = role;
    this.realName = realName;
    if (this.prefs !== null) {
      await this.prefs.put('token', token);
      await this.prefs.put('username', username);
      await this.prefs.put('role', role);
      await this.prefs.put('realName', realName);
      await this.prefs.flush();
    }
  }

  async clearSession(): Promise<void> {
    this.token = '';
    this.username = '';
    this.realName = '';
    this.role = '';
    this.lastProjectId = '';
    this.lastProjectName = '';
    this.lastUnitId = '';
    this.lastUnitTitle = '';
    this.lastActiveAt = 0;
    if (this.prefs !== null) {
      await this.prefs.put('token', '');
      await this.prefs.put('username', '');
      await this.prefs.put('realName', '');
      await this.prefs.put('role', '');
      await this.prefs.put('lastProjectId', '');
      await this.prefs.put('lastProjectName', '');
      await this.prefs.put('lastUnitId', '');
      await this.prefs.put('lastUnitTitle', '');
      await this.prefs.put('lastActiveAt', 0);
      await this.prefs.flush();
    }
  }

  async setActiveContext(
    projectId: string,
    projectName: string,
    unitId: string,
    unitTitle: string
  ): Promise<void> {
    this.lastProjectId = projectId;
    this.lastProjectName = projectName;
    this.lastUnitId = unitId;
    this.lastUnitTitle = unitTitle;
    this.lastActiveAt = Date.now();
    if (this.prefs !== null) {
      await this.prefs.put('lastProjectId', projectId);
      await this.prefs.put('lastProjectName', projectName);
      await this.prefs.put('lastUnitId', unitId);
      await this.prefs.put('lastUnitTitle', unitTitle);
      await this.prefs.put('lastActiveAt', this.lastActiveAt);
      await this.prefs.flush();
    }
  }

  apiRoot(): string {
    return `${this.baseUrl}/sw-api`;
  }
}
