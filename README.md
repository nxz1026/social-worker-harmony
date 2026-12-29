# social-worker-harmony · 社工工作台鸿蒙室外采集端（v0.2.0）

> [!NOTE]
> **维护态 / 冻结说明（2026-12-29）**：移动端室外采集主线已统一收敛至 `social-worker` 的 **Web / PWA 移动端（`/app/#/m/*`）**。本仓暂冻结业务 UI 同步迭代，并已关闭后台事件轮询以避免抢消费桌面端督导通知。仅当未来存在纯血鸿蒙政企硬合同时，再按纯原生硬件采集插件方向重启。

面向一线社工外勤场景的 **HarmonyOS Stage Model（API 12+）** 原生采集器：聚焦 **「室外活动采集 + 活动待办 + 居民走访」** 3 大核心场景，全量对接 `social-worker` **v7** 服务端 API（`/api/v7/*`），不再内置 ArkWeb 重页面或 AI 助手。

- 上游业务仓库：`social-worker`（`https://shegong.me/sw-api`）
- 客户端仓库：`https://github.com/nxz1026/social-worker-harmony`
- 当前状态：**已完成 v7 全量迁移与 3-Tab 室外采集器重构，待 Windows DevEco Studio 真机签名联调**

## 核心功能（3 Tab 采集器）

1. **Tab 1 · 现场采（默认首屏）**
   - **防传串活动上下文**：按 `project_id / unit_id` 绑定，超 4 小时强提醒并支持「确认无误」；支持现场**临时新建活动**（`POST /api/v7/projects/{pid}/units`）。
   - **双入口多模态采集**：`cameraPicker` 现场拍照 + `PhotoViewPicker` 相册多选（最多 9 张），直传统一收件箱 `POST /api/v7/units/{uid}/inbox`（`auto_apply=true`），服务端自动 EXIF 转正压缩、OCR 识横幅/票据/签到表并归档。
   - **分拣回执 & 1 秒打物资标**：上传即返回分类回执与红黄灯体检结果；已采照片区支持缩略图缓存预览、报销物资胶囊点标（`PUT /api/v7/assets/{aid}/tags`）与误传一键移除（`DELETE /api/v7/units/{uid}/assets/{aid}`）。
   - **语音 & 文字速记**：**Core Speech Kit 主通道 + 服务端 `/api/sw/transcribe` `faster-whisper` 兜底**，速记直入收件箱自动提取人数/亮点。
   - **现场轻量事实速填**：折叠卡片快速填报实到人数、志愿者数、举办日期、满意度份数与活动地点（`PUT /api/v7/units/{uid}/facts`）。
   - **离线防丢队列**：弱网/断网照片与速记落盘应用沙箱，支持展开查看失败原因、单条删除与一键续传。
2. **Tab 2 · 活动待办 · 我的**
   - 对接 `GET /api/v7/dashboard`，展示项目数/活动数/离线待传数、待办预警与近期活动；点条目直接切换回「现场采」对应活动；管理员支持对 `pending_review` 一键通过。
   - 内置账号/服务器/设备 ID 展示与退出登录。
3. **Tab 3 · 居民走访**
   - 待回访/全部居民筛选、关键词搜索、`POST /api/people/{id}/reveal` 解锁隐私号码拉起系统拨号、文字与语音记走访。
4. **30 天长效会话**：登录请求携带 `client_type: "harmony"`，服务端签发 30 天滑动续期会话（退出或禁用账号立即吊销）。

## 视觉风格

统一对齐 Web / H5 端「**柔禾暖屿**」设计色板：`#F9F7F3` 暖燕麦底色、`#FFFFFF` 卡片、`#2F7D6D` 鼠尾草绿主色、`#ECF7F2` 主色浅底。

## 文档导航

- [05-Windows-DevEco真机调试指南.md](docs/05-Windows-DevEco真机调试指南.md) — Windows 拉取、自动签名、真机安装与 v7 验收清单
- 历史调研与 v6 归档：`docs/01-product-and-web.md`、`docs/02-api-and-auth.md`、`docs/03-harmony-and-mvp.md`、`docs/04-v6-需求分析与架构实施方案.md`
