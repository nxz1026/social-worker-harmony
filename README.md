# social-worker-harmony · 社工工作台鸿蒙客户端（MVP）

面向一线社工外勤场景的 **HarmonyOS Stage Model（API 12+）** 客户端：采用 **「原生 ArkTS 4 大高频外勤页 + ArkWeb 兜底重页面」** 混合架构，直接复用 `social-worker` v6 服务端 API。

- 上游业务仓库：`social-worker`（`https://shegong.me/sw-api`）
- 客户端仓库：`https://github.com/nxz1026/social-worker-harmony`
- 当前状态：**MVP 工程骨架与核心页面已落地，待 Windows DevEco Studio 真机签名联调与内部测试**

> [!WARNING]
> **接口代差待办（v6 → v7 迁移清单）**：当前 `entry/src/main/ets/common/ApiClient.ets` 仍调用旧版 v6 路由（`/api/dashboard`、`/api/projects/{p}/activities`、`/api/projects/{p}/activities/{a}/field-notes`、`/api/sw/photos/upload`）。上真机联调前请按以下顺序对齐服务端 `/api/v7/*`：
> 1. `/api/dashboard` → `/api/v7/dashboard`
> 2. `/api/projects/{p}/activities` → `/api/v7/projects/{project_id}/units`
> 3. `/api/projects/{p}/activities/{a}/field-notes` → `/api/v7/units/{unit_id}/notes`
> 4. `/api/sw/photos/upload` → `/api/v7/units/{unit_id}/inbox`（multipart 上传自动 OCR 分拣）
> 5. 同步适配 DTO 字段与 `unit_id` / `project_id` 主键（并保留 `/api/copilot/*`、`/api/people/*`、`/api/client/*` 复用）。

## 核心功能

1. **极简登录 + 30 天长效会话**：登录请求携带 `client_type: "harmony"`，服务端签发 30 天滑动续期会话（退出或禁用账号立即吊销）。
2. **Tab 1 · AI 助手**：对接 `/api/copilot/chat`（继承用户隔离 Skill），支持快捷提问、动作确认/撤回卡片与「按住说话」（**Core Speech Kit 主通道 + 服务端 `/api/sw/transcribe` `faster-whisper` 兜底**）。
3. **Tab 2 · 外勤现场**：当前项目/活动选择器（超 4 小时防传串提醒）、一键拍照/相册多选上传、弱网/断网沙箱**离线待传队列**、文字/语音现场速记。
4. **Tab 3 · 居民走访**：待回访居民筛选、关键词搜索、按需解锁隐私号码并拉起系统拨号、新增走访记录。
5. **Tab 4 · 待办·我的 + ArkWeb 兜底页**：今日待办与预警卡片，点击活动或完整工作台通过 `WebDetailPage`（ArkWeb + 轻量 `window.SW_HOST` + 移动适配 CSS）复用 15 项核对与文档预览；内置脱敏日志上报与提醒轮询。

## 文档导航

- [04-v6-需求分析与架构实施方案.md](docs/04-v6-需求分析与架构实施方案.md) — 已确认决策、三端分工、服务端 2 项新增契约与工程结构
- [05-Windows-DevEco真机调试指南.md](docs/05-Windows-DevEco真机调试指南.md) — Windows 拉取、自动签名、真机安装与 6 步验收清单
- 历史调研基线：`docs/01-product-and-web.md`、`docs/02-api-and-auth.md`、`docs/03-harmony-and-mvp.md`
