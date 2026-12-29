import { router, promptAction } from '@kit.ArkUI';
import { ApiClient } from '../common/ApiClient';
import { AppConfig } from '../common/AppConfig';
import { OfflineQueue } from '../common/OfflineQueue';
import { DashboardData, DashboardTodo, ProjectSummary, ServiceUnit } from '../common/Models';

@Component
export struct DashboardTab {
  @Link activeProjectId: string;
  @Link activeProjectName: string;
  @Link activeUnitId: string;
  @Link activeUnitTitle: string;
  @Link currentTabIndex: number;
  @Link pendingCount: number;

  @State dashboard: DashboardData = {};
  @State loading: boolean = false;
  @State approvingUnitId: string = '';

  aboutToAppear(): void {
    this.refresh();
  }

  private async refresh(): Promise<void> {
    this.loading = true;
    try {
      this.dashboard = await ApiClient.getInstance().getDashboard();
      this.pendingCount = OfflineQueue.getInstance().count();
    } catch (e) {
      const err = e as Error;
      promptAction.showToast({ message: `刷新待办失败：${err.message}` });
    } finally {
      this.loading = false;
    }
  }

  private resolveProjectName(projectId: string, fallback: string): string {
    if (fallback.length > 0) {
      return fallback;
    }
    const list: ProjectSummary[] = Array.isArray(this.dashboard.projects) ? this.dashboard.projects : [];
    for (let i = 0; i < list.length; i++) {
      const p = list[i];
      if (p.id === projectId) {
        return p.short_name || p.name;
      }
    }
    if (this.activeProjectId === projectId && this.activeProjectName.length > 0) {
      return this.activeProjectName;
    }
    return projectId;
  }

  private async jumpToUnit(projectId: string, projectName: string, unitId: string, unitTitle: string): Promise<void> {
    const resolvedName = this.resolveProjectName(projectId, projectName);
    this.activeProjectId = projectId;
    this.activeProjectName = resolvedName;
    this.activeUnitId = unitId;
    this.activeUnitTitle = unitTitle;
    await AppConfig.getInstance().setActiveContext(projectId, resolvedName, unitId, unitTitle);
    this.currentTabIndex = 0;
  }

  private async quickApprove(unitId: string): Promise<void> {
    if (this.approvingUnitId.length > 0) {
      return;
    }
    this.approvingUnitId = unitId;
    try {
      await ApiClient.getInstance().workflowApprove(unitId, '鸿蒙端审阅通过');
      promptAction.showToast({ message: '已通过' });
      await this.refresh();
    } catch (e) {
      const err = e as Error;
      promptAction.showToast({ message: `审批失败：${err.message}` });
    } finally {
      this.approvingUnitId = '';
    }
  }

  private async doLogout(): Promise<void> {
    await ApiClient.getInstance().logout();
    router.replaceUrl({ url: 'pages/LoginPage' });
  }

  private roleText(): string {
    const r = AppConfig.getInstance().role;
    if (r === 'admin') {
      return '管理员';
    }
    if (r === 'editor') {
      return '社工';
    }
    return '只读';
  }

  private projectCount(): number {
    return this.dashboard.summary ? this.dashboard.summary.project_count : 0;
  }

  private unitCount(): number {
    return this.dashboard.summary ? this.dashboard.summary.unit_count : 0;
  }

  private todoList(): DashboardTodo[] {
    return Array.isArray(this.dashboard.todos) ? this.dashboard.todos : [];
  }

  private recentUnitList(): ServiceUnit[] {
    return Array.isArray(this.dashboard.recent_units) ? this.dashboard.recent_units : [];
  }

  build() {
    Scroll() {
      Column({ space: 12 }) {
        Row() {
          Text('活动待办 · 我的')
            .fontSize(20)
            .fontWeight(FontWeight.Bold)
            .fontColor('#222926')
          Blank()
          Button(this.loading ? '刷新中…' : '刷新')
            .height(34)
            .fontSize(13)
            .backgroundColor('#ECF7F2')
            .fontColor('#2F7D6D')
            .borderRadius(10)
            .enabled(!this.loading)
            .onClick(() => {
              this.refresh();
            })
        }
        .width('100%')

        Row({ space: 10 }) {
          Column({ space: 4 }) {
            Text(`${this.projectCount()}`)
              .fontSize(24)
              .fontWeight(FontWeight.Bold)
              .fontColor('#2F7D6D')
            Text('负责项目')
              .fontSize(12)
              .fontColor('#6C726D')
          }
          .layoutWeight(1)
          .padding(14)
          .backgroundColor('#FFFFFF')
          .borderRadius(12)

          Column({ space: 4 }) {
            Text(`${this.unitCount()}`)
              .fontSize(24)
              .fontWeight(FontWeight.Bold)
              .fontColor('#2F7D6D')
            Text('活动总数')
              .fontSize(12)
              .fontColor('#6C726D')
          }
          .layoutWeight(1)
          .padding(14)
          .backgroundColor('#FFFFFF')
          .borderRadius(12)

          Column({ space: 4 }) {
            Text(`${this.pendingCount}`)
              .fontSize(24)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.pendingCount > 0 ? '#A46418' : '#2F7D6D')
            Text('离线待传')
              .fontSize(12)
              .fontColor('#6C726D')
          }
          .layoutWeight(1)
          .padding(14)
          .backgroundColor('#FFFFFF')
          .borderRadius(12)
        }
        .width('100%')

        Column({ space: 8 }) {
          Text('待办与预警')
            .fontSize(16)
            .fontWeight(FontWeight.Bold)
            .fontColor('#222926')

          if (this.todoList().length === 0) {
            Text('暂无紧急待办，去「现场采」拍张照吧。')
              .fontSize(14)
              .fontColor('#6C726D')
          } else {
            ForEach(this.todoList().slice(0, 12), (item: DashboardTodo, idx: number) => {
              Column({ space: 6 }) {
                Row({ space: 8 }) {
                  Text(item.title)
                    .fontSize(14)
                    .fontWeight(FontWeight.Medium)
                    .fontColor('#222926')
                    .layoutWeight(1)
                    .maxLines(2)
                  Text(item.priority === 'high' ? '紧急' : '待办')
                    .fontSize(11)
                    .fontColor(item.priority === 'high' ? '#BC434D' : '#A46418')
                    .backgroundColor(item.priority === 'high' ? '#FDEEEE' : '#FEF7E5')
                    .borderRadius(6)
                    .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                }
                .width('100%')

                Text(`${item.project_name} · ${item.detail}`)
                  .fontSize(12)
                  .fontColor('#6C726D')
                  .width('100%')

                Row({ space: 8 }) {
                  if (item.unit_id && item.unit_id.length > 0) {
                    Button('📷 去现场采')
                      .height(32)
                      .fontSize(12)
                      .backgroundColor('#ECF7F2')
                      .fontColor('#2F7D6D')
                      .borderRadius(8)
                      .onClick(() => {
                        this.jumpToUnit(item.project_id, item.project_name, item.unit_id, item.title);
                      })
                  }
                  if (AppConfig.getInstance().role === 'admin' && item.kind === 'pending_review' && item.unit_id && item.unit_id.length > 0) {
                    Button(this.approvingUnitId === item.unit_id ? '处理中…' : '一键通过')
                      .height(32)
                      .fontSize(12)
                      .backgroundColor('#2F7D6D')
                      .fontColor('#FFFFFF')
                      .borderRadius(8)
                      .enabled(this.approvingUnitId.length === 0)
                      .onClick(() => {
                        this.quickApprove(item.unit_id);
                      })
                  }
                }
                .width('100%')
              }
              .width('100%')
              .padding(10)
              .backgroundColor('#F3EFE8')
              .borderRadius(10)
              .alignItems(HorizontalAlign.Start)
            }, (item: DashboardTodo, idx: number) => `${idx}_${item.unit_id}_${item.kind}_${item.title}_${item.detail}`)
          }
        }
        .width('100%')
        .padding(14)
        .backgroundColor('#FFFFFF')
        .borderRadius(14)
        .alignItems(HorizontalAlign.Start)

        if (this.recentUnitList().length > 0) {
          Column({ space: 8 }) {
            Text('近期活动 · 快捷采集')
              .fontSize(16)
              .fontWeight(FontWeight.Bold)
              .fontColor('#222926')

            ForEach(this.recentUnitList().slice(0, 8), (u: ServiceUnit) => {
              Row({ space: 8 }) {
                Column({ space: 2 }) {
                  Text(`${u.seq_no ? u.seq_no + ' · ' : ''}${u.title}`)
                    .fontSize(14)
                    .fontWeight(FontWeight.Medium)
                    .fontColor('#222926')
                    .maxLines(1)
                  if (u.occurred_date && u.occurred_date.length > 0) {
                    Text(u.occurred_date)
                      .fontSize(12)
                      .fontColor('#6C726D')
                  }
                }
                .layoutWeight(1)
                .alignItems(HorizontalAlign.Start)

                Text('去采集 ›')
                  .fontSize(13)
                  .fontColor('#2F7D6D')
              }
              .width('100%')
              .padding(10)
              .backgroundColor('#F3EFE8')
              .borderRadius(10)
              .onClick(() => {
                this.jumpToUnit(u.project_id, '', u.id, u.title);
              })
            }, (u: ServiceUnit) => `${u.id}_${u.title}_${u.occurred_date || ''}_${u.workflow_stage || ''}`)
          }
          .width('100%')
          .padding(14)
          .backgroundColor('#FFFFFF')
          .borderRadius(14)
          .alignItems(HorizontalAlign.Start)
        }

        Column({ space: 8 }) {
          Text(`当前账号：${AppConfig.getInstance().username}（${this.roleText()}）`)
            .fontSize(14)
            .fontColor('#222926')
          Text(`服务器：${AppConfig.getInstance().baseUrl}`)
            .fontSize(13)
            .fontColor('#6C726D')
          Text(`设备 ID：${AppConfig.getInstance().clientId}`)
            .fontSize(12)
            .fontColor('#6C726D')
          Button('退出登录')
            .width('100%')
            .height(44)
            .fontSize(15)
            .backgroundColor('#FDEEEE')
            .fontColor('#BC434D')
            .borderRadius(10)
            .onClick(() => {
              this.doLogout();
            })
        }
        .width('100%')
        .padding(14)
        .backgroundColor('#FFFFFF')
        .borderRadius(14)
        .alignItems(HorizontalAlign.Start)
      }
      .padding(12)
      .width('100%')
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#F9F7F3')
  }
}
