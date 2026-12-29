# Windows DevEco Studio 真机调试与内部测试指南（v0.2.0）

## 一、环境准备（Windows）

1. 安装 **DevEco Studio**（5.0 / API 12 及以上，或更高兼容版本）。
2. 打开 DevEco Studio，在 **SDK Manager** 中确认已安装 HarmonyOS SDK（API 12+）。
3. 准备一台鸿蒙真机（打开「开发者选项 → USB 调试」）或创建 Phone 模拟器。

## 二、拉取与打开工程

在 Windows PowerShell 中执行：

```powershell
git clone https://github.com/nxz1026/social-worker-harmony.git
```

打开 DevEco Studio → **Open** → 选择 `social-worker-harmony` 根目录。等待 hvigor 同步完成。

## 三、自动签名（内部测试）

1. 打开 **File → Project Structure → Signing Configs**。
2. 勾选 **Automatically generate signature**，按提示登录华为账号完成调试签名（内部测试无需上架证书）。
3. 如 `build-profile.json5` 中的 `compatibleSdkVersion` / `targetSdkVersion` 高于或低于你本机 SDK 版本，在 Project Structure 中对齐到本机已安装的 SDK 版本。

## 四、运行与安装

1. 连接真机（或启动模拟器），在顶部设备下拉框选中目标设备。
2. 点击 **Run 'entry'** 编译安装「社工工作台」。
3. 首次启动进入登录页，默认连接 `https://shegong.me`（可点击「切换服务器地址」改到测试/私有化域名）。

## 五、内部测试 6 步验收清单（v7 3-Tab 室外采集器）

1. **长效会话**：登录成功后杀掉 App 重开，确认直接进入首页默认「现场采」Tab（服务端签发 30 天滑动续期会话）。
2. **上下文与临时新建活动**：点「切换」选择项目/活动；尝试「＋ 临时新建」创建一条测试活动，确认自动选中。
3. **拍照/相册 + 分拣回执 + 打标/删图**：
   - 点「📷 现场拍照」与「🖼 相册多选」上传图片至 v7 收件箱；
   - 确认返回分类回执与红黄灯提醒；
   - 在下方「本活动已采素材」区看到缩略图，可点报销物资胶囊打标、点「删」移除误传资产。
4. **语音速记与现场信息速填**：
   - 点「🎤 语音速记」录一段口述（含实到人数），确认转文字后提交入账；若设备无 Core Speech Kit，确认自动切换服务端 `faster-whisper` 兜底；
   - 展开「现场信息速填」修改实到人数/日期/地点并保存，确认服务端生效。
5. **弱网离线队列**：打开飞行模式提交一条速记和一张照片，确认顶部出现「离线待传队列」提示条及底部 Tab 红点角标；关闭飞行模式展开列表验证可单条删除，点「一键续传」确认全部补传成功。
6. **活动待办 & 居民走访**：
   - 切到「活动待办」Tab，点击任意待办或近期活动，确认自动切回「现场采」并选中对应活动；管理员可见「一键通过」；
   - 切到「居民走访」Tab，切换待回访/全部、搜姓名、点「📞 拨号」确认 `POST` 解锁隐私号码并拉起系统拨号，点「记走访」测试文字与语音录入。

## 六、常见问题

- **报错 `ohos.permission.MICROPHONE` 拒绝**：在系统设置 → 应用 → 社工工作台 → 权限中开启麦克风。
- **Core Speech Kit 报不支持**：属正常降级场景，会自动改走 AVRecorder 录音并上传至 `/api/sw/transcribe`。
- **提示 `PUT` 报错或 401**：确认服务端已部署最新 `social-worker`（已开放 `PUT /api/v7/units/{id}/facts` 与 `PUT /api/v7/assets/{id}/tags` 兼容），或退出重登刷新 token。
