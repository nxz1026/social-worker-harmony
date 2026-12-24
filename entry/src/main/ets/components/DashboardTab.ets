import { router, promptAction } from '@kit.ArkUI';
import { ApiClient } from '../common/ApiClient';
import { AppConfig } from '../common/AppConfig';
import { OfflineQueue } from '../common/OfflineQueue';
import { DashboardData, DashboardTodo } from '../common/Models';

@Component
export struct DashboardTab {
  @Link pendingCount: number;
  @State dashboard: DashboardData = {};
  @State loading: boolean = false;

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

  private openInWeb(title: string, hashPath: string): void {
    router.pushUrl({
      url: 'pages/WebDetailPage',
      params: { title, hashPath },
    });
  }

  private async doLogout(): Promise<void> {
    await ApiClient.getInstance().logout();
    router.replaceUrl({ url: 'pages/LoginPage' });
  }

  build() {
    Scroll() {
      Column({ space: 14 }) {
        Row() {
          Text('今日待办 · 我的')
            .fontSize(20)
            .fontWeight(FontWeight.Bold)
            .fontColor('#1F2933')
          Blank()
          Button('刷新')
            .height(34)
            .fontSize(13)
            .backgroundColor('#E8F1EE')
            .fontColor('#1D6F5E')
            .onClick(() => {
              this.refresh();
            })
        }
        .width('100%')

        Row({ space: 10 }) {
          Column({ space: 4 }) {
            Text(`${this.dashboard.total_projects || 0}`)
              .fontSize(24)
              .fontWeight(FontWeight.Bold)
              .fontColor('#1D6F5E')
            Text('负责项目')
              .fontSize(12)
              .fontColor('#6A737D')
          }
          .layoutWeight(1)
          .padding(14)
          .backgroundColor('#FFFFFF')
          .borderRadius(12)

          Column({ space: 4 }) {
            Text(`${this.dashboard.total_activities || 0}`)
              .fontSize(24)
              .fontWeight(FontWeight.Bold)
              .fontColor('#1D6F5E')
            Text('活动总数')
              .fontSize(12)
              .fontColor('#6A737D')
          }
          .layoutWeight(1)
          .padding(14)
          .backgroundColor('#FFFFFF')
          .borderRadius(12)

          Column({ space: 4 }) {
            Text(`${this.pendingCount}`)
              .fontSize(24)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.pendingCount > 0 ? '#D99000' : '#1D6F5E')
            Text('离线待传')
              .fontSize(12)
              .fontColor('#6A737D')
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
            .fontColor('#1F2933')

          if (!this.dashboard.todos || this.dashboard.todos.length === 0) {
            Text('暂无紧急待办，去外勤现场拍张照吧。')
              .fontSize(14)
              .fontColor('#6A737D')
          } else {
            ForEach(this.dashboard.todos.slice(0, 8), (item: DashboardTodo) => {
              Row() {
                Column({ space: 2 }) {
                  Text(item.title)
                    .fontSize(14)
                    .fontWeight(FontWeight.Medium)
                    .fontColor('#1F2933')
                  if (item.detail) {
                    Text(item.detail)
                      .fontSize(12)
                      .fontColor('#6A737D')
                  }
                }
                .layoutWeight(1)
                .alignItems(HorizontalAlign.Start)

                Text('查看 ›')
                  .fontSize(13)
                  .fontColor('#1D6F5E')
              }
              .width('100%')
              .padding({ top: 8, bottom: 8 })
              .onClick(() => {
                if (item.project && item.activity) {
                  const ep = encodeURIComponent(item.project);
                  const ea = encodeURIComponent(item.activity);
                  this.openInWeb(item.activity, `#/project/${ep}/activity/${ea}`);
                } else {
                  this.openInWeb('完整工作台', '#/dashboard');
                }
              })
            })
          }
        }
        .width('100%')
        .padding(16)
        .backgroundColor('#FFFFFF')
        .borderRadius(14)
        .alignItems(HorizontalAlign.Start)

        Button('打开完整 Web 工作台（15 项核对 / 文档预览）')
          .width('100%')
          .height(48)
          .fontSize(15)
          .backgroundColor('#E8F1EE')
          .fontColor('#1D6F5E')
          .borderRadius(12)
          .onClick(() => {
            this.openInWeb('完整工作台', '#/dashboard');
          })

        Column({ space: 8 }) {
          Text(`当前账号：${AppConfig.getInstance().username}（${AppConfig.getInstance().role}）`)
            .fontSize(14)
            .fontColor('#1F2933')
          Text(`服务器：${AppConfig.getInstance().baseUrl}`)
            .fontSize(13)
            .fontColor('#6A737D')
          Text(`设备 ID：${AppConfig.getInstance().clientId}`)
            .fontSize(12)
            .fontColor('#8A949E')
          Button('退出登录')
            .width('100%')
            .height(44)
            .fontSize(15)
            .backgroundColor('#FCEAEA')
            .fontColor('#C93A3A')
            .borderRadius(10)
            .onClick(() => {
              this.doLogout();
            })
        }
        .width('100%')
        .padding(16)
        .backgroundColor('#FFFFFF')
        .borderRadius(14)
        .alignItems(HorizontalAlign.Start)
      }
      .padding(14)
      .width('100%')
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#F4F6F8')
  }
}
