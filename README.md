# social-worker-harmony

`social-worker`（社工工作台）的 HarmonyOS 客户端调研仓库。当前处于**调研阶段**：先记录上游产品、Web 端、API 与 HarmonyOS 平台约束，再决定原型和实现范围。

- 上游业务仓库：`social-worker`（本地 `/home/ubuntu/DSH/social-worker`，线上能力自述 `git_sha` 为 `2e887ae`）
- 线上 Web：`https://shegong.me/app/`
- 线上 API：`https://shegong.me/sw-api`
- 调研基线：2026-12-19
- 客户端仓库：本仓库，独立于业务仓库，不修改上游业务代码

## 当前状态

| 项 | 状态 |
|---|---|
| 上游产品与 Web 端盘点 | 已完成，见 [产品与 Web 端调研](docs/01-product-and-web.md) |
| API、认证与权限梳理 | 已完成，见 [API 与认证调研](docs/02-api-and-auth.md) |
| HarmonyOS 适配路线与 MVP 建议 | 已完成初稿，见 [鸿蒙适配与 MVP 建议](docs/03-harmony-and-mvp.md) |
| HarmonyOS 工程与 HAP 构建 | 未开始；当前环境未验证 DevEco / SDK 构建链 |
| 原型与真机验证 | 未开始 |

## 结论速览

1. **先做 ArkWeb 外壳，还是直接原生 ArkTS？** 建议第一阶段做 ArkWeb 外壳加移动适配层：Web 端已有完整业务界面，接口面大，ArkWeb 能最快覆盖全流程；原生 ArkTS 更适合作为第二阶段的“现场采集”模块（拍照、离线草稿、语音等）。这是建议，尚未作为最终决策。
2. **认证可以使用 Web 登录会话。** 客户端用用户名和密码调用 `POST /api/login` 取得会话 token，后续请求带 `x-token`；也可由管理员签发 API Key，但 API Key 不能访问用户管理、Key 管理等仅 Web 会话端点。
3. **Web 端是桌面优先，不是移动优先。** 现有 CSS 有 `900px`、`640px` 断点，但没有底部导航、PWA manifest、Service Worker 或离线能力；窄屏下顶栏搜索会被隐藏，活动详情页信息密度高，需要专门做移动适配。
4. **现场速记接口只收文本。** 飞书通道支持语音转文字，但现有 `POST .../field-notes` 不接受音频文件；原生端要做“录音速记”，需要新增服务端接口或本地转写能力。
5. **预览和构建环境是现实约束。** 本机有 `ark-cli` 源码安装，但尚未在 DevEco Studio / HarmonyOS SDK 中完成 HAP 构建；参考项目使用 DevEco Studio 26.0.0、API 26 和真机验证，具体目标版本需确认。

## 文档

| 文档 | 内容 |
|---|---|
| [docs/README.md](docs/README.md) | 文档索引、来源与调研方法 |
| [docs/01-product-and-web.md](docs/01-product-and-web.md) | 产品定位、角色、业务流程、Web 功能地图与移动端差距 |
| [docs/02-api-and-auth.md](docs/02-api-and-auth.md) | 网络接入、登录与会话、权限、客户端会用到的端点与限制 |
| [docs/03-harmony-and-mvp.md](docs/03-harmony-and-mvp.md) | ArkWeb 与原生 ArkTS 方案比较、页面信息架构、MVP 范围、风险与待确认项 |

## 规划目录

```text
social-worker-harmony/
├── docs/                 # 调研文档（当前唯一内容）
├── entry/                # 后续 HarmonyOS 应用模块（待创建）
├── scripts/              # 构建、部署、真机调试脚本（待创建）
└── README.md
```

HAP 工程将在方案确认后创建；当前不提交无法构建的脚手架。

## 关联仓库与许可

- 业务仓库：`social-worker`，当前未附 `LICENSE`，README 中注明“内部研究/业务试用，商用联系作者”。
- 本仓库暂未添加 `LICENSE`：客户端是否复用上游代码、文档和品牌标识，以及对外开源范围，需要项目方先确认。
- 参考的 HarmonyOS 项目（`harmony-refs/` 下的 `cnzht_dsh-mobile-harmony` 等）仅作为技术路线参考，不复制其代码、图标或品牌资源。
