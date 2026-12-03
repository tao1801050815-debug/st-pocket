<p align="center">
  <img src="assets/app_icon.png" alt="ST Pocket 封面" width="220" />
</p>

# ST Pocket `v1.2.0` — 魔法典籍 × 液态玻璃 SillyTavern 独立移动客户端

> **无需连接电脑**的轻量级 Flutter 双端（Android / iOS）角色扮演与文字冒险客户端，原生兼容 SillyTavern 角色卡、世界书、预设与正则规则，支持整机 ZIP 备份恢复与 GitHub Actions 一键自动打包更新。

---

## 核心特性

### 1. 魔法典籍 × 高透液态玻璃 UI
- **动态矢量魔法书背景**：纯 Flutter `CustomPainter` 手绘上下对称鎏金卷草花纹、四角典籍角饰、慢速旋转的 12 宫星象魔法阵与微光星尘，任意分辨率超清锐利。
- **5 套主题色一键丝滑切换**：
  - **绯红鎏金**（默认 · 深绯红 + 鎏金）
  - **星辉蔚蓝**（深邃蓝 + 银蓝星光）
  - **圣洁羊皮**（象牙白羊皮纸亮色 + 暖金，自动适配深墨文字）
  - **翡翠秘境**（祖母绿 + 银绿鎏金）
  - **秘法星紫**（暗夜奥术紫 + 鎏金）
- **高透明度液态玻璃交互**：全界面采用 `BackdropFilter` 高透折射毛玻璃卡片、悬浮胶囊玻璃底栏、按压微缩放弹性反馈、平滑页面转场与丝滑思考块折叠动效。

### 2. 100% 手机独立运行，多 API 配置档一键切换
- **多组 API 配置档**：支持保存多套云端接口配置（如 DeepSeek、OpenAI、OpenRouter、Gemini 兼容端点、硅基流动、第三方中转站），一键切换无需重复填写 Key，支持一键拉取模型列表与流式 SSE 输出。
- **纯本地数据存储 & 整机 ZIP 备份恢复**：角色卡、头像、世界书、设置与多会话 `.jsonl` 聊天记录全部存在手机本地，支持**一键导出整机 `.zip` 备份**与**跨设备一键恢复**（自动修复头像本地路径）。

### 3. 深度兼容 SillyTavern 生态
- **角色卡一键导入**：内置纯 Dart PNG `tEXt` 元数据解析器，支持直接导入 **`.png`（兼容 V3 `ccv3` 与 V1/V2 `chara`，原图直接存为头像）** 及 **`.json`** 角色卡。
- **世界书递归触发引擎**：支持导入 `.json` 世界书，支持全局启用或单角色绑定，支持常驻条目、关键词/正则匹配、次级过滤以及**最多 3 轮递归触发**；聊天页右上角可随时查看本次命中条目。
- **SillyTavern 预设 JSON 导入**：支持导入社区 OpenAI / Chat Completion 预设 `.json`，自动提取启用的系统提示词与采样参数。
- **正则替换引擎（Regex）**：支持手动创建或直接导入 SillyTavern 正则 `.json`（兼容 `/pattern/flags` 与 `$1` 捕获组），可分别作用于界面显示清洗与发送给模型的历史上下文。
- **推理模型与修仙面板友好**：
  - 默认 `Max Tokens = 4096`（一键可切 `2048` / `4096` / `8192` / `16384`），避免思维链模型被截断；
  - 思维链（`reasoning_content` / `thinking` / `<think>` 标签）自动分离并默认折叠；
  - 双引擎富文本渲染：自动将 `\fcolorbox` / `\colorbox` 修仙/RPG LaTeX 面板渲染为自适应手机宽度的原生卡片，标准数学公式由 `flutter_math_fork` 渲染。

---

## 快速使用

1. **安装 App**：
   - **Android**：前往本仓库右侧 **Releases** 下载最新的 `ST-Pocket-Android.apk` 直接安装；
   - **iOS（推荐软件源订阅，一键更新）**：在 **全能签（ESign）/ 轻松签 / AltStore / SideStore / Feather** 中添加软件源地址：
     ```text
     https://raw.githubusercontent.com/tao1801050815-debug/st-pocket/main/apps.json
     ```
     添加后直接搜索 **ST Pocket** 下载签名安装，以后每次发布新版本在软件源里刷新即可一键覆盖更新（无需手动导 IPA）。
2. **配置 API**：打开 App → 底部 **「设置」** → 填好 OpenAI 兼容 `Base URL`、`API Key` 与模型名（可点击「拉取列表」或新增多组配置档）。
3. **导入角色卡 / 世界书 / 预设 / 正则**：
   - 底部 **「角色」** → 右上角 **「导入角色」** 选择 `.png` / `.json`（聊天软件传 `.png` 需发**原图/文件**）；
   - 底部 **「世界书」** → 右上角 **「导入世界书」** 选择 `.json`，开启全局或单独绑定给角色；
   - 底部 **「设置」** → 可按需导入 SillyTavern 预设 `.json`、正则 `.json` 或导出整机 `.zip` 备份。

---

## GitHub 自动打包与随时更新

本仓库内置 [.github/workflows/build-release.yml](.github/workflows/build-release.yml)：

- **日常更新（Push 到 `main`）**：自动运行 `flutter analyze` + `flutter test` + 构建 `ST-Pocket-Android.apk` 与 `ST-Pocket-iOS-Unsigned.ipa` 上传至 Actions Artifacts。
- **正式发版（推送 `v*` 标签）**：
  ```bash
  git tag v1.1.0
  git push origin v1.1.0
  ```
  自动创建 **GitHub Release** 并附上双端安装包（iOS 无签名 IPA 可通过 AltStore / SideStore / TrollStore 安装）。
- **应用内检查更新**：在「设置」页底部填入你的仓库名（如 `username/st-pocket`），点「检查更新」即可比对最新版本并复制下载链接。

---

## 更新日志

### v1.2.0
- 新增：云端 API + 本地 GGUF 离线双引擎（基于 `llamadart` / `llama.cpp`，支持 iOS Metal / Android Vulkan，内置 Qwen3-4B / Qwen3-1.7B / Gemma-3-4B 国内镜像断点续传下载与本地 `.gguf` 导入）
- 新增：生成时滚动行为 3 选 1（默认「生成完平滑滚回本次回复开头」，支持手动上滑智能暂停跟随与右下角「↓ 最新」悬浮按钮）
- 新增：聊天页沉浸式一体化视觉重构（`Stack` 全屏滚动 + 同色系深透液态玻璃计价栏与输入框 + 柔和渐隐过渡）
- 新增：继续生成、快捷回复栏、会话作者注释（Author's Note）、多套用户人设（Persona）、聊天记录搜索高亮跳转、会话重命名/删除/从消息开分支、生成完成震动反馈
- 修复：进入对话时无法稳定定位到最新一条消息的问题（改为按文件修改时间排序 + 记住上次会话 + 逐帧收敛定位）
- 修复：暗色主题下 Markdown 数字序号、标题、表格、删除线与链接发黑看不清的问题
- 修复：多轮长对话计费虚高问题，现自动解析上下文缓存命中（如 DeepSeek 1 折缓存价）并展示命中率与节省金额
- 优化：每次发布自动将本版中文更新说明同步至 GitHub Release、App 更新弹窗与全能签 `apps.json` 软件源

### v1.1.5
- 新增：聊天页顶部液态玻璃 Token 消耗、估算费用与 API 剩余余额实时状态条（点击可展开本轮/会话/累计消耗详情弹窗）
- 新增：多平台 API 剩余余额一键查询（支持 DeepSeek 官方、OpenRouter、硅基流动及通用 One-API/New-API 中转站）
- 新增：自定义单价、货币与手动预算/赠金自动扣减（适合 Gemini 每月 \$10 赠金或 OpenAI 官方等不支持 Key 直查余额的接口）
- 新增：SSE 流式对话自动请求并捕获服务端精确 `usage`，不返回时自动按中英混排本地估算兜底

### v1.1.4
- 新增：角色卡支持导入 `.txt` / `.md` 文本文件（自动兼容 JSON 格式文本与纯文本设定）
- 新增：支持直接粘贴文本 / 手动创建角色卡
- 优化：精简默认示例角色开场白文案

### v1.1.3
- 新增：Android 应用内带进度条直接下载 APK 并自动拉起系统安装器
- 新增：iOS 更新弹窗一键唤起全能签（ESign）、巨魔（TrollStore）直装或 Safari 直接下载 IPA

### v1.1.2
- 修复：检查更新按当前平台自动分流（iOS 自动复制 `.ipa` 下载地址，Android 自动复制 `.apk` 下载地址）
- 新增：启动 App 时自动静默检查 GitHub 新版本并弹窗提醒（支持「忽略此版」与设置开关）

### v1.1.1
- 新增：修仙 × 魔法 × RPG 融合风格正式 App 桌面图标（Android / iOS 全尺寸适配）与仓库封面图
- 优化：默认预置 GitHub 检查更新仓库地址，安装后一键可查新版本

### v1.1.0
- 新增：多组 API 配置档（一键切换、新增与删除，兼容旧版单配置迁移）
- 新增：SillyTavern 预设 `.json` 导入（自动解析 `prompts` 顺序与采样参数）
- 新增：正则替换引擎（支持手动创建与导入 ST 正则 `.json`，支持展示/提示词双作用域）
- 新增：整机数据 `.zip` 一键导出与跨设备恢复
- 优化：世界书支持最多 3 轮递归关键词触发

### v1.0.0
- 初始版本：魔法典籍矢量动态背景、5 套主题色、高透液态玻璃 UI、纯 Dart PNG 角色卡解析、世界书、流式对话、思维链折叠与 `\fcolorbox` 面板原生美化。

## License

[MIT](LICENSE)
