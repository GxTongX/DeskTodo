# DeskTodo

一款极简、纯原生、本地优先的 macOS 桌面固定待办清单应用（SwiftUI + AppKit，零第三方依赖，无需登录账号）。

## 核心特性

- **两种桌面固定模式一键切换**：
  - **悬浮置顶（Floating）**：始终浮在所有应用窗口最上层，写代码、看网页也能随时盯着办。
  - **贴在桌面（Desktop）**：固定在桌面壁纸层，不遮挡工作窗口，回到桌面一眼可见。
- **极简毛玻璃交互**：
  - 自动适配 macOS 浅色 / 深色模式，支持 **45%–100% 透明度调节**。
  - **渐进披露式详细描述（Things 3 风格）**：列表收起态保持清爽（有备注的任务仅展示一行摘要），**单击任意任务即可原位展开详情卡片**，支持多行详细描述、链接、优先级直选与实时自动保存；新建任务时也可点击备注图标顺手录入多行描述。
  - 支持**一键折叠为顶部小条**，自由拖拽位置与缩放大小，重启后自动记忆窗口位置，右键任务支持上移/下移/复制标题与描述。
- **菜单栏 + 全局快捷键**：
  - 常驻顶部菜单栏并实时显示未完成任务数，不占 Dock 栏。
  - 全局快捷键 **`⌥T`（Option + T）** 随时显隐面板并自动聚焦输入框（无需开启辅助功能权限）。
  - 支持通过 macOS 原生 `SMAppService` 一键开启**开机自动启动**。
- **纯本地数据持久化**：
  - 数据自动保存在 `~/Library/Application Support/DeskTodo/todos.json`。
  - 每次变更同步导出人类可读的 `todo.md`（标准 Markdown 任务列表格式），方便备份或配合笔记工具使用。

## 环境要求

- macOS 14.0+
- Xcode / Swift 5.9+（源码编译需要）

## 编译与安装

```bash
# 1. 编译并打包为 DeskTodo.app
bash scripts/build_app.sh

# 2. 复制到应用程序目录并启动
cp -R dist/DeskTodo.app /Applications/DeskTodo.app
open /Applications/DeskTodo.app
```

## 项目结构

```text
DeskTodo/
├── Package.swift
├── scripts/
│   └── build_app.sh                       # Release 编译、图标生成与 .app 打包脚本
└── Sources/DeskTodo/
    ├── DeskTodoApp.swift                  # 入口、菜单栏控制、开机自启
    ├── Models/
    │   ├── TodoItem.swift                 # 任务数据模型与优先级
    │   └── AppSettings.swift              # 固定模式、透明度、折叠状态配置
    ├── Store/
    │   └── TodoStore.swift                # 本地 JSON + Markdown 自动同步存储
    ├── Window/
    │   ├── FloatingPanelController.swift  # 悬浮置顶 / 桌面壁纸层窗口管理与位置持久化
    │   └── GlobalHotKey.swift             # ⌥T 全局快捷键（Carbon API）
    └── Views/
        └── TodoBoardView.swift            # SwiftUI 毛玻璃待办卡片界面
```

## License

[MIT](LICENSE)
