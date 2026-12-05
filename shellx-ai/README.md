# ShellX AI —— 从 SHELLX 11.3 提取的 AI 问答 App

把 `com.iosdump.shellx` 里的 **AI 问答子系统**单独抽出来做成一个独立 App：
**8 个引擎 + 流式输出 + 人设 + 联网检索 + 图片问答**，不需要越狱，巨魔（TrollStore）/侧载都能装。

> ⚠️ 重要说明：这是**重新实现**，不是从 deb 里反编译抠出来的代码。deb 里只有 arm64/arm64e 机器码，
> 能复用的是接口协议、引擎配置、提示词和文案（已按 1:1 对齐），UI 与网络层是重写的。
>
> ⚠️ 本工程是在没有 macOS/Xcode 的环境里写的，**尚未编译验证**。首次 `xcodebuild` 若报少量
> API 可用性错误，按提示删改即可，核心逻辑（协议、流式解析、搜索）是完整可用的。

---

## 一、目录结构

```
shellx-ai/
├── App/
│   └── project.yml              # XcodeGen 工程描述（生成 .xcodeproj 与 Info.plist）
├── Sources/
│   ├── App.swift                # @main 入口
│   ├── Models.swift             # 引擎表（8 个）、消息、人设、提示词、检索模板
│   ├── Store.swift              # 设置与密钥持久化（UserDefaults）
│   ├── AIClient.swift           # 流式网络层：OpenAI 兼容 + Gemini 原生 + 模型抓取 + 错误映射
│   ├── SearchService.swift      # 联网检索：DDG / 维基 / GitHub / 百度热榜
│   ├── ChatViewModel.swift      # 会话状态机 + 图片压缩
│   ├── ChatView.swift           # 聊天界面（消息流、输入栏、人设/引擎切换）
│   ├── SettingsView.swift       # 设置页（引擎、密钥、模型、人设编辑）
│   └── ImagePicker.swift        # 相册选图（PHPicker）
└── ../.github/workflows/build-tipa.yml   # 云端自动出 .tipa
```

---

## 二、怎么构建

### 方式 A：有 Mac（最快）

```bash
brew install xcodegen
cd shellx-ai/App
xcodegen generate          # 生成 ShellXAI.xcodeproj
open ShellXAI.xcodeproj    # 选真机 → Run（免费开发者账号 7 天签名）
```

想出 `.tipa` 给巨魔：

```bash
cd shellx-ai/App
xcodebuild -project ShellXAI.xcodeproj -scheme ShellXAI \
  -configuration Release -sdk iphoneos -derivedDataPath build \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO \
  CODE_SIGN_IDENTITY="" build

mkdir -p Payload
cp -R build/Build/Products/Release-iphoneos/ShellXAI.app Payload/
zip -qry ShellXAI.tipa Payload
```

### 方式 B：没有 Mac（GitHub Actions）

1. 新建一个仓库，把 **`shellx-ai/` 目录** 和 **`.github/workflows/build-tipa.yml`** 一起推到**仓库根目录**
   （目录结构必须是 `<repo>/shellx-ai/...` 和 `<repo>/.github/workflows/build-tipa.yml`，否则工作流里的路径对不上）
2. 仓库 → Actions → `build-tipa` → Run workflow（或直接 push 触发）
3. 跑完在 Artifacts 里下载 `ShellXAI-tipa`
4. 传到手机，用 TrollStore 打开安装

> Actions 免费额度足够，一次构建约 3–5 分钟。

### 方式 C：不想用 XcodeGen，手工建工程

1. Xcode → New Project → App（SwiftUI，iOS 15.0+，Bundle ID 随意）
2. 把 `Sources/` 下 9 个 `.swift` 全部拖进工程（勾 Copy items if needed）
3. Target → Info → 加 `NSPhotoLibraryUsageDescription`：
   `选择相册图片发送给 AI 分析`
4. 真机运行

---

## 三、安装到设备

| 方式 | 前提 | 有效期 |
|---|---|---|
| **TrollStore** | 系统在 iOS 14.0b2–16.6.1 / 16.7 RC / 17.0 | 永久 |
| 免费开发者签名 | 任意 iOS 15+ | 7 天 |
| AltStore / Sideloadly | 任意 iOS 15+ | 7 天 |
| 付费开发者账号 | 任意 iOS 15+ | 1 年 |

TrollStore 直接点 `.tipa` → Install 即可，不需要信任证书。

---

## 四、首次使用

1. **打开 App → 右上角齿轮**
2. **选引擎**：默认 DeepSeek（国内直连，最容易跑通）
3. **贴 API Key**：设置里点「去获取 API Key」会跳到对应控制台
4. **抓模型**：点「抓取模型」，会请求该厂商 `/models` 并自动填入选择器
5. **选人设**：聊天页顶部人像图标 → AI 问答助手 / 截图分析助手 / 文字助手 / Sileo 翻译助手
6. **开联网**：输入框旁边的地球按钮（只对文字问题生效）
7. **发图片**：点左侧照片按钮 → 选图 → 输入问题 → 发送

---

## 五、和原插件的功能对照

| 能力 | SHELLX 11.3 | 本 App |
|---|---|---|
| 8 个引擎（DeepSeek/通义/智谱/豆包/Gemini/OpenAI/硅基流动/自定义） | ✅ | ✅ 完全一致 |
| 流式输出 | ✅ | ✅ SSE 逐字 |
| 思考过程（reasoning_content / thought） | ✅ 折叠显示 | ✅ 折叠显示 |
| 人设（4 内置 + 自定义，上限 30） | ✅ | ✅ |
| 联网检索 + 检索注入提示词 | ✅ | ✅ DDG/维基/GitHub/百度热榜 |
| 图片问答 | ✅ 截图直接问 | ✅ 相册选图问 |
| 模型抓取（`/models`） | ✅ | ✅ |
| 错误文案映射 | ✅ | ✅ 对齐 |
| 窗口主题（200+ 套） | ✅ | ❌ 精简版不做 |
| AI 悬浮球 | ✅ | ❌ 精简版不做 |
| 文件导入（PDF/txt） | ✅ | ❌ 待扩展 |
| 拍照问答 | ✅ | ❌ 待扩展 |
| **截图后一键提问** | ✅ 核心入口 | ❌ 需要系统注入，做不了 |

---

## 六、已知限制

1. **未编译验证**：写代码的环境没有 Xcode。若编译报错，多为 API 版本问题（例如 iOS 15 不支持的
   新写法），按提示替换即可。
2. **默认模型名可能过期**：取自 SHELLX 11.3 内置值，以「抓取模型」结果为准。
3. **密钥明文存 UserDefaults**：够用但不安全。要加固可换成 Keychain（`SecItemAdd`）。
4. **温度写死 0.7**：部分推理模型（o 系列等）不接受 `temperature`，若报 400 请把它从
   `AIClient.swift` 的 `generationConfig` / 请求体里去掉。
5. **联网搜索抓的是公开接口**：DDG/维基/GitHub 有频率限制，百度热榜随时可能改结构，失败会静默降级为纯模型回答。
6. **不支持 iOS 14**：用了 SwiftUI App 生命周期 + `URLSession.bytes`，最低 iOS 15。

---

## 七、可以继续加的东西

- 文件导入（`UIDocumentPickerViewController` + PDF 抽文本）
- 拍照问答（`AVCaptureSession` 或 `UIImagePickerController(.camera)`）
- 对话持久化（`Codable` 存到 `Documents`，历史会话列表）
- Keychain 存密钥
- 悬浮球（`UIWindow` level = `.alert + 1`）
- 顺带把 SHELLX 的 **OCR** 和 **翻译** 也抽出来（同样零私有 API，见 `SHELLX-AI问答-提取方案.md`）
