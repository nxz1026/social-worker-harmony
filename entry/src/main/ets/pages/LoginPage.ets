import { router, promptAction } from '@kit.ArkUI';
import { AppConfig } from '../common/AppConfig';
import { ApiClient } from '../common/ApiClient';

@Entry
@Component
struct LoginPage {
  @State username: string = '';
  @State password: string = '';
  @State serverUrl: string = AppConfig.getInstance().baseUrl;
  @State showServerConfig: boolean = false;
  @State loading: boolean = false;
  @State errMsg: string = '';

  async doLogin(): Promise<void> {
    const u = this.username.trim();
    const p = this.password;
    if (u.length === 0 || p.length === 0) {
      this.errMsg = '请输入账号和密码';
      return;
    }
    this.loading = true;
    this.errMsg = '';
    try {
      const cfg = AppConfig.getInstance();
      await cfg.setBaseUrl(this.serverUrl);
      const res = await ApiClient.getInstance().login(u, p);
      if (!res.token || res.token.length === 0) {
        this.errMsg = '登录响应缺少会话凭证，请重试';
        return;
      }
      await cfg.saveSession(res.token, res.username, res.role);
      promptAction.showToast({ message: '登录成功（30 天免重复登录）' });
      router.replaceUrl({ url: 'pages/Index' });
    } catch (e) {
      const err = e as Error;
      this.errMsg = err.message ? err.message : '登录失败，请检查网络或账号';
    } finally {
      this.loading = false;
    }
  }

  build() {
    Column({ space: 18 }) {
      Blank().height(48)

      Column({ space: 8 }) {
        Text('社工工作台')
          .fontSize(30)
          .fontWeight(FontWeight.Bold)
          .fontColor('#2F7D6D')
        Text('室外活动采集 · 居民走访')
          .fontSize(15)
          .fontColor('#6C726D')
      }
      .alignItems(HorizontalAlign.Center)
      .width('100%')

      Column({ space: 14 }) {
        TextInput({ placeholder: '请输入工作台账号', text: this.username })
          .height(52)
          .fontSize(16)
          .borderRadius(12)
          .backgroundColor('#FFFFFF')
          .fontColor('#222926')
          .onChange((val: string) => {
            this.username = val;
          })

        TextInput({ placeholder: '请输入密码', text: this.password })
          .type(InputType.Password)
          .height(52)
          .fontSize(16)
          .borderRadius(12)
          .backgroundColor('#FFFFFF')
          .fontColor('#222926')
          .onChange((val: string) => {
            this.password = val;
          })

        if (this.errMsg.length > 0) {
          Text(this.errMsg)
            .fontSize(14)
            .fontColor('#BC434D')
            .width('100%')
        }

        Button(this.loading ? '正在登录...' : '登录工作台')
          .width('100%')
          .height(52)
          .fontSize(17)
          .fontWeight(FontWeight.Medium)
          .borderRadius(12)
          .backgroundColor('#2F7D6D')
          .fontColor('#FFFFFF')
          .enabled(!this.loading)
          .onClick(() => {
            this.doLogin();
          })

        Text('登录后保持 30 天免重复登录，可随时在「活动待办 · 我的」中退出。')
          .fontSize(13)
          .fontColor('#6C726D')
          .textAlign(TextAlign.Center)
          .width('100%')
      }
      .padding({ left: 24, right: 24 })
      .width('100%')

      Column({ space: 8 }) {
        Text(this.showServerConfig ? '收起服务器设置 ▲' : '切换服务器地址 ▼')
          .fontSize(14)
          .fontColor('#2F7D6D')
          .onClick(() => {
            this.showServerConfig = !this.showServerConfig;
          })

        if (this.showServerConfig) {
          TextInput({ placeholder: 'https://shegong.me', text: this.serverUrl })
            .height(46)
            .fontSize(14)
            .borderRadius(10)
            .backgroundColor('#FFFFFF')
            .fontColor('#222926')
            .onChange((val: string) => {
              this.serverUrl = val;
            })
        }
      }
      .padding({ left: 24, right: 24, top: 8 })
      .alignItems(HorizontalAlign.Center)

      Blank()
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#F9F7F3')
  }
}
