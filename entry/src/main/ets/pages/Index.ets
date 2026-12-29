import { router, promptAction } from '@kit.ArkUI';
import { ApiClient } from '../common/ApiClient';
import { AppConfig } from '../common/AppConfig';
import { OfflineQueue } from '../common/OfflineQueue';
import { TelemetryService } from '../common/TelemetryService';
import { ClientEvent } from '../common/Models';
import { FieldTab } from '../components/FieldTab';
import { DashboardTab } from '../components/DashboardTab';
import { PeopleTab } from '../components/PeopleTab';

@Entry
@Component
struct Index {
  @State currentIndex: number = 0;
  @State activeProjectId: string = AppConfig.getInstance().lastProjectId;
  @State activeProjectName: string = AppConfig.getInstance().lastProjectName;
  @State activeUnitId: string = AppConfig.getInstance().lastUnitId;
  @State activeUnitTitle: string = AppConfig.getInstance().lastUnitTitle;
  @State pendingCount: number = OfflineQueue.getInstance().count();

  aboutToAppear(): void {
    ApiClient.getInstance().setUnauthorizedHandler(() => {
      promptAction.showToast({ message: '登录已过期，请重新登录' });
      router.replaceUrl({ url: 'pages/LoginPage' });
    });

    if (AppConfig.getInstance().isContextStale()) {
      promptAction.showToast({ message: '距上次操作已超 4 小时，请在「现场采」确认当前活动' });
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
    ApiClient.getInstance().setUnauthorizedHandler(null);
  }

  @Builder
  tabLabel(title: string, idx: number) {
    Column({ space: 2 }) {
      Row({ space: 4 }) {
        Text(title)
          .fontSize(14)
          .fontWeight(this.currentIndex === idx ? FontWeight.Bold : FontWeight.Normal)
          .fontColor(this.currentIndex === idx ? '#2F7D6D' : '#6C726D')
        if (idx === 0 && this.pendingCount > 0) {
          Text(this.pendingCount > 99 ? '99+' : `${this.pendingCount}`)
            .fontSize(10)
            .fontColor('#FFFFFF')
            .backgroundColor('#BC434D')
            .borderRadius(8)
            .padding({ left: 5, right: 5, top: 1, bottom: 1 })
        }
      }
      Divider()
        .width(24)
        .strokeWidth(2)
        .color(this.currentIndex === idx ? '#2F7D6D' : Color.Transparent)
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
  }

  build() {
    Tabs({ barPosition: BarPosition.End, index: this.currentIndex }) {
      TabContent() {
        FieldTab({
          activeProjectId: $activeProjectId,
          activeProjectName: $activeProjectName,
          activeUnitId: $activeUnitId,
          activeUnitTitle: $activeUnitTitle,
          pendingCount: $pendingCount,
        })
      }
      .tabBar(this.tabLabel('现场采', 0))

      TabContent() {
        DashboardTab({
          activeProjectId: $activeProjectId,
          activeProjectName: $activeProjectName,
          activeUnitId: $activeUnitId,
          activeUnitTitle: $activeUnitTitle,
          currentTabIndex: $currentIndex,
          pendingCount: $pendingCount,
        })
      }
      .tabBar(this.tabLabel('活动待办', 1))

      TabContent() {
        PeopleTab()
      }
      .tabBar(this.tabLabel('居民走访', 2))
    }
    .barHeight(58)
    .barBackgroundColor('#FFFFFF')
    .onChange((idx: number) => {
      this.currentIndex = idx;
      this.pendingCount = OfflineQueue.getInstance().count();
    })
    .width('100%')
    .height('100%')
    .backgroundColor('#F9F7F3')
  }
}
