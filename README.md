# SelfDrop

SelfDrop 是一个仅供本机使用的 macOS 文件中转工具。它把收起态的感应区藏在屏幕顶部（在带刘海的机型上贴合刘海区域），展开后提供一个轻量的多托盘暂存区，让「先拿起文件，再去找目标目录」变成一条连续、不打断的操作链。

放入托盘**不会复制或移动原文件**——它只记录文件引用。真正的文件操作发生在你最后一次把条目从托盘拖回 Finder 时，因此「暂存」几乎是即时的。

---

## 功能特性

- 顶部悬浮托盘，鼠标靠近自动展开、离开自动收起；带刘海的机型贴合刘海感应区。
- Finder ↔ SelfDrop 双向拖放：从 Finder/桌面拖入，从托盘拖回任意 Finder 目录。
- 多托盘：新建、切换、重命名、清空，并在标签上显示条目数量。
- 多选支持：单击、⌘ 点选、⇧ 连选、⌘A 全选，以及框选（marquee）。
- 拖出整组多选条目（一次拖动多个文件）。
- 自动失效清理：原文件被外部移动 / 重命名 / 删除后，托盘自动移除对应引用（**不会删除磁盘上的文件**）。
- 持久化：退出并重新打开后，仍有效的托盘内容会恢复。
- 缩略图（QuickLook）+ 文件 / 文件夹状态标识。
- 菜单栏入口（无 Dock 图标，`LSUIElement`）。
- 全局快捷键 **⌘⇧Space** 显示 / 收起托盘。
- 可选「登录时自动启动」（基于 `SMAppService`）。
- 跟随鼠标所在显示器、自动收起延迟等设置项。

---

## 系统要求

| 项目 | 要求 |
| --- | --- |
| macOS | **26.5（Tahoe）或更高** |
| 芯片 | **Apple Silicon（M 系列）**，原生 arm64 |
| 构建工具 | **完整版 Xcode 26.x**（仅安装 Command Line Tools 无法构建） |
| Swift | 5.0（默认 Actor 隔离为 `MainActor`） |

> **为什么需要 macOS 26.5？** 界面使用了系统的 Liquid Glass API（`glassEffect` / `GlassEffectContainer` / `.glass` 按钮样式），这些 API 仅在 macOS 26 起提供，工程的部署目标设为 `26.5`。如果需要支持更低系统，需要替换这些视觉效果。

项目未覆盖架构设置，使用 Xcode 的 Standard Architectures，在 Apple Silicon 上原生以 arm64 运行。

---

## 快速开始

本项目不提供预编译安装包——你需要**自己拉取代码、在本地构建后使用**。先把代码拉下来：

```bash
git clone https://github.com/lirui310/self-drop.git
cd self-drop
```

下面有两条路径：想先试一下用 **A**，想当成每天常驻的工具用 **B**。

### A. 先试运行（临时，依附 Xcode）

```bash
open SelfDrop.xcodeproj
```

1. 在 Xcode 顶部选择 **SelfDrop** scheme，运行目标选 **My Mac**。
2. 按 **⌘R** 构建并运行。
3. App 启动后**没有窗口、没有 Dock 图标**——它是菜单栏工具：
   - 顶部中央 / 刘海处会出现一条细长的感应区，鼠标移上去即可展开托盘；
   - 菜单栏会出现 SelfDrop 图标，可显示 / 收起托盘、新建托盘、打开设置、退出；
   - 也可以直接按 **⌘⇧Space** 显示 / 收起托盘。

> ⚠️ 这种方式是**调试运行**：App 挂在 Xcode 的调试会话上，**关掉 Xcode 或停止运行后 App 就退出了**，不适合日常使用。要长期用请走下面的 **B**。

> **签名说明：** scheme 默认使用 Automatic 签名。首次构建若提示签名失败，在 *Signing & Capabilities* 中选择你自己的开发团队，或选择 **Sign to Run Locally**（本机临时签名）。本项目**未开启 App Sandbox**，仅供本机使用，不用于公证 / 分发。

### B. 安装为常驻工具（日常使用，推荐）

构建出独立的 `SelfDrop.app` 并放进 `/Applications`，之后它就和普通 App 一样独立运行，与 Xcode 无关。

**用 Xcode（最简单）：**

1. 打开 `SelfDrop.xcodeproj`，菜单 **Product ▸ Archive**。
2. 在弹出的 Organizer 里选中刚生成的 archive，点 **Distribute App ▸ Custom ▸ Copy App**，导出得到 `SelfDrop.app`。
3. 把 `SelfDrop.app` 拖到 **/Applications**，双击启动。

**或用命令行：**

```bash
# 一次性设置：把命令行开发目录指向完整版 Xcode（如尚未设置）
sudo xcode-select -s /Applications/Xcode.app/Contents/Developer

# Release 构建并导出到当前目录的 build/ 下
xcodebuild -project SelfDrop.xcodeproj -scheme SelfDrop \
  -configuration Release -derivedDataPath build build

# 把构建好的 .app 安装到 /Applications
cp -R build/Build/Products/Release/SelfDrop.app /Applications/
open /Applications/SelfDrop.app
```

**首次启动注意：**

- 由于是本机签名 / 未公证，首次双击若被 Gatekeeper 拦截，请在 `/Applications` 里**右键 SelfDrop.app ▸ 打开**，在弹窗中再次确认「打开」即可（只需一次）。
- 想开机自动启动：打开 SelfDrop 的**设置**，勾选「登录时自动启动」。
- 退出 App：点菜单栏 SelfDrop 图标 ▸ 退出，或按 **⌘Q**（托盘聚焦时）。

### 运行测试（可选）

```bash
xcodebuild -project SelfDrop.xcodeproj -scheme SelfDrop -destination 'platform=macOS' test
```

构建产物在 DerivedData / `build/` 目录中（已被 `.gitignore` 忽略）。

---

## 使用方式

典型工作流：

1. 在 Finder 或桌面选中一个或多个文件 / 文件夹并拖起。
2. 拖到屏幕顶部的 SelfDrop 感应区，托盘展开并接收。
3. 打开 / 切换到目标目录。
4. 从托盘把条目拖回 Finder——此时才真正发生移动 / 复制。

要点：

- 拖出到**同卷**目录通常是移动，拖到**其他卷**通常是复制，最终由 Finder 决定；托盘会按实际结果同步（移动后自动移除引用，复制后保留）。
- 删除托盘条目或清空托盘**只移除引用，绝不删除磁盘文件**。
- 托盘内容在切换桌面 / 全屏空间后仍可取用，且不抢占当前 App 焦点。

快捷键（托盘聚焦时）：

| 操作 | 快捷键 |
| --- | --- |
| 显示 / 收起托盘（全局） | ⌘⇧Space |
| 全选 | ⌘A |
| 移除所选引用 | Delete / Backspace |
| 收起托盘 | Esc |

---

## 数据与隐私

- SelfDrop **只保存你主动拖入的文件引用与展示信息**，不会扫描目录。
- 数据持久化路径：`~/Library/Application Support/SelfDrop/trays.json`（原子写入）。
- 未开启 App Sandbox；不联网，无任何遥测或数据上报。

---

## 项目结构

```
SelfDrop/
├── App/          菜单栏 App 生命周期、AppDelegate
├── Models/       Tray / TrayItem / 展示状态等数据模型
├── Stores/       TrayStore：托盘数据、选择与持久化
├── Services/     设置、缩略图、全局快捷键
├── Shelf/        顶部 NSPanel、SwiftUI 内容与 AppKit 拖放桥接
│   └── DragAndDrop/   拖出源视图（AppKit）
└── Settings/     本地设置页

SelfDropTests/    单元测试（数据 / 行为）
```

架构概览：SwiftUI + AppKit 混合。`SelfDropApp` 提供 `MenuBarExtra` 与 `Settings`；`ShelfPanelController` 管理一个无标题、非激活的 `NSPanel`，内部通过 `NSHostingView` 承载 SwiftUI 的 `ShelfRootView`，并用 AppKit 视图桥接 Finder 的拖入 / 拖出。

关键构建配置：`MACOSX_DEPLOYMENT_TARGET = 26.5`、`SWIFT_VERSION = 5.0`、`SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor`、`ENABLE_APP_SANDBOX = NO`、`INFOPLIST_KEY_LSUIElement = YES`，Info.plist 自动生成，无第三方依赖。

---

## 测试

```bash
xcodebuild -project SelfDrop.xcodeproj -scheme SelfDrop -destination 'platform=macOS' test
```

或在 Xcode 中按 **⌘U**。`SelfDropTests` 覆盖托盘的创建 / 重命名 / 删除、去重、多选、移除只删引用、move/copy 行为、外部失效自动清理与持久化往返等核心路径。

---

## 仓库内容说明

提交到仓库的内容：

- `SelfDrop/`、`SelfDropTests/` 源代码
- `SelfDrop.xcodeproj/`（含 `project.pbxproj` 与共享 scheme `xcshareddata/xcschemes/SelfDrop.xcscheme`）
- `README.md`、`.gitignore`、`LICENSE`

**不提交**（已在 `.gitignore` 中）：

- `docs/`——内部开发文档目录
- 构建产物（`DerivedData/`、`build/` 等）
- 每用户 Xcode 状态（`xcuserdata/`、`*.xcuserstate`）
- `.DS_Store` 及其他临时文件

---

## 开源协议

本项目以 MIT 协议开源，详见 [LICENSE](LICENSE)。

## 贡献

欢迎提交 Issue 和 Pull Request。提交前请确保 `xcodebuild ... test` 通过；UI / 拖放相关改动请在真实 Finder 中做手动验收（同卷移动、跨卷复制、多显示器、全屏 Space）。
