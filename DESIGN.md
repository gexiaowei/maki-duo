# PureMark —— macOS 原生 Markdown 编辑器技术设计方案（v2：融合 Typora 美学 + 双屏增强 + 原生设置）

## 1. 设计理念：取 Typora 之长，补 Typora 之短

以 **Typora 的极简沉浸排版美学** 为基准，针对它在专业写作与多屏办公中的痛点做针对性突破：

| 维度 | Typora 的优点（我们要继承的） | Typora 的痛点（我们要彻底改进的） |
| :--- | :--- | :--- |
| **编辑与双屏体验** | 沉浸无干扰的窗口视觉、优雅的字体与段落呼吸感、打字机居中滚动与段落专注模式、顺滑的贴图与表格预览 | **无法边写源码边看渲染**：只能在「源码模式」和「渲染模式」间二选一切换，不支持左右分屏，更不支持双显示器一屏写码、一屏预览 |
| **设置面板（Settings）** | 配置项覆盖面较全（图片保存路径、编辑器行为、外观主题） | **网页表单式杂乱 UI**：密密麻麻的复选框和长文字堆砌，不像原生 Mac 应用，改字号/主题/路径缺少直观的实时预览 |
| **本地文件串联** | 单文档打开轻快，支持同级资源引用 | 文件夹侧边栏树过于传统；缺少浏览器式的跨关联 `.md` 轻量前进/后退历史流转 |

### PureMark 的三大核心差异化设计

1. **真·双屏与多视图自由切换（同窗双栏 + 跨显示器独立副屏）**
   - **`⌘1` 沉浸编辑模式**：参考 Typora 的无干扰居中版心，支持**打字机模式**（光标行保持屏幕垂直居中）与**专注模式**（仅高亮当前正在编辑的段落，其余段落柔和淡化），同时配备原生 AST 语法层级染色（标题字号放大加粗、代码块柔和底色）。
   - **`⌘2` 同窗左右双栏分屏（Split View）**：左侧原生 `NSTextView` 高速编辑，右侧 Typora 级精美实时排版渲染，分割线自由拖拽，基于源码行号精准同步滚动。
   - **`⌘3` 纯净阅读模式**：隐藏源码区，100% 沉浸阅读、点击任务复选框、查看交互式 Mermaid 图表与 KaTeX 公式。
   - **`⌘⇧P` 跨显示器「独立预览副屏窗口」（Dual-Display Detached Preview）**：一键将预览面板弹出为**独立的原生 macOS 窗口**！你可以把主窗口全屏放在主显示器专注写 Markdown，把独立预览窗口拖到外接显示器/副屏全屏实时查看排版效果——打字与滚动依然毫秒级跨窗口同步，关闭副屏窗口后自动无缝回归主窗口。

2. **纯正 macOS 系统级设置 UI（`⌘,` Native Settings）**
   - 彻底摒弃 Typora 拥挤的网页式偏好设置，采用 **macOS 原生顶栏图标 Tab + `Form(.grouped)` 圆角分组卡片**（与 macOS 系统设置及 Apple 原生应用完全一致的视觉规范）：
     - **主题色卡可视化选择**：用直观的缩略预览卡片切换内置主题（`Typora Clean` / `GitHub` / ` Academic Paper` / `Nord Dark`），点击即刻在背后主窗口实时生效；
     - **路径规则实时示例**：修改图片保存目录策略时，下方直接动态展示最终生成的 Markdown 示例（如 `![](assets/img-20261227.png)` vs `![](笔记名.assets/img-20261227.png)`），一眼看懂，零理解成本；
     - **精简克制的 4 个分组 Tab**：`外观与排版`、`编辑体验`、`图片与链接`、`渲染增强`，每项配置不超过两级深度。

3. **Typora 级沉浸式窗口壳层**
   - **一体化无边框标题栏（Unified Minimal Titlebar）**：弱化传统工具栏分割线，顶部仅保留文档标题（支持点击重命名/查看路径）、`◀ / ▶` 关联文档前进后退、以及右上角极简模式切换胶囊按钮。
   - **底部悬浮/极简状态栏**：模仿并优化 Typora 底部栏——左侧一键开关大纲（TOC），右侧显示实时**字数 / 预计阅读时长 / 当前行列号**，以及一键弹出「独立副屏预览」快捷入口。

---

## 2. 整体技术架构

在纯原生 Swift 技术栈下，采用 **「`SwiftUI + AppKit (NSTextView)` 原生编辑壳层 + 系统 `WebKit (WKWebView)` 全离线排版预览核」**：

- **零 Electron 负担**：复用 macOS 系统内置 `WebKit.framework`，打包后 `.app` 体积仅 **~5 MB**，冷启动 < 0.2 秒。
- **全离线可用（专为程序设计定制的图表栈）**：
  - **离线内置四件套**：`Mermaid`（常规时序/流程/ER/状态机）+ `Graphviz / DOT`（复杂模块依赖 DAG 与大型拓扑自动布局）+ `Markmap`（模块拆解与方案脑暴思维导图）+ `Nomnoml`（极简快速 UML 类图/组件图），外加 `highlight.js`（含 `diff`/SQL/Protobuf/主流语言高亮）与 `KaTeX`（复杂度与算法公式）。
  - **PlantUML 按需支持（兼顾架构表达力与代码隐私）**：支持 ```` ```plantuml ````（含 C4 架构图），默认优先调用本机 `plantuml` 命令离线渲染；也可在设置面板中显式开启/配置自建或官方 PlantUML Server 地址（默认关闭外网传输，防止内部架构设计外泄）。
  - **大图交互增强（解决 Typora 大架构图缩成蚂蚁字痛点）**：所有渲染出的架构图支持**点击弹窗放大、触控板双指/滚轮无级缩放与拖拽平移（Pan & Zoom）**，以及**一键复制 SVG / PNG** 贴入飞书/钉钉/文档系统。
- **适配当前编译环境**：基于 Swift Package Manager (`Package.swift`, Swift 6.4) + `scripts/build-app.sh` 一键编译签名为原生 `PureMark.app`，无需安装 15GB 的完整 Xcode。

```mermaid
flowchart TB
    subgraph Windows["多窗口与双屏协同层 (SwiftUI + AppKit)"]
        MainWin["主窗口 (沉浸编辑 / 左右双栏 / 纯预览)"]
        DetachedWin["独立副屏预览窗口 (⌘⇧P 可拖至第二块屏幕)"]
        SettingsWin["原生分组卡片设置窗口 (⌘, macOS Settings Scene)"]
    end

    subgraph Core["PureMarkCore (纯 Swift 核心层)"]
        Session["DocumentSession (文档状态 / 同步滚动广播 / ◀▶历史栈)"]
        AST["AST 解析器 (apple/swift-markdown)"]
        AssetMgr["ImageAssetManager (粘贴落盘 / 草稿箱自动迁移)"]
        Router["LocalLinkRouter (相对 .md 跳转 / Finder 联动)"]
        Prefs["AppPreferences (@AppStorage 响应式全局偏好)"]
    end

    subgraph Engine["编辑与渲染双引擎"]
        Editor["PureMarkTextView (AppKit NSTextView\nAST染色 / 打字机滚动 / 专注模式 / ⌘V贴图)"]
        Preview["PreviewWebView (WKWebView + puremark:// 协议\nTypora风主题CSS / KaTeX / Mermaid / 代码高亮)"]
    end

    SettingsWin -- "实时响应式更新" --> Prefs
    Prefs --> Editor
    Prefs --> Preview

    MainWin --> Session
    DetachedWin -- "订阅同一 Session 文本与滚动行号" --> Session

    Editor -- "文本变更 & 可见首行行号" --> Session
    Session -- "80ms 防抖解析" --> AST
    AST -- "TOC 大纲树 + 语法Token区间" --> MainWin
    AST --> Editor
    Session -- "增量 HTML + data-source-line 同步滚动" --> Preview
    Editor -- "⌘V 截图 / 拖拽图片" --> AssetMgr
    Editor -- "⌘+Click 链接" --> Router
    Preview -- "点击链接 / 勾选任务复选框回写" --> Session
```

---

## 3. 核心模块详细设计

### 3.1 双屏工作流设计（同窗双栏 + 跨显示器独立预览窗口）

为了彻底解决 Typora 编辑时不能双屏对照的问题，设计统一的 `DocumentSession`（`@Observable` 状态中心）：

1. **同窗左右分栏（`⌘2`）**：
   - 使用原生 `NSSplitView` / `HSplitView` 承载左侧 `EditorTextView` 与右侧 `PreviewWebView`；
   - 支持双击或拖动中间极细分隔条调整比例，支持快速均分。
2. **跨显示器独立副屏（`⌘⇧P` 或工具栏副屏图标）**：
   - 点击「弹出独立预览窗口」后：
     - 自动开启一个新的原生 `NSWindow`（标题为 `预览 — <当前文档名>`），内置绑定到同一个 `DocumentSession` 的 `PreviewWebView`；
     - 主窗口自动切回 **100% 宽度的沉浸源码编辑模式**（当然你也可以手动切回分栏），让你在笔记本主屏专注敲字，在外接显示器全屏实时看渲染后的文档、宽表格和大型 Mermaid 架构图！
     - 当独立预览窗口关闭时，若此前处于双栏模式则自动恢复主窗口右侧预览，体验无缝衔接。
3. **跨窗口行级精准同步滚动（Line-Mapped Scroll Sync）**：
   - `markdown-it` 在每个顶层段落、标题、代码块、表格、图表容器上注入源码起始与结束行号 `data-line-start` / `data-line-end`；
   - 当 `NSTextView` 滚动或打字换行时，实时计算视口锚点对应的源码行号（含行内小数比例），广播给同窗预览或副屏独立窗口做像素级线性插值滚动——即使页面里有巨幅图片和 Mermaid 流程图，左右/双屏位置依然严丝合缝。

---

### 3.2 原生 macOS 设置面板 UI 设计（`⌘,`）

采用 macOS 标准 `Settings` 窗口（固定优雅宽度 `560pt`，顶部原生 SF Symbols 图标栏，内部 `Form { Section { ... } }.formStyle(.grouped)` 圆角卡片）：

```text
┌──────────────────────────────────────────────────────────┐
│  ● ● ●              PureMark 设置                        │
│        [ 🎨 外观排版 ]  [ ⌨️ 编辑体验 ]  [ 🖼 图片链接 ]  [ ⚡️ 渲染 ] │
├──────────────────────────────────────────────────────────┤
│  外观模式                                                │
│  ┌────────────────────────────────────────────────────┐  │
│  │ 颜色外观          [ 跟随系统 | 浅色 | 深色 ]       │  │
│  │ 预览主题                                           │  │
│  │  ┌──────────┐ ┌──────────┐ ┌──────────┐ ┌────────┐ │  │
│  │  │ Typora   │ │ GitHub   │ │ Paper    │ │ Nord   │ │  │
│  │  │ 极简白 ✓ │ │ 现代清爽 │ │ 书卷衬线 │ │ 暗夜蓝 │ │  │
│  │  └──────────┘ └──────────┘ └──────────┘ └────────┘ │  │
│  └────────────────────────────────────────────────────┘  │
│                                                          │
│  字体与版心（实时生效）                                  │
│  ┌────────────────────────────────────────────────────┐  │
│  │ 编辑器字号        ────────●───────  15 pt          │  │
│  │ 行高间距          ─────────●──────  1.6x           │  │
│  │ 沉浸模式最大行宽  ──────────●─────  760 px         │  │
│  └────────────────────────────────────────────────────┘  │
└──────────────────────────────────────────────────────────┘
```

四个标签页的精选配置项：
1. **🎨 外观排版**：浅色/深色/系统自适应、4 套精心调校的 Typora 级阅读主题卡片、编辑器等宽/无衬线字体切换、字号（12~24pt）、行高（1.3~2.0）、最大阅读版心宽度。
2. **⌨️ 编辑体验**：
   - **打字机滚动（Typewriter Scrolling）**：光标所在行始终保持在屏幕垂直中央；
   - **专注模式（Focus Mode）**：高亮当前编辑段落，其余段落透明度降至 35%；
   - 列表与任务项回车自动续行、成对括号/引号自动补全、显示代码块语法底色。
3. **🖼 图片与链接**：
   - **粘贴图片目录策略**（带实时路径预览文本）：
     - `./assets/`（同级共享 `assets` 文件夹，默认）
     - `./<文件名>.assets/`（跟随文档命名，方便单篇文档连同专属图片目录一起移动）
     - 与当前文档同目录 `./`
   - 复制外部本地图片粘贴时自动拷贝进资源目录开关；
   - 点击本地 `.md` 链接默认行为（当前窗口打开并记录后退历史 vs 新窗口/标签页打开）。
4. **⚡️ 渲染增强**：双向同步滚动开关、代码块显示语言标签与一键复制按钮、KaTeX 数学公式支持、Mermaid 图表渲染开关。

---

### 3.3 参考 Typora 的编辑器与排版细节打磨

1. **原生 `NSTextView` 编辑器体验（`PureMarkTextView`）**：
   - **AST 语义视觉层次**：基于 `apple/swift-markdown` AST 染色——标题真字号缩放（H1 `1.75x` ~ H6 `1.0x`），`**粗体**` / `*斜体*` 真实字重渲染，前缀 `#`、`**`、`>` 等语法标记降对比度退居幕后（既保留源码的可控感，又接近 Typora 的视觉清爽度！）；
   - **专注模式 & 打字机模式**：在 `NSTextView` 层原生实现——专注模式根据光标所在段落动态把非活动段落染为半透明；打字机模式在视口底部/顶部预留半屏弹性留白（`textContainerInset`），让最后一行也能稳稳居中打字；
   - **快捷键体系（对齐 Typora 肌肉记忆）**：
     - `⌘B` 粗体、`⌘I` 斜体、`⌘U` 下划线、`` ⌘` `` 行内代码、`⌘⌥C` / `⌘⇧K` 围栏代码块、`⌘K` 插入链接、`⌘⌥Q` 引用块、`⌘1~3` 视图模式切换（或 `⌃⌘1~6` 设为 1~6 级标题）、`⌘/` 快速在「纯源码 ↔ 分栏/预览」间闪切！
2. **Typora 级预览排版样式**：
   - 精心编写 `typora-clean.css` 等内置主题：考究的中英文混排字体栈（`-apple-system, "PingFang SC", "SF Pro Text"` + 代码块 `"SF Mono", Menlo`）、柔和圆角代码块配悬浮 `Copy` 按钮、GitHub 风格 `> [!NOTE]` / `> [!TIP]` / `> [!WARNING]` 彩色提示框（Callouts）、可直接在预览区点击勾选并自动回写源码的 `- [ ]` 任务列表。

---

### 3.4 无文件夹侧边栏下的「本地链接跳转 + 剪贴板贴图」闭环

1. **剪贴板贴图与未保存草稿自动迁移**：
   - 截图或复制图片后直接 `⌘V`（或拖拽图片进入编辑器），自动按设置页选定的路径规则（如 `assets/img-20261227-202500.png`）保存并插入相对路径；
   - **未保存草稿无感贴图**：新建未保存文档（Untitled）贴图时先暂存至 `Application Support/PureMark/Staging/<uuid>/`，待用户 `⌘S` 保存文档时自动将图片迁移到目标 `.md` 旁，不弹窗打断写作。
2. **本地相对链接与资源路由**：
   - 预览点击或编辑器 `⌘ + Click` 链接：
     - 相对 `.md` 文件（如 `./chapter-2.md`）：默认当前窗口平滑打开并压入标题栏 `◀ / ▶` 历史栈（按住 `⌘` 点击则开新窗口/原生 Tab；若目标文件不存在则提示是否一键创建）；
     - 其他本地附件（PDF / 图片 / 表格）：调用系统默认应用打开，支持右键「在 Finder 中显示」；
     - 本地跨目录图片（`./assets/a.png`、`../shared/b.png`）：通过自定义 `puremark://` `WKURLSchemeHandler` 协议安全流式读取，彻底解决 WebKit 本地沙盒裂图问题。
3. **可折叠大纲侧边栏（TOC，`⌘⇧O`）**：
   - 默认提供清爽的章节树导航 + 顶部搜索框 + 光标跟随高亮 + 点击双向定位；无需文件夹树也能轻松驾驭长文。

---

## 4. 工程目录结构

```text
PureMark/
├── Package.swift                      # Swift 6+, macOS 14+, 依赖 apple/swift-markdown
├── DESIGN.md                          # 架构设计方案
├── scripts/
│   └── build-app.sh                   # 编译 Release、生成图标、打包签名 PureMark.app
├── Sources/
│   ├── PureMarkCore/                  # 纯 Swift 核心逻辑层（独立单元测试覆盖）
│   │   ├── AppPreferences.swift       # 全局配置模型与图片路径模板生成器
│   │   ├── ASTAnalyzer.swift          # AST 大纲树提取、段落范围定位、代码块/标题 Token 提取
│   │   ├── EditorCommands.swift       # 列表自动续行、快捷键加粗/代码块/标题变换纯函数
│   │   ├── ImageAssetManager.swift    # 剪贴板图片保存、重名消解与草稿箱迁移
│   │   └── LocalLinkRouter.swift      # 相对路径解析、锚点提取与链接打开策略
│   └── PureMark/                      # macOS 原生应用层 (SwiftUI + AppKit + WebKit)
│       ├── PureMarkApp.swift          # App 入口、主窗口、独立副屏窗口、Settings 场景与菜单栏
│       ├── DocumentSession.swift      # 文档读写、脏状态、同步滚动行号广播、◀/▶ 导航历史
│       ├── Views/
│       │   ├── MainWindowView.swift   # 沉浸式标题栏、大纲侧边栏、单栏/双栏分屏容器、底部状态栏
│       │   ├── DetachedPreviewWindow.swift # 跨显示器独立同步预览窗口 (⌘⇧P)
│       │   ├── SettingsView.swift     # 原生 macOS Grouped 卡片式设置面板 + 主题/路径实时预览
│       │   ├── OutlineSidebarView.swift # TOC 大纲目录与快速过滤
│       │   ├── EditorTextView.swift   # NSTextView (AST染色 / 打字机居中 / 专注模式 / ⌘V贴图)
│       │   └── PreviewWebView.swift   # WKWebView + puremark:// 协议 + 行号同步滚动 + 任务框回写
│       └── Resources/
│           └── PreviewAssets/         # preview.html + 4套主题CSS + 离线 markdown-it/hljs/katex/mermaid
└── Tests/
    └── PureMarkTests/                 # AST大纲、链接路由、图片迁移、列表续行单元测试
```

---

## 5. 开发落地步骤

1. **Step 1：基础工程与离线渲染资源准备** —— 初始化 `Package.swift`，拉取内置离线 `markdown-it` / `highlight.js` / `KaTeX`（含字体）/ `Mermaid` 资源。
2. **Step 2：`PureMarkCore` 核心逻辑与单测** —— 完成 AST 大纲与语法区间解析、列表续行与快捷键变换、图片保存与草稿迁移、本地相对链接路由，跑通 `swift test`。
3. **Step 3：原生 `NSTextView` 编辑器与 Typora 级离线预览核** —— 实现 AST 实时染色、打字机/专注模式、剪贴板贴图、`puremark://` 本地资源协议与基于行号映射的精准同步滚动。
4. **Step 4：双屏协同窗口 + 原生卡片式设置面板** —— 组装主窗口（单栏/左右双栏/底部状态栏/大纲栏）、独立副屏预览窗口（`⌘⇧P`）以及原生 `Form(.grouped)` 实时预览设置页（`⌘,`）。
5. **Step 5：构建打包与整体验收** —— 编写 `scripts/build-app.sh` 生成带图标与文件关联的原生 `PureMark.app`，验证全部功能闭环。
