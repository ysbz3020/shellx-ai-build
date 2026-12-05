# 3 分钟拿到可安装的 `.tipa`（无需 Mac、无需命令行）

> 说明：iOS 应用的二进制必须在 macOS + Apple SDK 下编译，Windows 上没有可行路径。
> 这份包把能自动化的部分都做完了，你只需要把它推到 GitHub，让 GitHub 的 macOS 机器帮你编译。

---

## 第 1 步：新建仓库

1. 打开 https://github.com/new
2. Repository name 随便填，例如 `shellx-ai`
3. 选 **Public**（私有仓库也能跑 Actions，但免费额度计算方式不同，Public 最省事）
4. 不要勾选 README / .gitignore / license
5. 点 **Create repository**

---

## 第 2 步：上传文件

在新建好的空仓库页面，点 **uploading an existing file**（或 Add file → Upload files）。

把解压后的 `ShellXAI-repo` 里的**两个东西**一起拖进去：

```
.github/            ← 隐藏目录，是编译工作流
shellx-ai/          ← 工程源码
```

> ⚠️ 浏览器拖拽**有时会忽略以点开头的目录**。上传完成后请确认仓库根目录能看到 `.github`。
> 如果没上传上去，用下面的「手工补工作流」操作。

然后点页面底部 **Commit changes**。

### 手工补工作流（`.github` 没上传成功时）

1. 仓库页 → **Add file** → **Create new file**
2. 文件名输入：`.github/workflows/build-tipa.yml`（输入 `/` 会自动变成目录）
3. 把本文件末尾「附录：工作流全文」整段粘贴进去
4. **Commit changes**

---

## 第 3 步：等它编译

1. 点仓库顶部 **Actions** 标签
2. 左侧选 **build-tipa**
3. 如果是刚 push 的，会自动开始；没有的话点 **Run workflow** → **Run workflow**
4. 等待约 3–6 分钟，出现绿色 ✅

---

## 第 4 步：下载 `.tipa`

1. 点进这次成功的运行
2. 页面底部 **Artifacts** → 点 **ShellXAI-tipa** 下载（得到一个 zip）
3. 解压得到 `ShellXAI.tipa`

---

## 第 5 步：装到手机

1. 把 `ShellXAI.tipa` 传到手机（AirDrop / 微信文件传输 / iCloud 均可）
2. 用 **文件** App 找到它 → 分享 → 用 **TrollStore** 打开
   （或在 TrollStore 里点右上角 `+` → 选这个文件）
3. 点 **Install**

> TrollStore 支持的系统：iOS 14.0b2–16.6.1、16.7 RC、17.0。
> 不是巨魔设备的话，用 Sideloadly / AltStore 装（需要 Apple ID，7 天有效）。

---

## 首次启动配置

1. 右上角齿轮 → 选引擎（默认 DeepSeek）
2. 粘贴 API Key（设置里有「去获取 API Key」直达链接）
3. 点 **抓取模型**，会自动按你的密钥拉取可用模型
4. 回聊天页 → 人像图标选人设 → 输入问题

---

## 如果编译失败

把 Actions 里 **Build (unsigned)** 那一步的日志（最后 60 行左右）发我，我直接改代码。
已知最可能的两类问题：

1. **iOS 15 API 可用性**：个别 SwiftUI 修饰符版本不符，删掉或换写法即可
2. **XcodeGen 版本差异**：`project.yml` 字段名不同，改一行即可

---

## 其它三条路（都比 GitHub 慢）

| 方式 | 条件 | 耗时 |
|---|---|---|
| 自己的 Mac | `brew install xcodegen && cd shellx-ai/App && xcodegen generate` 然后 Xcode 运行 | 5 分钟 |
| 朋友的 Mac | 同上，把 `ShellXAI-repo` 拷过去 | 5 分钟 |
| 云 Mac（MacinCloud 等） | 付费租用 | 30 分钟起 |

**如果你愿意给我一个 GitHub token**（`repo` + `workflow` 权限），我可以直接帮你建仓库、推代码、跑 Actions、把 `.tipa` 下载回来给你——全程不用你操作。

---

## 附录：工作流全文

```yaml
name: build-tipa

on:
  push:
    branches: [ main, master ]
  workflow_dispatch:

jobs:
  build:
    runs-on: macos-14
    timeout-minutes: 25

    steps:
      - name: Checkout
        uses: actions/checkout@v4

      - name: Show toolchain
        run: |
          xcodebuild -version
          sw_vers

      - name: Install XcodeGen
        run: brew install xcodegen

      - name: Generate Xcode project
        working-directory: shellx-ai/App
        run: xcodegen generate

      - name: Build (unsigned)
        working-directory: shellx-ai/App
        run: |
          set -o pipefail
          xcodebuild \
            -project ShellXAI.xcodeproj \
            -scheme ShellXAI \
            -configuration Release \
            -destination 'generic/platform=iOS' \
            -derivedDataPath build \
            CODE_SIGNING_ALLOWED=NO \
            CODE_SIGNING_REQUIRED=NO \
            CODE_SIGN_IDENTITY="" \
            build 2>&1 | tail -n 80

      - name: Package .tipa
        run: |
          set -e
          APP="shellx-ai/App/build/Build/Products/Release-iphoneos/ShellXAI.app"
          test -d "$APP" || { echo "找不到产物目录：$APP"; ls -R shellx-ai/App/build/Build/Products || true; exit 1; }
          rm -rf Payload ShellXAI.tipa
          mkdir -p Payload
          cp -R "$APP" Payload/
          zip -qry ShellXAI.tipa Payload
          ls -lh ShellXAI.tipa
          unzip -l ShellXAI.tipa | head -n 20

      - name: Upload artifact
        uses: actions/upload-artifact@v4
        with:
          name: ShellXAI-tipa
          path: ShellXAI.tipa
          if-no-files-found: error
          retention-days: 30
```
