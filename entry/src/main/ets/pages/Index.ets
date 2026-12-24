import { router, promptAction } from '@kit.ArkUI';
import { ApiClient } from '../common/ApiClient';
import { AppConfig } from '../common/AppConfig';
import { OfflineQueue } from '../common/OfflineQueue';
import { TelemetryService } from '../common/TelemetryService';
import { ClientEvent } from '../common/Models';
import { CopilotTab } from '../components/CopilotTab';
import { FieldTab } from '../components/FieldTab';
import { PeopleTab } from '../components/PeopleTab';
import { DashboardTab } from '../components/DashboardTab';

@Entry
@Component
struct Index {
  @State currentIndex: number = 0;
  @State activeProject: string = AppConfig.getInstance().lastProject;
  @State activeActivity: string = AppConfig.getInstance().lastActivity;
  @State pendingCount: number = OfflineQueue.getInstance().count();

  aboutToAppear(): void {
    ApiClient.getInstance().setUnauthorizedHandler(() => {
      promptAction.showToast({ message: '登录已过期，请重新登录' });
      router.replaceUrl({ url: 'pages/LoginPage' });
    });

    if (AppConfig.getInstance().isContextStale()) {
      promptAction.showToast({ message: '距上次操作已超 4 小时，请在「现场」确认当前活动' });
    }

    TelemetryService.getInstance().startPolling((events: ClientEvent[]) => {
      const first = events[0];
      if (first) {
        promptAction.showToast({ message: `${first.title}: ${first.body}` });
      }
    });
  }

  aboutToDisappear(): void {
    TelemetryService.getInstance().stopPolling();
  }

  @Builder
  tabLabel(title: string, idx: number, badge: number = 0) {
    Column({ space: 2 }) {
      Row({ space: 4 }) {
        Text(title)
          .fontSize(14)
          .fontWeight(this.currentIndex === idx ? FontWeight.Bold : FontWeight.Normal)
          .fontColor(this.currentIndex === idx ? '#1D6F5E' : '#6A737D')
        if (badge > 0) {
          Text(`${badge}`)
            .fontSize(10)
            .fontColor('#FFFFFF')
            .backgroundColor('#D9534F')
            .borderRadius(8)
            .padding({ left: 5, right: 5, top: 1, bottom: 1 })
        }
      }
      Divider()
        .width(24)
        .strokeWidth(2)
        .color(this.currentIndex === idx ? '#1D6F5E' : Color.Transparent)
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
  }

  build() {
    Tabs({ barPosition: BarPosition.End, index: this.currentIndex }) {
      TabContent() {
        CopilotTab({
          activeProject: $activeProject,
          activeActivity: $activeActivity,
        })
      }
      .tabBar(this.tabLabel('AI 助手', 0))

      TabContent() {
        FieldTab({
          activeProject: $activeProject,
          activeActivity: $activeActivity,
          pendingCount: $pendingCount,
        })
      }
      .tabBar(this.tabLabel('外勤现场', 1, this.pendingCount))

      TabContent() {
        PeopleTab()
      }
      .tabBar(this.tabLabel('居民走访', 2))

      TabContent() {
        DashboardTab({
          pendingCount: $pendingCount,
        })
      }
      .tabBar(this.tabLabel('待办·我的', 3))
    }
    .barHeight(58)
    .barBackgroundColor('#FFFFFF')
    .onChange((idx: number) => {
      this.currentIndex = idx;
      this.pendingCount = OfflineQueue.getInstance().count();
    })
    .width('100%')
    .height('100%')
    .backgroundColor('#F4F6F8')
  }
}
