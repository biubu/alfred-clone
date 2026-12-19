# Alfred Clone

一个用 **Swift + SwiftUI** 从零实现的 macOS 启动器，复刻 Alfred 的核心交互与视觉：全局热键、模糊搜索、动作面板、剪贴板历史、工作流、计算器与偏好设置。

> 独立实现，不依赖 Alfred 本体。应用以菜单栏常驻（`LSUIElement`），不占用 Dock。

## 功能

### 启动器
- 全局快捷键呼出/隐藏（默认 `⌥ 空格`，可录制修改）
- 模糊搜索：应用（本地扫描 `/Applications`、`/System/Applications`、`~/Applications`）、文件（`mdfind` / Spotlight）、系统命令
- 最近使用加权排序，空查询时显示最近应用
- 计算器：输入 `2+3*4`、`sqrt(2)`、`10%`、`2^10` 立即得到结果
- 网址直达：输入 `github.com` 或 `https://…` 可直接打开
- 无匹配时提供网页搜索建议
- 大字号显示（Large Type）

### 动作面板
- `⇥` 展开当前结果的全部动作，`↑↓` 选择，`⏎` 执行
- `⌘1`–`⌘9` 直接执行对应动作
- 应用：打开、在 Finder 中显示、复制路径、退出应用
- 文件/文件夹：打开、在 Finder 中显示、复制路径、在终端中打开、移到废纸篓
- 剪贴板：复制到剪贴板、删除记录
- 计算器：复制结果、复制表达式、大字号显示

### 剪贴板历史
- 后台监听系统剪贴板，记录文本、图片与文件
- 输入 `clip` 或 `cb` 打开历史，`clip 关键词` 过滤
- 图片保存为 PNG，去重、置顶、上限可配置
- 记录持久化到磁盘，重启后保留

### 工作流
- 关键字触发网址、Shell 脚本或 AppleScript
- 关键字后加空格传参，使用 `{query}` / `$WF_ARG` 接收
- 脚本输出可捕获并复制到剪贴板（同时大字号显示）
- 内置示例：`gh`、`so`、`wiki`、`date`、`uuid`
- 设置内可视化增删改

### 系统命令
锁定屏幕、睡眠、深色模式、截屏、清空废纸篓、重启、关机、注销、重建索引、退出等（危险操作带确认）。

### 外观与设置
- 强调色（蓝/紫/绿/橙/粉/石墨）、背景明暗、字号
- 副标题与类型标签开关
- 全局快捷键录制与启用开关
- 登录时启动（`SMAppService`）
- 设置窗口：通用 / 外观 / 搜索 / 剪贴板 / 工作流 / 关于

## 快捷键

| 按键 | 功能 |
| --- | --- |
| `⌥ 空格` | 呼出 / 隐藏启动器 |
| `↑` `↓` | 选择结果 |
| `⏎` | 执行主操作 |
| `⇥` | 展开 / 收起动作面板 |
| `⌘ 1–9` | 执行对应快捷动作 |
| `⎋` | 清空搜索；再按关闭面板 |
| `⌘ ,` | 打开偏好设置 |

## 构建与运行

**要求**：macOS 13+，Xcode Command Line Tools。

```bash
./Scripts/build-app.sh          # 编译 release 并组装 dist/AlfredClone.app
open "dist/AlfredClone.app" --args --show
```

安装（登录启动需要）：

```bash
cp -R dist/AlfredClone.app /Applications/
open /Applications/AlfredClone.app
```

> **关于 SDK**：Command Line Tools 的 27.2 SDK 使用宏实现的 SwiftUI 属性包装器，但未附带 `SwiftUIMacros` 插件，直接构建会报 `SwiftUIMacros ... not found`。构建脚本会自动改用 `MacOSX26.5.sdk`（该 SDK 中 `@State` 等仍为结构体实现）。如果机器装了完整 Xcode，可去掉 `--sdk` 参数。

### 调试参数

```bash
AlfredClone --show                 # 启动后立即显示启动器
AlfredClone --query="2+2"          # 显示启动器并预填查询
AlfredClone --settings             # 打开设置窗口
AlfredClone --selftest             # 运行计算器 / 模糊匹配 / 应用索引自测后退出
AlfredClone --keytest              # 自动注入 ↓↓↑ ⇥ ⎋ ⏎，验证键盘选中与执行
AlfredClone --imtest               # 模拟输入法组字，验证 ⏎ 上屏不抢占
```

`--keytest` / `--imtest` 会向自身事件队列投递真实的 `NSEvent`，因此覆盖面板键盘监控、搜索框焦点和动作执行链路；日志分别以 `KEYTEST` / `IMTEST` 开头。

> 输入法组字（拼音候选）期间，`⏎`、`↑↓`、`⇥`、`⎋` 均交还给输入法，不会误触发结果执行或选中移动。

## 项目结构

```
Sources/AlfredClone
├── App/            应用入口、AppDelegate、自测
├── Core/           偏好设置、热键、面板控制器、搜索结果模型、工作流、大字号窗口
├── Index/          应用索引
├── Search/         模糊匹配、计算器、文件搜索、最近使用、系统命令
├── Clipboard/      剪贴板历史
├── UI/             SwiftUI 视图（启动器、设置、图标、搜索框、录制器）
└── Support/        路径、剪贴板工具、文件操作、Shell 辅助

Scripts/
├── build-app.sh    构建 .app（含 Info.plist、图标、临时签名）
└── make-icon.swift 用 AppKit 动态绘制应用图标
```

数据目录：`~/Library/Application Support/AlfredClone/`

- `preferences.json`：快捷键、外观、搜索、剪贴板、工作流
- `recents.json`：应用使用次数与最近时间
- `clipboard.json`：剪贴板记录
- `ClipboardImages/`：剪贴板图片 PNG

## 已知边界

- **不会自动粘贴**：复制剪贴板记录后需手动 `⌘V`（自动按键需要辅助功能权限，本项目不做侵入式授权）。
- **文件搜索仅用户目录**：依赖 Spotlight 索引；未索引的磁盘不会返回结果。
- **工作流为简化模型**：支持 URL / Shell / AppleScript 三类动作，不实现 Alfred Powerpack 的可视化连线和第三方对象。
- **无 Xcode 环境**：必须通过构建脚本使用 26.5 SDK；直接用 `swift build` 会命中 27.2 SDK 的宏插件问题。
