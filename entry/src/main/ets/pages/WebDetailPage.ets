import { webview } from '@kit.ArkWeb';
import { router } from '@kit.ArkUI';
import { AppConfig } from '../common/AppConfig';

interface WebParams {
  hashPath?: string;
  title?: string;
}

/**
 * ArkWeb 兜底页：承载 15 项完整核对、文档预览与督导审阅等桌面重页面，
 * 并注入 x-token 登录态、轻量 window.SW_HOST 与移动端安全区/触控适配样式。
 */
@Entry
@Component
struct WebDetailPage {
  private controller: webview.WebviewController = new webview.WebviewController();
  @State title: string = '详情';
  @State targetUrl: string = '';

  aboutToAppear(): void {
    const params = router.getParams() as WebParams | undefined;
    const hashPath = params && params.hashPath ? params.hashPath : '#/dashboard';
    this.title = params && params.title ? params.title : '工作台详情';
    this.targetUrl = AppConfig.getInstance().webAppUrl(hashPath);
  }

  private injectBridgeAndMobileCss(): void {
    const cfg = AppConfig.getInstance();
    const safeToken = cfg.token.replace(/'/g, "\\'");
    const script = `
      (function() {
        try {
          if ('${safeToken}' && !localStorage.getItem('token')) {
            localStorage.setItem('token', '${safeToken}');
          }
          window.SW_HOST = window.SW_HOST || {
            platform: 'harmonyos',
            version: '0.1.0',
            isDesktop: false
          };
          var styleId = 'sw-harmony-mobile-css';
          if (!document.getElementById(styleId)) {
            var st = document.createElement('style');
            st.id = styleId;
            st.textContent = 'body { -webkit-tap-highlight-color: transparent; } .table-wrap { overflow-x: auto; } button, .btn { min-height: 40px; }';
            document.head.appendChild(st);
          }
        } catch (e) {}
      })();
    `;
    try {
      this.controller.runJavaScript(script);
    } catch {
      // 忽略注入异常，不影响网页正常渲染
    }
  }

  build() {
    Column() {
      Row({ space: 12 }) {
        Button('返回')
          .height(36)
          .fontSize(14)
          .backgroundColor('#E8F1EE')
          .fontColor('#1D6F5E')
          .borderRadius(8)
          .onClick(() => {
            router.back();
          })

        Text(this.title)
          .fontSize(17)
          .fontWeight(FontWeight.Medium)
          .fontColor('#1F2933')
          .layoutWeight(1)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .width('100%')
      .height(52)
      .padding({ left: 12, right: 12 })
      .backgroundColor('#FFFFFF')

      Web({ src: this.targetUrl, controller: this.controller })
        .javaScriptAccess(true)
        .domStorageAccess(true)
        .fileAccess(true)
        .layoutWeight(1)
        .width('100%')
        .onPageEnd(() => {
          this.injectBridgeAndMobileCss();
        })
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#F4F6F8')
  }
}
