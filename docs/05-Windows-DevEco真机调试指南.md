# Windows DevEco Studio 真机调试与内部测试指南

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

## 五、内部测试 6 步验收清单

1. **长效会话**：登录成功后杀掉 App 重开，确认直接进入首页（服务端签发 30 天滑动续期会话）。
2. **AI 副驾 + 语音**：在「AI 助手」Tab 点击「🎤 语音」允许麦克风权限，说“看看我目前有哪些活动缺材料”，再点一次停止发送，确认收到回复；若设备无 Core Speech Kit，确认自动切换服务端 `faster-whisper` 兜底转写。
3. **外勤拍照与速记**：切到「外勤现场」Tab，先选项目与活动，点击「现场拍照上传」与「相册多选」，提交一条文字/语音速记。
4. **弱网离线队列**：打开飞行模式提交一条速记和一张照片，确认顶部出现「离线待传队列」提示条及 Tab 角标；关闭飞行模式点击「一键续传」，确认全部补传成功。
5. **居民走访**：在「居民走访」Tab 查看待回访列表，点「拨号」确认解锁隐私号码并拉起系统拨号界面，点「记走访」保存一条走访记录。
6. **ArkWeb 兜底**：在「待办·我的」Tab 点击活动或「打开完整 Web 工作台」，确认 15 项核对与文档预览正常加载，点左上角「返回」回到原生页。

## 六、常见问题

- **报错 `ohos.permission.MICROPHONE` 拒绝**：在系统设置 → 应用 → 社工工作台 → 权限中开启麦克风。
- **ArkWeb 白屏或跳转登录**：检查服务器地址是否为 `https://` 且证书有效；也可退出重登刷新 token。
- **Core Speech Kit 报不支持**：属正常降级场景，会自动改走 AVRecorder 录音并上传至 `/api/sw/transcribe`。
