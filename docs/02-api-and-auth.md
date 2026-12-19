# API 与认证调研

## 1. 结论

- 客户端应使用 HTTPS 访问 `https://<host>/sw-api`；生产环境是 `https://shegong.me/sw-api`，机构自建时应允许配置服务器地址。
- 需要写操作的客户端优先走**用户登录会话**：`POST /api/login` 获取 token，后续请求带 `x-token`。会话有效期由服务端配置（当前 `token_ttl_hours: 12`），没有 refresh token，过期后需要重新登录。
- API Key 适合只读查询或受控自动化；签发、列表、吊销以及用户/审计等管理接口只接受 Web 登录会话。
- 客户端要同时处理 `/api/*`（Web 业务端点）和 `/api/sw/*`（Agent/生成端点）。两者共用 `current_user`，认证方式兼容 `x-token`、Bearer Key 和 `x-api-key`。
- 上传和生成是客户端的主要复杂点：图片有去重、压缩、日期、批次和大小限制；长耗时生成要用 `async: true` 加任务轮询，不能假设一返回就有成品。

## 2. 网络接入

| 项 | 值 |
|---|---|
| API Base | `https://<host>/sw-api` |
| Web 管理界面 | `https://<host>/app/` |
| 生产主机 | `shegong.me`（文档中 `<host>` 为占位符） |
| 协议 | HTTPS（TLS 1.2/1.3），公网证书为 Let's Encrypt，常规系统信任即可 |
| 上游服务 | 本机 `127.0.0.1:8001`，不对外暴露 |
| 反向代理超时 | `proxy_read_timeout 300s` |
| LLM 单次调用超时 | 240s |
| 客户端建议超时 | 普通请求 30–60s；生成/上传请求至少 300s，或改用异步任务 |
| 上传限制 | 活动文件单文件 20 MB；照片单张 20 MB、单批最多 60 张且合计 120 MB；zip 本体 20 MB、解压后 500 MB、最多 2000 条 |
| 请求体 | JSON 用 `Content-Type: application/json`；文件用 `multipart/form-data` |

### 2.1 认证头

| 头 | 值 | 适用 |
|---|---|---|
| `x-token` | 登录返回的 session token | Web 登录会话；管理端点只认这个 |
| `Authorization` | `Bearer sk-sw-xxx` | API Key |
| `x-api-key` | `sk-sw-xxx` | API Key 的等价写法，与 Authorization 二选一 |

注意：只要请求带了 `sk-sw-` 开头的 API Key，服务端不会回退到同请求里的 `x-token`；一个错误的 Key 不会被旧 session 悄悄放行。

## 3. 用户登录与会话

### 3.1 登录

```http
POST /sw-api/api/login
Content-Type: application/json

{"username":"<用户名>","password":"<密码>"}
```

成功返回：

```json
{"token":"<session-token>","username":"<用户名>","role":"editor"}
```

后续请求：

```http
GET /sw-api/api/me
x-token: <session-token>
```

`GET /api/me` 返回：

```json
{
  "id": 12,
  "username": "...",
  "real_name": "...",
  "role": "editor",
  "projects": {"惠民社区保障资金项目": "write"}
}
```

### 3.2 会话约束

- 当前配置的 token 有效期是 12 小时（`config/api.yaml` 的 `token_ttl_hours`）。
- 登录失败限流：同一账号 + IP 在 15 分钟内失败 10 次后暂时锁定。客户端不要在密码错误时自动重试。
- 服务端不返回 refresh token；过期请求会得到 401，Web 端会清除 `sw_token` 并回到登录页。原生客户端也应按同样方式清理会话并提示重新登录。
- `POST /api/logout` 会删除服务端 session；旧 token 立即失效，不只是清本地缓存。客户端退出时应调用它，再清本地 token。
- 登录请求中的 `user-agent` 会被记录到 session；原生客户端可带应用标识，但不要伪造浏览器 UA 作为安全措施。
- 不要把 token 放在 URL、日志、崩溃上报或剪贴板中。建议只存在应用私有存储；如果使用 ArkWeb 内的 Web 页面，注意 WebView 的 `localStorage` 数据同样属于应用数据，需在退出时清理。

## 4. API Key

- 格式 `sk-sw-...`；由管理员在 Web 会话中调用 `POST /api/sw/keys` 签发，明文只在签发时返回一次。
- API Key 默认继承所属用户的角色和项目权限；可以通过 `scopes: ["readonly"]` 显式限制为只读。
- API Key 不能访问：
  - 用户管理、项目授权、审计、AI 看板等管理接口；
  - API Key 的签发、列表、吊销；
  - 需要“仅 Web 会话”的飞书绑定等端点。
- 只读 Key 仍能读项目、活动、核对、检索和下载；不能生成、上传、改状态或跑 LLM。
- 如果客户端要支持“提交审阅、上传照片、生成材料”，不要只发一个只读 Key；应使用用户登录会话，或明确签发可写 Key 并评估泄露风险。

## 5. 权限判定

服务端有三层判断，客户端应把它们当作最终事实：

1. **账号角色**：`admin` / `editor` / `viewer`。
2. **项目权限**：`projects` 字典中每个项目的 `readonly` / `write`；admin 对所有项目恒为 `write`。
3. **API Key 只读标记**：`scopes` 包含 `readonly` 时，所有写操作拒绝。

典型错误：

- `401`：未登录、token 过期、API Key 无效。
- `403 FORBIDDEN`：无该项目权限。
- `403 READONLY`：项目只读或 API Key 只读。
- `404 PROJECT_NOT_FOUND` / `ACTIVITY_NOT_FOUND`：项目或活动目录不存在。
- `409 NEED_FORCE`：目标文件已有 `reviewed` / `signed` / `edited` / `imported` 状态，覆盖需要显式 `force: true`。
- `409 DUPLICATE_BATCH`：24 小时内同活动 + 同日期 + 同场景的重复批次。

## 6. 客户端常用端点

### 6.1 只读入口

| 方法 | 路径 | 用途 |
|---|---|---|
| GET | `/api/sw/capabilities` | 免认证能力自述，检查服务可用性和接口清单 |
| GET | `/api/me` | 当前用户、角色、项目权限 |
| GET | `/api/projects` | 项目列表（Web 端使用） |
| GET | `/api/sw/projects` | Agent 视图的项目列表，含 `total` / `items` |
| GET | `/api/projects/{name}` | 单个项目详情 |
| GET | `/api/projects/{name}/activities` | 项目活动列表 |
| GET | `/api/sw/projects/{name}/activities` | 计划活动、实际目录、缺失/多余活动 |
| GET | `/api/projects/{name}/activities/{dirname}` | 活动详情、文件、15 项核对、工作流 |
| GET | `/api/projects/{name}/activities/{dirname}/files` | 活动文件清单 |
| GET | `/api/projects/{name}/activities/{dirname}/workflow` | 督导审阅状态与批注历史 |
| GET | `/api/projects/{name}/activities/{dirname}/field-notes` | 现场速记列表 |
| GET | `/api/search?q=&project=&limit=` | 项目/知识库检索；`limit` 默认 10，上限 50 |
| GET | `/api/kb/public/docs` | 公共知识库文档列表 |
| GET | `/api/kb/public/search?q=` | 公共知识库检索 |
| GET | `/api/docs` | 文档库列表 |
| GET | `/api/dashboard` | 仪表盘/预警聚合数据（Web 工作台） |
| GET | `/api/projects/{name}/export-pack` | 导出整项目验收包 ZIP（流式下载） |

- 项目名和活动目录名包含中文，必须按路径段做 URL 编码；不能简单拼接到 query 里。
- 活动详情已包含 `workflow` 和 `check`；不要为了显示状态再单独发两次请求，除非需要历史记录或强一致刷新。

### 6.2 写入口

| 方法 | 路径 | 用途 | 备注 |
|---|---|---|---|
| POST | `/api/projects/{name}/activities` | 新建活动 | 请求体含活动名/目录名等，具体字段以 Web 调用和 OpenAPI 为准 |
| PATCH | `/api/projects/{name}/activities/{dirname}` | 修改活动元数据 | 需项目 `write` |
| POST | `/api/projects/{name}/activities/{dirname}/review` | 标记 15 项核对/签字 | `item` 1–15、`note`、`signed`、`scan`；`clear: true` 可撤销 |
| POST | `/api/projects/{name}/activities/{dirname}/field-notes` | 追加现场速记 | `{text, source?, tag?}`，只收文本 |
| POST | `/api/projects/{name}/activities/{dirname}/workflow` | 督导审阅流转 | `{action, comment?, ai_precheck?}`；`approve` / `request_changes` 需 admin |
| POST | `/api/projects/{name}/activities/{dirname}/upload` | 上传活动文件 | multipart；单文件 ≤20 MB |
| POST | `/api/sw/photos/precheck` | 照片哈希预检 | 建议先查再传，避免重复上传 |
| POST | `/api/sw/photos/upload` | 批量上传照片 | multipart；`project` / `activity` / `shot_date` / `files` |
| POST | `/api/sw/photos/upload-archive` | 上传 zip 批量导入 | zip 一级目录名即活动目录名 |
| POST | `/api/sw/run` | 一步生成材料 | `template` 或 `task` 二选一；支持 `dry_run`、`async`、`force` |
| POST | `/api/sw/batch` | 批量操作 | `check` / `generate` / `readme` / `backfill_code` / `tidy` / `upload` |
| GET | `/api/sw/tasks/{id}` | 查询异步生成任务 | 仅 admin 或任务发起人可见 |

### 6.3 现场速记

```http
POST /sw-api/api/projects/{name}/activities/{dirname}/field-notes
x-token: <session>
Content-Type: application/json

{"text":"今天实到 32 位居民，张阿姨反馈剪纸活动很解压","source":"web","tag":"现场"}
```

返回 `{"ok":true,"note":{...}}`。

重要限制：该端点只接受 `text`，不接受音频或图片附件。飞书通道可以把语音转成文本后写入，但客户端不能直接 POST 一个音频文件到 `field-notes`。如果要做原生“按住说话”，需要：

- 在服务端新增音频上传/转写端点并接入现有 `field_notes`；或
- 在端侧做语音识别，再将文本提交；或
- 继续让社工通过飞书发送语音，客户端只展示已转写的速记。

### 6.4 照片上传

字段和限制：

- `project`、`activity`、`shot_date` 必填；`shot_date` 格式 `YYYY-MM-DD`，不能晚于今天。
- `files` 可重复多个，最多 60 张，单张 ≤20 MB，整批 ≤120 MB。
- 可选 `scene`、`note`、`allow_duplicate`、`compress`（默认 `true`，压缩到 2560px q95）。
- 服务端不读 EXIF；拍摄日期由客户端传入。
- 三层去重：同名文件、sha256 重复、24 小时内同活动+同日期+同场景的整批重复。
- 先调 `POST /api/sw/photos/precheck` 提交 sha256 列表，可提前发现重复；预检不落盘。
- 上传成功返回 `saved`、`skipped`、`paths`；不要假设上传数量等于请求文件数。

### 6.5 生成与异步任务

`POST /api/sw/run` 两种模式：

- 模式 A：`{"project","activity","template","data","dry_run"}`，确定性填模板，不调 LLM。
- 模式 B：`{"project","activity","task","style"}`，调用 LLM 生成文字；`task` 如 `brief`、`plan`、`summary`、`supervision`、`notice`。

长耗时任务（带图简报、LLM 写作）建议传 `"async": true`：服务端返回 HTTP 202 和 `task_id`，客户端轮询 `GET /api/sw/tasks/{task_id}`，读取 `status`（`pending` / `running` / `done` / `failed`）、`stage`、`percent`、`result`、`error`。同步模式可能接近 240 秒，移动端应使用异步模式或至少设置 300 秒以上超时。

`/api/sw/run` 的覆盖保护：目标文件已存在且活动状态为 `reviewed` / `signed` / `edited` / `imported` 时返回 409 `NEED_FORCE`；只有确认覆盖才带 `force: true`。客户端应把该错误提示给用户，不能自动强制覆盖。

## 7. 错误格式与客户端处理

`/api/sw/*` 的错误通常形如：

```json
{"error":{"code":"READONLY","message":"项目只读，不能执行写操作","hint":"..."}}
```

客户端应：

- 统一登录失效：401 且不是登录请求时清 session 并回到登录页；
- 展示 `message`，不要只显示 HTTP 状态码；
- 对 `NEED_FORCE`、`DUPLICATE_BATCH`、`PROJECT_NOT_FOUND`、`READONLY` 分别引导用户处理；
- 对 409 不要自动重试；
- 对上传请求做本地大小校验和重试上限，避免现场网络抖动导致重复批次。

## 8. 对客户端的接口建议

1. **登录用用户会话**，不要默认用 API Key 替代登录。
2. **读接口优先用 Web 端点**（`/api/projects/...`），因为 Web 页面已经验证过这些端点与界面字段的对应关系；生成操作走 `/api/sw/run` 或对应活动端点。
3. **活动详情一次取全**：活动详情接口已带 `files`、`dirs`、`check`、`workflow`，适合移动端一屏展示。
4. **把长时间任务异步化**：LLM 生成用 `async: true` + 轮询；客户切后台后应能恢复查询，而不是依赖一个长连接。
5. **不要重复实现业务规则**：15 项核对、签字补位、权限、去重和覆盖保护都以服务端返回为准。
6. **为未来预留接口版本探测**：启动时调用免认证的 `/api/sw/capabilities`，记录 `git_sha` 和接口清单，服务升级后便于发现不兼容。

## 9. 未确认项

- HarmonyOS 客户端在机构网络中对 `shegong.me` 的证书信任与代理配置，需要在目标设备验证。
- 是否允许客户端保存登录会话超过 12 小时；目前没有 refresh token，若需要长期免登录，需要服务端新增能力。
- 现场语音如果要求原生录音，服务端目前没有通用 REST 转写接口，需要另行设计。
- `/api/sw/run` 的 `async` 任务在不同客户端/会话下的权限和结果保留期限，需在服务端版本确认后再定客户端轮询策略。
- 生产环境是否开放 CORS 与客户端无关，但自建开发环境需要确认 API 域名和端口。
