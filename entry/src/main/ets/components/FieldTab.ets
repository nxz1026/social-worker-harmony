import { promptAction } from '@kit.ArkUI';
import { common } from '@kit.AbilityKit';
import { camera, cameraPicker } from '@kit.CameraKit';
import { photoAccessHelper } from '@kit.MediaLibraryKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { ApiClient, ApiError } from '../common/ApiClient';
import { AppConfig } from '../common/AppConfig';
import { OfflineQueue } from '../common/OfflineQueue';
import { VoiceService } from '../common/VoiceService';
import {
  AssetItem,
  AuditFinding,
  AuditReport,
  InboxItem,
  OfflineDraft,
  ProjectSummary,
  ServiceUnit,
  UnitFactsPatch,
  UnitNote,
  UnitWorkspace,
} from '../common/Models';

@Component
export struct FieldTab {
  @Link activeProjectId: string;
  @Link activeProjectName: string;
  @Link @Watch('onActiveUnitChanged') activeUnitId: string;
  @Link activeUnitTitle: string;
  @Link pendingCount: number;

  @State projects: ProjectSummary[] = [];
  @State units: ServiceUnit[] = [];
  @State showPicker: boolean = false;
  @State showNewUnit: boolean = false;
  @State newUnitTitle: string = '';
  @State staleContext: boolean = false;

  @State offlineExpanded: boolean = false;
  @State offlineDrafts: OfflineDraft[] = [];

  @State workspace: UnitWorkspace | null = null;
  @State audit: AuditReport | null = null;
  @State lastReceipts: InboxItem[] = [];
  @State previewPaths: Map<string, string> = new Map();
  @State expenseTags: string[] = [];

  @State noteText: string = '';
  @State listening: boolean = false;
  @State busy: boolean = false;

  @State factsExpanded: boolean = false;
  @State factDate: string = '';
  @State factLocation: string = '';
  @State factActualCount: string = '';
  @State factVolunteerCount: string = '';
  @State factQuestionnaireCount: string = '';

  private lastLoadedUnitId: string = '';
  private loadSeq: number = 0;
  private cachedCacheDir: string = '';
  private hostContext: common.Context | null = null;
  private voiceBaseText: string = '';

  aboutToAppear(): void {
    const ctx = getContext(this) as common.Context;
    this.hostContext = ctx;
    this.cachedCacheDir = ctx.cacheDir;
    this.staleContext = AppConfig.getInstance().isContextStale();
    this.refreshOffline();
    this.loadProjects();
    if (this.activeUnitId.length > 0) {
      this.loadUnitWorkspace(this.activeUnitId);
    }
  }

  aboutToDisappear(): void {
    if (this.listening) {
      this.listening = false;
      VoiceService.getInstance().stop().catch(() => {});
    }
  }

  private onActiveUnitChanged(): void {
    if (this.activeUnitId.length > 0 && this.activeUnitId !== this.lastLoadedUnitId) {
      this.lastReceipts = [];
      this.loadUnitWorkspace(this.activeUnitId);
    }
  }

  private isAuthError(e: Object): boolean {
    return (e instanceof ApiError) && e.status === 401;
  }

  private refreshOffline(): void {
    this.offlineDrafts = OfflineQueue.getInstance().list();
    this.pendingCount = this.offlineDrafts.length;
  }

  private async confirmContextOk(): Promise<void> {
    this.staleContext = false;
    if (this.activeProjectId.length > 0 && this.activeUnitId.length > 0) {
      await AppConfig.getInstance().setActiveContext(
        this.activeProjectId,
        this.activeProjectName,
        this.activeUnitId,
        this.activeUnitTitle
      );
    }
    promptAction.showToast({ message: '已确认当前活动' });
  }

  private async loadProjects(): Promise<void> {
    try {
      const list = await ApiClient.getInstance().listProjects();
      this.projects = Array.isArray(list) ? list : [];
      if (this.activeProjectId.length > 0) {
        const ulist = await ApiClient.getInstance().listUnits(this.activeProjectId);
        this.units = Array.isArray(ulist) ? ulist : [];
      } else if (this.projects.length > 0) {
        const first = this.projects[0];
        this.activeProjectId = first.id;
        this.activeProjectName = first.short_name || first.name;
        const ulist = await ApiClient.getInstance().listUnits(first.id);
        this.units = Array.isArray(ulist) ? ulist : [];
        if (this.units.length > 0) {
          const u = this.units[0];
          this.activeUnitTitle = u.title;
          await AppConfig.getInstance().setActiveContext(
            this.activeProjectId,
            this.activeProjectName,
            u.id,
            u.title
          );
          this.activeUnitId = u.id;
        }
      }
    } catch {
      // 弱网下保留本地上下文
    }
  }

  private async selectProject(p: ProjectSummary): Promise<void> {
    this.activeProjectId = p.id;
    this.activeProjectName = p.short_name || p.name;
    this.activeUnitId = '';
    this.activeUnitTitle = '';
    this.lastLoadedUnitId = '';
    this.loadSeq += 1;
    this.workspace = null;
    this.audit = null;
    this.expenseTags = [];
    this.lastReceipts = [];
    try {
      const ulist = await ApiClient.getInstance().listUnits(p.id);
      this.units = Array.isArray(ulist) ? ulist : [];
    } catch {
      this.units = [];
    }
  }

  private async selectUnit(u: ServiceUnit): Promise<void> {
    this.showPicker = false;
    this.lastReceipts = [];
    this.activeUnitTitle = u.title;
    this.staleContext = false;
    await AppConfig.getInstance().setActiveContext(
      this.activeProjectId,
      this.activeProjectName,
      u.id,
      u.title
    );
    if (this.activeUnitId === u.id) {
      await this.loadUnitWorkspace(u.id);
    } else {
      // @Watch('onActiveUnitChanged') 将自动触发唯一一次 loadUnitWorkspace
      this.activeUnitId = u.id;
    }
    promptAction.showToast({ message: `已切换至：${u.title}` });
  }

  private async createTempUnit(): Promise<void> {
    const title = this.newUnitTitle.trim();
    if (this.activeProjectId.length === 0 || title.length === 0) {
      promptAction.showToast({ message: '请先选项目并输入活动名称' });
      return;
    }
    this.busy = true;
    try {
      const created = await ApiClient.getInstance().createUnit(this.activeProjectId, title, 'activity');
      this.newUnitTitle = '';
      this.showNewUnit = false;
      const ulist = await ApiClient.getInstance().listUnits(this.activeProjectId);
      this.units = Array.isArray(ulist) ? ulist : [];
      if (created !== null) {
        await this.selectUnit(created);
      }
    } catch (e) {
      if (this.isAuthError(e as Object)) {
        return;
      }
      const err = e as Error;
      promptAction.showToast({ message: `新建活动失败：${err.message}` });
    } finally {
      this.busy = false;
    }
  }

  private syncFactsFromWorkspace(ws: UnitWorkspace): void {
    const f = ws.facts;
    if (!f) {
      return;
    }
    this.factDate = f.occurred_date || '';
    this.factLocation = f.location || '';
    this.factActualCount = f.actual_count !== undefined && f.actual_count !== null ? `${f.actual_count}` : '';
    this.factVolunteerCount = f.volunteer_count !== undefined && f.volunteer_count !== null ? `${f.volunteer_count}` : '';
    this.factQuestionnaireCount = f.questionnaire_count !== undefined && f.questionnaire_count !== null ? `${f.questionnaire_count}` : '';
  }

  private extractTags(ws: UnitWorkspace): string[] {
    const out: string[] = [];
    const exps = Array.isArray(ws.expenses) ? ws.expenses : [];
    for (let i = 0; i < exps.length; i++) {
      const exp = exps[i];
      if (!exp.is_consumable && exp.item_name && exp.item_name.trim().length > 0) {
        const name = exp.item_name.trim();
        if (out.indexOf(name) < 0) {
          out.push(name);
        }
      }
    }
    return out;
  }

  private async loadPhotoPreviews(assets: AssetItem[]): Promise<void> {
    if (this.cachedCacheDir.length === 0) {
      return;
    }
    const cacheDir = this.cachedCacheDir;
    for (let i = 0; i < assets.length; i++) {
      const a = assets[i];
      if (!a || a.media_kind !== 'photo' || !a.id) {
        continue;
      }
      if (this.previewPaths.has(a.id)) {
        continue;
      }
      try {
        const localPath = await ApiClient.getInstance().downloadPreviewToCache(a.id, cacheDir);
        if (localPath.length > 0) {
          const nextMap = new Map<string, string>(this.previewPaths);
          nextMap.set(a.id, `file://${localPath}`);
          this.previewPaths = nextMap;
        }
      } catch {
        // 单张缩略图失败不影响列表
      }
    }
  }

  private async loadUnitWorkspace(unitId: string): Promise<void> {
    if (unitId.length === 0) {
      return;
    }
    this.lastLoadedUnitId = unitId;
    const seq = this.loadSeq + 1;
    this.loadSeq = seq;
    try {
      const ws = await ApiClient.getInstance().getUnitWorkspace(unitId);
      // 丢弃过期慢响应，避免覆盖已切换的新活动
      if (seq !== this.loadSeq || this.lastLoadedUnitId !== unitId) {
        return;
      }
      this.workspace = ws;
      this.audit = ws.audit ? ws.audit : null;
      if (ws.project && ws.project.id) {
        this.activeProjectId = ws.project.id;
        this.activeProjectName = ws.project.short_name || ws.project.name;
      }
      if (ws.unit && ws.unit.title) {
        this.activeUnitTitle = ws.unit.title;
      }
      this.expenseTags = this.extractTags(ws);
      this.syncFactsFromWorkspace(ws);
      this.loadPhotoPreviews(Array.isArray(ws.assets) ? ws.assets : []);
    } catch {
      // 弱网下保留原视图，允许继续离线采集
    }
  }

  private copyUriToSandbox(uri: string): string {
    let src: fs.File | null = null;
    let dst: fs.File | null = null;
    const destPath = OfflineQueue.getInstance().getSandboxPhotoPath('.jpg');
    try {
      src = fs.openSync(uri, fs.OpenMode.READ_ONLY);
      dst = fs.openSync(destPath, fs.OpenMode.CREATE | fs.OpenMode.TRUNC | fs.OpenMode.WRITE_ONLY);
      const buf = new ArrayBuffer(65536);
      let readLen = fs.readSync(src.fd, buf);
      while (readLen > 0) {
        fs.writeSync(dst.fd, buf, { length: readLen });
        readLen = fs.readSync(src.fd, buf);
      }
      return destPath;
    } finally {
      if (src !== null) {
        try {
          fs.closeSync(src);
        } catch {
          // 忽略关闭异常
        }
      }
      if (dst !== null) {
        try {
          fs.closeSync(dst);
        } catch {
          // 忽略关闭异常
        }
      }
    }
  }

  private async handlePhotoUri(
    uri: string,
    index: number,
    reloadAfter: boolean = true
  ): Promise<boolean> {
    // 入口快照目标活动，防弱网上传期间切换活动导致串台
    const targetProjectId = this.activeProjectId;
    const targetProjectName = this.activeProjectName;
    const targetUnitId = this.activeUnitId;
    const targetUnitTitle = this.activeUnitTitle;
    if (targetProjectId.length === 0 || targetUnitId.length === 0) {
      promptAction.showToast({ message: '请先选择项目和活动' });
      this.showPicker = true;
      return false;
    }
    let sandboxPath = '';
    try {
      sandboxPath = this.copyUriToSandbox(uri);
    } catch (e) {
      const err = e as Error;
      promptAction.showToast({ message: `读取照片失败：${err.message}` });
      return false;
    }
    const fileName = `harmony_${Date.now()}_${index}.jpg`;
    try {
      const resp = await ApiClient.getInstance().uploadInboxFile(
        targetUnitId,
        fileName,
        sandboxPath,
        'image/jpeg'
      );
      try {
        fs.unlinkSync(sandboxPath);
      } catch {
        // 清理临时文件失败不影响上传结果
      }
      if (targetUnitId === this.activeUnitId) {
        const newItems = Array.isArray(resp.items) ? resp.items : [];
        this.lastReceipts = newItems.concat(this.lastReceipts).slice(0, 8);
        if (resp.audit) {
          this.audit = resp.audit;
        }
        if (reloadAfter) {
          await this.loadUnitWorkspace(targetUnitId);
        }
      }
      return true;
    } catch (e) {
      if (this.isAuthError(e as Object)) {
        try {
          fs.unlinkSync(sandboxPath);
        } catch {
          // ignore
        }
        return false;
      }
      const err = e as Error;
      OfflineQueue.getInstance().enqueuePhoto(
        targetProjectId,
        targetProjectName,
        targetUnitId,
        targetUnitTitle,
        sandboxPath,
        fileName,
        'image/jpeg',
        err.message
      );
      this.refreshOffline();
      this.offlineExpanded = true;
      return false;
    }
  }

  private async takePhoto(): Promise<void> {
    if (this.busy) {
      return;
    }
    const ctx = this.hostContext ? this.hostContext : (getContext(this) as common.Context);
    this.busy = true;
    try {
      const profile: cameraPicker.PickerProfile = {
        cameraPosition: camera.CameraPosition.CAMERA_POSITION_BACK,
      };
      const res = await cameraPicker.pick(ctx, [cameraPicker.PickerMediaType.PHOTO], profile);
      if (res && res.resultUri && res.resultUri.length > 0) {
        const ok = await this.handlePhotoUri(res.resultUri, 0, true);
        promptAction.showToast({
          message: ok ? '照片已上传并自动分拣' : '网络不佳，已存入离线队列稍后可一键续传',
        });
      }
    } catch (e) {
      const err = e as Error;
      promptAction.showToast({ message: `拍照取消或失败：${err.message}` });
    } finally {
      this.busy = false;
    }
  }

  private async pickAlbumPhotos(): Promise<void> {
    if (this.busy) {
      return;
    }
    this.busy = true;
    try {
      const picker = new photoAccessHelper.PhotoViewPicker();
      const opts = new photoAccessHelper.PhotoSelectOptions();
      opts.MIMEType = photoAccessHelper.PhotoViewMIMETypes.IMAGE_TYPE;
      opts.maxSelectNumber = 9;
      const res = await picker.select(opts);
      const uris = Array.isArray(res.photoUris) ? res.photoUris : [];
      if (uris.length === 0) {
        return;
      }
      const targetUnitId = this.activeUnitId;
      let okCount = 0;
      for (let i = 0; i < uris.length; i++) {
        const ok = await this.handlePhotoUri(uris[i], i, false);
        if (ok) {
          okCount += 1;
        }
      }
      if (okCount > 0 && targetUnitId === this.activeUnitId) {
        await this.loadUnitWorkspace(targetUnitId);
      }
      const queuedCount = uris.length - okCount;
      promptAction.showToast({
        message: queuedCount > 0
          ? `已上传 ${okCount} 张，${queuedCount} 张已转离线/跳过`
          : `已上传并分拣 ${okCount} 张照片`,
      });
    } catch (e) {
      const err = e as Error;
      promptAction.showToast({ message: `选图取消或失败：${err.message}` });
    } finally {
      this.busy = false;
    }
  }

  private hasTag(asset: AssetItem, tag: string): boolean {
    if (!asset.extracted_meta || !Array.isArray(asset.extracted_meta.matched_items)) {
      return false;
    }
    return asset.extracted_meta.matched_items.indexOf(tag) >= 0;
  }

  private assetKey(ph: AssetItem): string {
    const tags = (ph.extracted_meta && Array.isArray(ph.extracted_meta.matched_items))
      ? ph.extracted_meta.matched_items.join(',')
      : '';
    const ck = (ph.extracted_meta && ph.extracted_meta.collection_key) ? ph.extracted_meta.collection_key : '';
    const hasPrev = this.previewPaths.has(ph.id) ? '1' : '0';
    return `${ph.id}_${ck}_${tags}_${hasPrev}`;
  }

  private async toggleAssetTag(asset: AssetItem, tag: string): Promise<void> {
    const current: string[] = (asset.extracted_meta && Array.isArray(asset.extracted_meta.matched_items))
      ? asset.extracted_meta.matched_items.slice()
      : [];
    const idx = current.indexOf(tag);
    if (idx >= 0) {
      current.splice(idx, 1);
    } else {
      current.push(tag);
    }
    try {
      await ApiClient.getInstance().updateAssetTags(asset.id, current);
      await this.loadUnitWorkspace(this.activeUnitId);
      promptAction.showToast({ message: '已更新物资标签' });
    } catch (e) {
      if (this.isAuthError(e as Object)) {
        return;
      }
      const err = e as Error;
      promptAction.showToast({ message: `更新失败：${err.message}` });
    }
  }

  private async removeAsset(asset: AssetItem): Promise<void> {
    if (this.busy || this.activeUnitId.length === 0) {
      return;
    }
    this.busy = true;
    try {
      const res = await ApiClient.getInstance().deleteUnitAsset(this.activeUnitId, asset.id);
      if (res.audit) {
        this.audit = res.audit;
      }
      await this.loadUnitWorkspace(this.activeUnitId);
      promptAction.showToast({ message: '已从本活动移除' });
    } catch (e) {
      if (this.isAuthError(e as Object)) {
        return;
      }
      const err = e as Error;
      promptAction.showToast({ message: `移除失败：${err.message}` });
    } finally {
      this.busy = false;
    }
  }

  private async submitNote(): Promise<void> {
    const content = this.noteText.trim();
    if (content.length === 0) {
      return;
    }
    const targetProjectId = this.activeProjectId;
    const targetProjectName = this.activeProjectName;
    const targetUnitId = this.activeUnitId;
    const targetUnitTitle = this.activeUnitTitle;
    if (targetProjectId.length === 0 || targetUnitId.length === 0) {
      promptAction.showToast({ message: '请先选择项目和活动' });
      this.showPicker = true;
      return;
    }
    this.busy = true;
    try {
      const resp = await ApiClient.getInstance().uploadInboxText(targetUnitId, content);
      this.noteText = '';
      this.voiceBaseText = '';
      if (targetUnitId === this.activeUnitId) {
        if (resp.audit) {
          this.audit = resp.audit;
        }
        if (Array.isArray(resp.items) && resp.items.length > 0) {
          this.lastReceipts = resp.items.concat(this.lastReceipts).slice(0, 8);
        }
        await this.loadUnitWorkspace(targetUnitId);
      }
      promptAction.showToast({ message: '现场速记已入账' });
    } catch (e) {
      if (this.isAuthError(e as Object)) {
        return;
      }
      const err = e as Error;
      OfflineQueue.getInstance().enqueueNote(
        targetProjectId,
        targetProjectName,
        targetUnitId,
        targetUnitTitle,
        content,
        err.message
      );
      this.noteText = '';
      this.voiceBaseText = '';
      this.refreshOffline();
      this.offlineExpanded = true;
      promptAction.showToast({ message: '已暂存离线队列，恢复网络后点续传' });
    } finally {
      this.busy = false;
    }
  }

  private async toggleVoiceNote(): Promise<void> {
    const ctx = this.hostContext ? this.hostContext : (getContext(this) as common.Context);
    const vs = VoiceService.getInstance();
    if (!this.listening) {
      this.voiceBaseText = this.noteText.trim();
      this.listening = true;
      try {
        await vs.start(
          ctx,
          (partial: string) => {
            if (!this.listening) {
              return;
            }
            const cleaned = partial.trim();
            this.noteText = this.voiceBaseText.length > 0 && cleaned.length > 0
              ? `${this.voiceBaseText}\n${cleaned}`
              : (cleaned.length > 0 ? cleaned : this.voiceBaseText);
          },
          (msg: string) => {
            this.listening = false;
            promptAction.showToast({ message: `语音异常：${msg}` });
          }
        );
      } catch (e) {
        this.listening = false;
        const err = e as Error;
        promptAction.showToast({ message: `无法启动语音：${err.message}` });
      }
    } else {
      this.listening = false;
      try {
        const res = await vs.stop();
        const finalText = res.text.trim();
        if (finalText.length > 0) {
          this.noteText = this.voiceBaseText.length > 0
            ? `${this.voiceBaseText}\n${finalText}`
            : finalText;
        }
      } catch (e) {
        const err = e as Error;
        promptAction.showToast({ message: `语音转写失败：${err.message}` });
      }
    }
  }

  private parseOptionalInt(raw: string): number | null {
    const s = raw.trim();
    if (s.length === 0) {
      return null;
    }
    const n = parseInt(s, 10);
    return isNaN(n) ? null : n;
  }

  private async saveFacts(): Promise<void> {
    if (this.activeUnitId.length === 0) {
      return;
    }
    this.busy = true;
    try {
      const patch: UnitFactsPatch = {
        occurred_date: this.factDate.trim(),
        location: this.factLocation.trim(),
        actual_count: this.parseOptionalInt(this.factActualCount),
        volunteer_count: this.parseOptionalInt(this.factVolunteerCount),
        questionnaire_count: this.parseOptionalInt(this.factQuestionnaireCount),
      };
      const res = await ApiClient.getInstance().patchUnitFacts(this.activeUnitId, patch);
      if (res.audit) {
        this.audit = res.audit;
      }
      this.factsExpanded = false;
      await this.loadUnitWorkspace(this.activeUnitId);
      promptAction.showToast({ message: '现场信息已保存' });
    } catch (e) {
      if (this.isAuthError(e as Object)) {
        return;
      }
      const err = e as Error;
      promptAction.showToast({ message: `保存失败：${err.message}` });
    } finally {
      this.busy = false;
    }
  }

  private async flushQueue(): Promise<void> {
    if (this.busy) {
      return;
    }
    this.busy = true;
    try {
      const res = await OfflineQueue.getInstance().flushAll();
      this.refreshOffline();
      if (this.activeUnitId.length > 0) {
        await this.loadUnitWorkspace(this.activeUnitId);
      }
      promptAction.showToast({ message: `已续传 ${res.sent} 项，剩余 ${res.remaining} 项` });
    } finally {
      this.busy = false;
    }
  }

  private removeOfflineDraft(id: string): void {
    OfflineQueue.getInstance().remove(id);
    this.refreshOffline();
    promptAction.showToast({ message: '已删除离线草稿' });
  }

  private kindLabel(kind: string): string {
    if (kind === 'photo_activity') {
      return '现场照';
    }
    if (kind === 'photo_material') {
      return '物资照';
    }
    if (kind === 'signed_scan') {
      return '签字件';
    }
    if (kind === 'invoice') {
      return '发票';
    }
    if (kind === 'voice_note') {
      return '速记';
    }
    return '文档';
  }

  private redLights(): AuditFinding[] {
    return (this.audit && Array.isArray(this.audit.red_lights)) ? this.audit.red_lights : [];
  }

  private amberLights(): AuditFinding[] {
    return (this.audit && Array.isArray(this.audit.amber_lights)) ? this.audit.amber_lights : [];
  }

  private photoAssets(): AssetItem[] {
    if (!this.workspace || !Array.isArray(this.workspace.assets)) {
      return [];
    }
    const out: AssetItem[] = [];
    for (let i = 0; i < this.workspace.assets.length; i++) {
      const a = this.workspace.assets[i];
      if (a && a.media_kind === 'photo') {
        out.push(a);
      }
    }
    return out;
  }

  private factsSummary(): string {
    const parts: string[] = [];
    if (this.factActualCount.length > 0) {
      parts.push(`实到 ${this.factActualCount} 人`);
    }
    if (this.factVolunteerCount.length > 0) {
      parts.push(`志愿者 ${this.factVolunteerCount} 人`);
    }
    if (this.factDate.length > 0) {
      parts.push(this.factDate);
    }
    if (this.factLocation.length > 0) {
      parts.push(this.factLocation);
    }
    return parts.length > 0 ? parts.join(' · ') : '点此快速填报人数 / 日期 / 地点';
  }

  private recentNotes(): UnitNote[] {
    if (!this.workspace || !Array.isArray(this.workspace.notes)) {
      return [];
    }
    return this.workspace.notes.slice(0, 8);
  }

  private assetBadge(a: AssetItem): string {
    if (a.invoice_no && a.invoice_no.length > 0) {
      return '发票';
    }
    if (a.extracted_meta && a.extracted_meta.signed_for) {
      return '签字件';
    }
    if (a.extracted_meta && a.extracted_meta.collection_key === 'photos_material') {
      return '物资照';
    }
    return '现场照';
  }

  build() {
    Scroll() {
      Column({ space: 12 }) {
        // 1. 4 小时防传串提醒
        if (this.staleContext) {
          Row({ space: 8 }) {
            Column({ space: 2 }) {
              Text('⚠️ 已超 4 小时未确认活动')
                .fontSize(14)
                .fontWeight(FontWeight.Bold)
                .fontColor('#A46418')
              Text('请核对下方项目与活动，避免把现场照片传串。')
                .fontSize(12)
                .fontColor('#6C726D')
            }
            .layoutWeight(1)
            .alignItems(HorizontalAlign.Start)

            Button('确认无误')
              .height(32)
              .fontSize(12)
              .backgroundColor('#FFFFFF')
              .fontColor('#A46418')
              .borderRadius(8)
              .onClick(() => {
                this.confirmContextOk();
              })
          }
          .width('100%')
          .padding(12)
          .backgroundColor('#FEF7E5')
          .borderRadius(12)
        }

        // 2. 离线待传条
        if (this.pendingCount > 0) {
          Column({ space: 8 }) {
            Row() {
              Text(`📤 离线待传队列：${this.pendingCount} 项 ${this.offlineExpanded ? '▲' : '▼'}`)
                .fontSize(14)
                .fontWeight(FontWeight.Medium)
                .fontColor('#A46418')
                .layoutWeight(1)
                .onClick(() => {
                  this.offlineExpanded = !this.offlineExpanded;
                })
              Button('一键续传')
                .height(32)
                .fontSize(13)
                .backgroundColor('#2F7D6D')
                .fontColor('#FFFFFF')
                .borderRadius(8)
                .enabled(!this.busy)
                .onClick(() => {
                  this.flushQueue();
                })
            }
            .width('100%')

            if (this.offlineExpanded) {
              ForEach(this.offlineDrafts, (d: OfflineDraft) => {
                Row({ space: 8 }) {
                  Column({ space: 2 }) {
                    Text(d.kind === 'photo' ? `📷 ${d.fileName}` : `📝 ${d.content.substring(0, 28)}`)
                      .fontSize(13)
                      .fontColor('#222926')
                      .maxLines(1)
                    Text(`${d.unitTitle}${d.lastError.length > 0 ? ' · ' + d.lastError : ''}`)
                      .fontSize(11)
                      .fontColor('#6C726D')
                      .maxLines(1)
                  }
                  .layoutWeight(1)
                  .alignItems(HorizontalAlign.Start)

                  Button('删')
                    .height(28)
                    .fontSize(12)
                    .backgroundColor('#FDEEEE')
                    .fontColor('#BC434D')
                    .borderRadius(6)
                    .onClick(() => {
                      this.removeOfflineDraft(d.id);
                    })
                }
                .width('100%')
                .padding(8)
                .backgroundColor('#FFFFFF')
                .borderRadius(8)
              }, (d: OfflineDraft) => `${d.id}_${d.lastError}`)
            }
          }
          .width('100%')
          .padding(12)
          .backgroundColor('#FEF7E5')
          .borderRadius(12)
        }

        // 3. 当前项目 / 活动上下文
        Column({ space: 8 }) {
          Row({ space: 8 }) {
            Column({ space: 2 }) {
              Text('当前外勤活动')
                .fontSize(12)
                .fontColor('#6C726D')
              Text(
                this.activeProjectId.length > 0
                  ? `${this.activeProjectName || this.activeProjectId} / ${this.activeUnitTitle || '未选活动'}`
                  : '尚未选择项目和活动'
              )
                .fontSize(15)
                .fontWeight(FontWeight.Bold)
                .fontColor('#222926')
                .maxLines(2)
            }
            .layoutWeight(1)
            .alignItems(HorizontalAlign.Start)

            Button(this.showPicker ? '收起' : '切换')
              .height(34)
              .fontSize(13)
              .backgroundColor('#ECF7F2')
              .fontColor('#2F7D6D')
              .borderRadius(10)
              .onClick(() => {
                this.showPicker = !this.showPicker;
                if (this.showPicker) {
                  this.loadProjects();
                }
              })
          }
          .width('100%')

          if (this.showPicker) {
            Column({ space: 8 }) {
              Text('1. 点选项目').fontSize(12).fontColor('#6C726D')
              Flex({ wrap: FlexWrap.Wrap }) {
                ForEach(this.projects, (p: ProjectSummary) => {
                  Button(p.short_name || p.name)
                    .height(34)
                    .fontSize(13)
                    .margin(3)
                    .backgroundColor(this.activeProjectId === p.id ? '#2F7D6D' : '#F3EFE8')
                    .fontColor(this.activeProjectId === p.id ? '#FFFFFF' : '#222926')
                    .borderRadius(17)
                    .onClick(() => {
                      this.selectProject(p);
                    })
                }, (p: ProjectSummary) => `${p.id}_${this.activeProjectId === p.id ? '1' : '0'}`)
              }

              Row() {
                Text('2. 点选活动').fontSize(12).fontColor('#6C726D').layoutWeight(1)
                Button(this.showNewUnit ? '取消新建' : '＋ 临时新建')
                  .height(28)
                  .fontSize(12)
                  .backgroundColor('#ECF7F2')
                  .fontColor('#2F7D6D')
                  .borderRadius(8)
                  .onClick(() => {
                    this.showNewUnit = !this.showNewUnit;
                  })
              }
              .width('100%')

              if (this.showNewUnit) {
                Row({ space: 8 }) {
                  TextInput({ placeholder: '输入临时活动标题…', text: this.newUnitTitle })
                    .layoutWeight(1)
                    .height(38)
                    .fontSize(14)
                    .backgroundColor('#F3EFE8')
                    .borderRadius(8)
                    .onChange((val: string) => {
                      this.newUnitTitle = val;
                    })
                  Button('创建')
                    .height(38)
                    .fontSize(13)
                    .backgroundColor('#2F7D6D')
                    .fontColor('#FFFFFF')
                    .borderRadius(8)
                    .enabled(!this.busy)
                    .onClick(() => {
                      this.createTempUnit();
                    })
                }
                .width('100%')
              }

              ForEach(this.units.slice(0, 24), (u: ServiceUnit) => {
                Button(`${u.seq_no ? u.seq_no + ' · ' : ''}${u.title}${u.occurred_date ? '（' + u.occurred_date + '）' : ''}`)
                  .width('100%')
                  .height(40)
                  .fontSize(13)
                  .backgroundColor(this.activeUnitId === u.id ? '#ECF7F2' : '#F3EFE8')
                  .fontColor(this.activeUnitId === u.id ? '#2F7D6D' : '#222926')
                  .borderRadius(10)
                  .onClick(() => {
                    this.selectUnit(u);
                  })
              }, (u: ServiceUnit) => `${u.id}_${u.title}_${u.occurred_date || ''}_${this.activeUnitId === u.id ? '1' : '0'}`)
            }
            .width('100%')
            .padding({ top: 6 })
            .alignItems(HorizontalAlign.Start)
          }
        }
        .width('100%')
        .padding(14)
        .backgroundColor('#FFFFFF')
        .borderRadius(14)

        // 4. 红黄灯即时体检条
        if (this.redLights().length > 0) {
          Column({ space: 6 }) {
            Text(`🔴 红灯提醒（${this.redLights().length} 项 · 建议现场处理）`)
              .fontSize(13)
              .fontWeight(FontWeight.Bold)
              .fontColor('#BC434D')
            ForEach(this.redLights(), (f: AuditFinding, idx: number) => {
              Text(`${f.title}：${f.detail}`)
                .fontSize(12)
                .fontColor('#222926')
            }, (f: AuditFinding, idx: number) => `r_${idx}_${f.rule_code}_${f.fingerprint || ''}`)
          }
          .width('100%')
          .padding(12)
          .backgroundColor('#FDEEEE')
          .borderRadius(12)
          .alignItems(HorizontalAlign.Start)
        }

        if (this.amberLights().length > 0) {
          Column({ space: 6 }) {
            Text(`🟡 物资/材料提醒（${this.amberLights().length} 项）`)
              .fontSize(13)
              .fontWeight(FontWeight.Bold)
              .fontColor('#A46418')
            ForEach(this.amberLights(), (f: AuditFinding, idx: number) => {
              Text(`${f.title}：${f.detail}`)
                .fontSize(12)
                .fontColor('#222926')
            }, (f: AuditFinding, idx: number) => `a_${idx}_${f.rule_code}_${f.fingerprint || ''}`)
          }
          .width('100%')
          .padding(12)
          .backgroundColor('#FEF7E5')
          .borderRadius(12)
          .alignItems(HorizontalAlign.Start)
        }

        // 5. 双大按钮采集区
        Row({ space: 10 }) {
          Button(this.busy ? '处理中…' : '📷 现场拍照')
            .layoutWeight(1)
            .height(68)
            .fontSize(16)
            .fontWeight(FontWeight.Medium)
            .backgroundColor('#2F7D6D')
            .fontColor('#FFFFFF')
            .borderRadius(14)
            .enabled(!this.busy)
            .onClick(() => {
              this.takePhoto();
            })

          Button('🖼 相册多选')
            .layoutWeight(1)
            .height(68)
            .fontSize(16)
            .fontWeight(FontWeight.Medium)
            .backgroundColor('#ECF7F2')
            .fontColor('#2F7D6D')
            .borderRadius(14)
            .enabled(!this.busy)
            .onClick(() => {
              this.pickAlbumPhotos();
            })
        }
        .width('100%')

        // 上传分拣回执
        if (this.lastReceipts.length > 0) {
          Column({ space: 6 }) {
            Row() {
              Text(`本次已整理回执（${this.lastReceipts.length} 项）`)
                .fontSize(13)
                .fontWeight(FontWeight.Bold)
                .fontColor('#222926')
                .layoutWeight(1)
              Text('收起')
                .fontSize(12)
                .fontColor('#2F7D6D')
                .onClick(() => {
                  this.lastReceipts = [];
                })
            }
            .width('100%')

            ForEach(this.lastReceipts, (it: InboxItem) => {
              Row({ space: 6 }) {
                Text(this.kindLabel(it.detected_kind))
                  .fontSize(11)
                  .fontColor('#257A62')
                  .backgroundColor('#E3F5ED')
                  .borderRadius(6)
                  .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                Text(it.raw_text && it.raw_text.length > 0 ? it.raw_text.substring(0, 36) : '已自动归档')
                  .fontSize(12)
                  .fontColor('#222926')
                  .layoutWeight(1)
                  .maxLines(1)
              }
              .width('100%')
            }, (it: InboxItem) => `${it.id}_${it.detected_kind}`)
          }
          .width('100%')
          .padding(12)
          .backgroundColor('#FFFFFF')
          .borderRadius(12)
        }

        // 6. 现场速记（文字 / 语音）
        Column({ space: 10 }) {
          Text('现场速记（文字 / 语音）')
            .fontSize(15)
            .fontWeight(FontWeight.Bold)
            .fontColor('#222926')
          TextArea({ placeholder: '记录到场人数、志愿者、居民原话…', text: this.noteText })
            .height(100)
            .fontSize(14)
            .backgroundColor('#F3EFE8')
            .borderRadius(10)
            .onChange((val: string) => {
              this.noteText = val;
            })
          Row({ space: 10 }) {
            Button(this.listening ? '停止转文字' : '🎤 语音速记')
              .height(42)
              .layoutWeight(1)
              .fontSize(14)
              .backgroundColor(this.listening ? '#BC434D' : '#ECF7F2')
              .fontColor(this.listening ? '#FFFFFF' : '#2F7D6D')
              .borderRadius(10)
              .onClick(() => {
                this.toggleVoiceNote();
              })

            Button('提交速记')
              .height(42)
              .layoutWeight(1)
              .fontSize(14)
              .backgroundColor('#2F7D6D')
              .fontColor('#FFFFFF')
              .borderRadius(10)
              .enabled(!this.busy)
              .onClick(() => {
                this.submitNote();
              })
          }
          .width('100%')
        }
        .width('100%')
        .padding(14)
        .backgroundColor('#FFFFFF')
        .borderRadius(14)
        .alignItems(HorizontalAlign.Start)

        // 7. 现场轻量事实速填（折叠卡）
        Column({ space: 8 }) {
          Row() {
            Column({ space: 2 }) {
              Text('现场信息速填')
                .fontSize(15)
                .fontWeight(FontWeight.Bold)
                .fontColor('#222926')
              Text(this.factsSummary())
                .fontSize(12)
                .fontColor('#6C726D')
                .maxLines(1)
            }
            .layoutWeight(1)
            .alignItems(HorizontalAlign.Start)

            Text(this.factsExpanded ? '收起 ▲' : '填写 ▼')
              .fontSize(13)
              .fontColor('#2F7D6D')
          }
          .width('100%')
          .onClick(() => {
            this.factsExpanded = !this.factsExpanded;
          })

          if (this.factsExpanded) {
            Row({ space: 8 }) {
              Column({ space: 4 }) {
                Text('实到人数').fontSize(12).fontColor('#6C726D')
                TextInput({ placeholder: '0', text: this.factActualCount })
                  .type(InputType.Number)
                  .height(38)
                  .backgroundColor('#F3EFE8')
                  .borderRadius(8)
                  .onChange((v: string) => { this.factActualCount = v; })
              }.layoutWeight(1).alignItems(HorizontalAlign.Start)

              Column({ space: 4 }) {
                Text('志愿者数').fontSize(12).fontColor('#6C726D')
                TextInput({ placeholder: '0', text: this.factVolunteerCount })
                  .type(InputType.Number)
                  .height(38)
                  .backgroundColor('#F3EFE8')
                  .borderRadius(8)
                  .onChange((v: string) => { this.factVolunteerCount = v; })
              }.layoutWeight(1).alignItems(HorizontalAlign.Start)
            }.width('100%')

            Row({ space: 8 }) {
              Column({ space: 4 }) {
                Text('举办日期').fontSize(12).fontColor('#6C726D')
                TextInput({ placeholder: 'YYYY-MM-DD', text: this.factDate })
                  .height(38)
                  .backgroundColor('#F3EFE8')
                  .borderRadius(8)
                  .onChange((v: string) => { this.factDate = v; })
              }.layoutWeight(1).alignItems(HorizontalAlign.Start)

              Column({ space: 4 }) {
                Text('满意度份数').fontSize(12).fontColor('#6C726D')
                TextInput({ placeholder: '0', text: this.factQuestionnaireCount })
                  .type(InputType.Number)
                  .height(38)
                  .backgroundColor('#F3EFE8')
                  .borderRadius(8)
                  .onChange((v: string) => { this.factQuestionnaireCount = v; })
              }.layoutWeight(1).alignItems(HorizontalAlign.Start)
            }.width('100%')

            Column({ space: 4 }) {
              Text('活动地点').fontSize(12).fontColor('#6C726D')
              TextInput({ placeholder: '如：社区活动室', text: this.factLocation })
                .height(38)
                .backgroundColor('#F3EFE8')
                .borderRadius(8)
                .onChange((v: string) => { this.factLocation = v; })
            }.width('100%').alignItems(HorizontalAlign.Start)

            Button('保存现场信息')
              .width('100%')
              .height(40)
              .fontSize(14)
              .backgroundColor('#2F7D6D')
              .fontColor('#FFFFFF')
              .borderRadius(10)
              .enabled(!this.busy && this.activeUnitId.length > 0)
              .onClick(() => {
                this.saveFacts();
              })
          }
        }
        .width('100%')
        .padding(14)
        .backgroundColor('#FFFFFF')
        .borderRadius(14)

        // 8. 本活动已采素材回看
        if (this.workspace !== null && (this.photoAssets().length > 0 || this.recentNotes().length > 0)) {
          Column({ space: 10 }) {
            Row() {
              Text('本活动已采素材')
                .fontSize(15)
                .fontWeight(FontWeight.Bold)
                .fontColor('#222926')
                .layoutWeight(1)
              Text(`照片 ${this.photoAssets().length} · 速记 ${this.recentNotes().length}`)
                .fontSize(12)
                .fontColor('#6C726D')
            }
            .width('100%')

            ForEach(this.photoAssets(), (ph: AssetItem) => {
              Column({ space: 6 }) {
                Row({ space: 10 }) {
                  if (this.previewPaths.has(ph.id)) {
                    Image(this.previewPaths.get(ph.id) || '')
                      .width(64)
                      .height(64)
                      .objectFit(ImageFit.Cover)
                      .borderRadius(8)
                  } else {
                    Row() {
                      Text(this.assetBadge(ph))
                        .fontSize(11)
                        .fontColor('#6C726D')
                    }
                    .width(64)
                    .height(64)
                    .justifyContent(FlexAlign.Center)
                    .backgroundColor('#F3EFE8')
                    .borderRadius(8)
                  }

                  Column({ space: 4 }) {
                    Row({ space: 6 }) {
                      Text(this.assetBadge(ph))
                        .fontSize(11)
                        .fontColor('#2F7D6D')
                        .backgroundColor('#ECF7F2')
                        .borderRadius(6)
                        .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                      Text(ph.orig_filename)
                        .fontSize(12)
                        .fontColor('#222926')
                        .layoutWeight(1)
                        .maxLines(1)
                    }
                    .width('100%')

                    if (this.expenseTags.length > 0) {
                      Flex({ wrap: FlexWrap.Wrap }) {
                        ForEach(this.expenseTags, (tag: string) => {
                          Button(tag)
                            .height(26)
                            .fontSize(11)
                            .margin({ right: 4, bottom: 4 })
                            .backgroundColor(this.hasTag(ph, tag) ? '#2F7D6D' : '#F3EFE8')
                            .fontColor(this.hasTag(ph, tag) ? '#FFFFFF' : '#222926')
                            .borderRadius(13)
                            .onClick(() => {
                              this.toggleAssetTag(ph, tag);
                            })
                        }, (tag: string) => `${ph.id}_${tag}_${this.hasTag(ph, tag) ? '1' : '0'}`)
                      }
                    }
                  }
                  .layoutWeight(1)
                  .alignItems(HorizontalAlign.Start)

                  Button('删')
                    .height(28)
                    .fontSize(12)
                    .backgroundColor('#FDEEEE')
                    .fontColor('#BC434D')
                    .borderRadius(6)
                    .enabled(!this.busy)
                    .onClick(() => {
                      this.removeAsset(ph);
                    })
                }
                .width('100%')
              }
              .width('100%')
              .padding(8)
              .backgroundColor('#F9F7F3')
              .borderRadius(10)
            }, (ph: AssetItem) => this.assetKey(ph))

            ForEach(this.recentNotes(), (n: UnitNote) => {
              Column({ space: 2 }) {
                Text(n.content)
                  .fontSize(13)
                  .fontColor('#222926')
                if (n.created_at) {
                  Text(n.created_at.substring(0, 16).replace('T', ' '))
                    .fontSize(11)
                    .fontColor('#6C726D')
                }
              }
              .width('100%')
              .padding(10)
              .backgroundColor('#F3EFE8')
              .borderRadius(8)
              .alignItems(HorizontalAlign.Start)
            }, (n: UnitNote) => n.id)
          }
          .width('100%')
          .padding(14)
          .backgroundColor('#FFFFFF')
          .borderRadius(14)
        }
      }
      .padding(12)
      .width('100%')
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#F9F7F3')
  }
}
