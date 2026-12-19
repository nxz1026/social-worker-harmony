# 调研文档索引

调研日期：2026-12-19（Asia/Shanghai）。对象是 `social-worker` 社工工作台及其 HarmonyOS 客户端适配可行性。

## 文档列表

| 文档 | 回答的问题 |
|---|---|
| [01-product-and-web.md](01-product-and-web.md) | 这个产品给谁用、解决什么、现有 Web 做到哪一步、手机端缺什么？ |
| [02-api-and-auth.md](02-api-and-auth.md) | 客户端如何接入、怎么认证、有哪些读写端点、有哪些限制？ |
| [03-harmony-and-mvp.md](03-harmony-and-mvp.md) | HarmonyOS 上做 ArkWeb 还是原生？MVP 先做什么、怎么验证？ |

## 事实来源

| 来源 | 位置 | 用途 |
|---|---|---|
| 上游产品说明 | `/home/ubuntu/DSH/social-worker/README.md` | 产品定位、核心模块、技术栈、接口规模 |
| API 使用文档 | `/home/ubuntu/DSH/social-worker/docs/API-使用说明.md` | 网络接入、认证、端点契约、上传限制 |
| Web 前端 | `/home/ubuntu/DSH/social-worker/web/` | 页面路由、交互、响应式现状 |
| 路由与认证实现 | `/home/ubuntu/DSH/social-worker/api/` | 角色、权限、会话、端点细节 |
| 线上能力自述 | `GET https://shegong.me/sw-api/api/sw/capabilities` | 免认证探测、线上版本与接口清单 |
| HarmonyOS 参考项目 | `/home/ubuntu/DSH/harmony-refs/cnzht_dsh-mobile-harmony/` | ArkWeb 外壳、注入层、构建与上架注意事项 |
| 本机工具链 | `ark-cli --version` | 已安装 0.1.4；未验证 HAP 构建 |

## 口径说明

1. **源码与线上可能不同步。** 调研时上游本地工作树 `HEAD` 为 `95c3cad`，领先 `origin/main` 3 个提交；线上 `capabilities` 返回的 `git_sha` 是 `2e887ae`。涉及接口行为时，优先以线上自述和 API 文档为准；涉及本地实现细节时，以对应文件为准。
2. **接口数有多种统计。** 上游 README 徽章写“112 个路径 / 136 个操作”，`API-使用说明.md` 2026-12-11 的对账写“102 路由 / 123 个 OpenAPI 操作”，本次运行 `scripts/stats.py` 输出“114 个路径”。三者统计口径不同，本文不把它们当作同一组数字使用，只说明接口面较大。
3. **未验证项会明确标注。** 涉及 HarmonyOS API 名称、应用市场上架规则、真机行为的结论，如果本次没有实际编译或运行，会写成“需验证”或“待确认”，不当作既成事实。
4. **不记录敏感信息。** 文档不包含账号、密码、API Key、session token、签名证书或真实项目成员信息。

## 复现方式

```bash
# 线上免认证能力自述
curl -sS https://shegong.me/sw-api/api/sw/capabilities

# 上游仓库状态
git -C /home/ubuntu/DSH/social-worker status --short --branch
git -C /home/ubuntu/DSH/social-worker log -5 --oneline

# Web 响应式与移动端能力
grep -RInE '@media|viewport|safe-area' /home/ubuntu/DSH/social-worker/web
find /home/ubuntu/DSH/social-worker/web -iname '*manifest*' -o -iname '*service*worker*'

# HarmonyOS 工具链
ark-cli --version
```
