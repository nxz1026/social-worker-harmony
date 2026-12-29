import { UIAbility, AbilityConstant, Want } from '@kit.AbilityKit';
import { window } from '@kit.ArkUI';
import { AppConfig } from '../common/AppConfig';
import { OfflineQueue } from '../common/OfflineQueue';
import { TelemetryService } from '../common/TelemetryService';
import { VoiceService } from '../common/VoiceService';

export default class EntryAbility extends UIAbility {
  private initPromise: Promise<void> | null = null;

  onCreate(_want: Want, _launchParam: AbilityConstant.LaunchParam): void {
    this.initPromise = this.bootstrap();
  }

  private async bootstrap(): Promise<void> {
    try {
      const cfg = AppConfig.getInstance();
      await cfg.init(this.context);
      await OfflineQueue.getInstance().init(this.context);
      TelemetryService.getInstance().log('info', 'ability', '应用启动');
    } catch (e) {
      const err = e as Error;
      TelemetryService.getInstance().log('error', 'ability', `初始化失败: ${err.message}`);
    }
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    const ready = this.initPromise !== null ? this.initPromise : this.bootstrap();
    this.initPromise = ready;
    ready.then(() => {
      this.loadStartPage(windowStage);
    }, () => {
      this.loadStartPage(windowStage);
    });
  }

  private loadStartPage(windowStage: window.WindowStage): void {
    const startPage = AppConfig.getInstance().hasSession() ? 'pages/Index' : 'pages/LoginPage';
    windowStage.loadContent(startPage, (err) => {
      if (err && err.code !== 0) {
        TelemetryService.getInstance().log('error', 'ability', `页面加载失败: ${err.message}`);
      }
    });
  }

  onDestroy(): void {
    TelemetryService.getInstance().stopPolling();
    VoiceService.getInstance().shutdown();
  }
}
