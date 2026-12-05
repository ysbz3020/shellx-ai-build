# ShellXAI — 从 SHELLX 提取的 AI 问答 App（TrollStore 可装）

把越狱插件 `com.iosdump.shellx`（SHELLX 11.3）里的 **AI 问答子系统**抽出来做成独立 App：

- 8 个引擎：DeepSeek / 通义千问 / 智谱 / 豆包 / Gemini / OpenAI / 硅基流动 / 自定义 OpenAI 兼容
- SSE 流式输出 + 思考过程折叠
- 4 个内置人设（提示词原文）+ 自定义最多 30 条
- 联网检索（DuckDuckGo / 维基 / GitHub / 百度热榜）并按原文模板注入
- 图片问答（相册选图 → base64 → 多模态）
- 模型抓取（`/models`）
- 不依赖越狱、不使用私有 API

## 怎么用

**没有 Mac**：直接看 [SETUP-GitHub.md](SETUP-GitHub.md)，拖进 GitHub，Actions 自动出 `.tipa`。

**有 Mac**：

```bash
./build-mac.sh
```

或在 Xcode 里：`brew install xcodegen && cd shellx-ai/App && xcodegen generate && open ShellXAI.xcodeproj`

## 说明

- 这是**重新实现**，不是反编译产物。deb 里只有机器码，可复用并已 1:1 对齐的是协议、引擎配置、提示词、错误文案。
- 工程在无 Xcode 环境下编写，**未编译验证**。若 Actions 报错，把日志发我即可。
- 最低 iOS 15.0。

## 目录

```
.github/workflows/build-tipa.yml   自动编译 + 打包 tipa
shellx-ai/App/project.yml          XcodeGen 工程描述
shellx-ai/Sources/                 9 个 Swift 源文件
build-mac.sh                       Mac 一键构建脚本
SETUP-GitHub.md                    无 Mac 场景的点击式教程
```
