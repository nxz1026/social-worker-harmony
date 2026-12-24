import { UIAbility, AbilityConstant, Want } from '@kit.AbilityKit';
import { window } from '@kit.ArkUI';
import { AppConfig } from '../common/AppConfig';
import { OfflineQueue } from '../common/OfflineQueue';
import { TelemetryService } from '../common/TelemetryService';

export default class EntryAbility extends UIAbility {
  async onCreate(_want: Want, _launchParam: AbilityConstant.LaunchParam): Promise<void> {
    const cfg = AppConfig.getInstance();
    await cfg.init(this.context);
    await OfflineQueue.getInstance().init(this.context);
    TelemetryService.getInstance().log('info', 'ability', '应用启动');
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    const startPage = AppConfig.getInstance().hasSession() ? 'pages/Index' : 'pages/LoginPage';
    windowStage.loadContent(startPage, (err) => {
      if (err && err.code !== 0) {
        TelemetryService.getInstance().log('error', 'ability', `页面加载失败: ${err.message}`);
      }
    });
  }

  onDestroy(): void {
    TelemetryService.getInstance().stopPolling();
  }
}
