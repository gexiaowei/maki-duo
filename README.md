<p align="center">
  <img src="assets/logos/app-icon-1024.png" width="128" alt="Maki Duo 图标">
</p>

<h1 align="center">Maki Duo（手卷双生）</h1>

<p align="center">
  <b>为程序设计而生的原生 macOS 双屏 Markdown 编辑器</b><br>
  架构方案 · 接口时序 · 模块拓扑 · 技术评审 —— 写完就能直接发出去
</p>

<p align="center">
  <a href="https://github.com/gexiaowei/maki-duo/releases/latest"><img alt="最新版本" src="https://img.shields.io/github/v/release/gexiaowei/maki-duo?label=%E6%9C%80%E6%96%B0%E7%89%88%E6%9C%AC&color=0a84ff"></a>
  <img alt="平台" src="https://img.shields.io/badge/macOS-14%2B-lightgrey">
  <img alt="架构" src="https://img.shields.io/badge/macOS-arm64%20%7C%20x86__64-lightgrey">
  <a href="LICENSE"><img alt="许可证" src="https://img.shields.io/badge/license-MIT-green"></a>
</p>

<p align="center">
  <a href="https://github.com/gexiaowei/maki-duo/releases/latest"><b>⬇️ 下载最新版</b></a> ·
  <a href="https://referenceerror.xyz/maki-duo/">官网</a> ·
  <a href="README.en.md">English</a>
</p>

<p align="center">
  <img src="docs/images/hero-split.png" alt="Maki Duo 双栏对照：左侧源码实时染色，右侧离线渲染" width="900">
</p>

---

## 为什么是 Maki Duo

写技术方案时，你既要**写文字**，又要**画图**，还要把成品**发给同事评审**。通用 Markdown 编辑器要么图表依赖联网渲染，要么导出的长图被分页截断。Maki Duo 把这条链路做成一个轻量的原生应用：

- **完全离线**：Mermaid、Graphviz、Nomnoml、Markmap、KaTeX 全部内置，断网也能画、能导出。
- **原生体验**：SwiftUI + AppKit，启动快、占用低，遵循 macOS 设计规范。
- **不要求打开文件夹**：双击一个 `.md` 就能写，图片和相对链接自动串联。
- **评审友好**：一键导出长图、PDF 和单文件 HTML，直接贴进飞书、钉钉、企业微信。
- **所见即所得的预览编辑**：在 `⌘3` 预览里双击任意段落、标题、列表、代码或图表块，就地改 Markdown 源码，渲染效果一步到位。
- **AI 写作助手（可选）**：右侧栏接入本机 Codex / Claude / ACP Agent 或兼容 OpenAI 的 API，重排版、智能图表、润色、翻译，改动逐条审阅后才写入。

## 下载与安装

1. 打开 [Releases](https://github.com/gexiaowei/maki-duo/releases/latest)，按你的 Mac 芯片下载对应安装包（`.dmg` 为带引导的高清安装界面，`.zip` 可用于手动部署）：
   - **Apple Silicon（M 系列）**：`Maki-Duo-*-arm64.dmg`
   - **Intel**：`Maki-Duo-*-x86_64.dmg`
2. 双击打开，按安装界面的指引把 **Maki Duo** 拖进「应用程序」。
3. 启动即可使用。正式版已通过 Apple 公证，不会弹出「无法验证开发者」的提示。

> **系统要求**：macOS 14 Sonoma 及以上，提供 Apple Silicon（`arm64`）与 Intel（`x86_64`）独立安装包。

想校验下载文件？Releases 里附带 `SHA256SUMS.txt`：

```bash
shasum -a 256 -c SHA256SUMS.txt
```

## 核心特性

### 🪟 双屏与三态视图

| 快捷键 | 视图 | 说明 |
| :--- | :--- | :--- |
| `⌘1` | 仅编辑器 | 居中沉浸版心，支持打字机滚动和段落专注模式 |
| `⌘2` | 双栏对照 | 左侧源码实时语法染色，右侧离线渲染，按源码行号精准同步滚动 |
| `⌘3` | 仅预览 | 沉浸阅读与评审：双击任意块就地编辑，可直接点击 `- [ ]` 复选框并回写源码 |
| `⇧⌘P` | 副屏预览 | 独立预览窗口，外接显示器时自动投放到副屏 |

### ✏️ 预览里直接编辑

不用在「源码」和「渲染效果」之间来回切换：在 `⌘3` 仅预览模式下，渲染结果本身就是编辑界面。

- **双击就地编辑**：双击标题、段落、列表、引用、告警块、分隔线或代码块；也可点击块右上角悬浮的「编辑」按钮。代码块与图表块在顶栏提供专门的「编辑」按钮，图表双击仍是全屏大图检视。
- **所见即所得**：块内展示该块的 Markdown 源码，`⌘↵` 或失焦保存，`Esc` 取消，`Tab` / `⇧Tab` 缩进；保存后图表、公式和主题样式立即重新渲染。清空内容即可删除该块。
- **随手追加**：文末的「点击或双击此处添加新段落…」区域可直接续写新内容。
- **安全可靠**：改动精确回写到对应源码行，保留原有换行风格与 Markdown 硬换行；中日文输入法组词期间不会误提交；保存、另存为、导出前会自动提交未完成的编辑。
- **完整撤销**：`⌘Z` / `⇧⌘Z` 支持撤销与重做，`⌘B` / `⌘I` / `⌘K` 等格式化快捷键直接作用于正在编辑的块。
- 原有的预览交互保持不变：单击复选框勾选、表格单元格编辑、链接跳转、文字选择。为避免误触，该功能仅在主窗口的 `⌘3` 模式下启用，双栏对照、副屏预览与导出不受影响。

### 📐 全离线图表栈

<p align="center">
  <img src="docs/images/diagrams.png" alt="Mermaid 时序图渲染，支持全屏、PNG、SVG 导出" width="820">
</p>

- **Mermaid**：流程图、时序图、ER 图、状态机、类图、甘特图，深浅色下都保证高对比度。
- **Graphviz DOT**（WASM）：微服务依赖拓扑等 DAG 自动布局。
- **Nomnoml**：快速 UML 类图。**Markmap**：方案拆解脑图。
- **PlantUML**：默认调用本机 `plantuml` CLI 离线生成，也可在设置中切换为企业内网 Server。
- **KaTeX** 数学公式与 **highlight.js** 代码高亮，支持 `diff` 增删行着色，以及 ` ```proto:api/order.proto ` 这样的文件路径徽标。
- **防炸屏容错**：语法写到一半时，自动保留上一帧有效图表，只在底部显示一条提示。
- **大图检视**：双击图表进入无级缩放与平移；每张图都能一键复制 2x PNG，或导出 SVG。

### 🤖 AI 写作助手

AI 助手位于窗口右侧，可拖动调整宽度，是**完全可选**的功能：不配置就不会发送任何内容。

- **四类场景**：重新排版（整理标题层级、列表、表格与告警块）、智能图表（自动选择图表类型，并在本机校验能否渲染后再写入）、润色（修正错别字与语句通顺、工程化表达或精简压缩）、翻译（保留代码与资源，可另存为同级译文文件或直接替换）。
- **精细的场景选项**：重新排版可选「仅整理格式」或「重组结构」；润色可选「通顺与错别字」「工程化表达」「精简」；翻译支持中 ⇄ 英自动互译、英文、简体中文、日文，可同步翻译图表文字，并能在原文下方插入双语对照；智能图表可指定类型（时序图、流程图、架构图、状态机、脑图、拓扑 DAG、ER、UML），也能基于已有图表继续修改。
- **AI 修复图表**：图表语法报错时，点击图表上的「AI 修复」，AI 会根据引擎报错修正语法，并在本机校验通过后再给出修改。
- **范围可控**：可选择发送给 AI 的范围——选中文字、当前图表、当前章节或整篇文稿，或在光标处插入。
- **安全护栏**：代码块、图表与图片路径在润色/翻译时被锁定，模型漏掉受保护内容会被拦截；生成的图表会拦截不安全的脚本与点击指令；审阅期间文稿被改动会提示，避免错位写入。
- **逐条审阅**：所有修改以差异呈现，可逐条接受、全部接受或保留原文，还能继续追问微调；预览与副屏实时同步。
- **灵活的后端**：支持本机 Agent（Codex、Claude CLI、标准 ACP 协议及自定义命令，会自动探测已安装的 Agent 并可在侧栏快速切换），也支持兼容 OpenAI 的 API（内置阿里云百炼预设，也可自定义端点），可指定模型与推理强度，API Key 保存在 macOS 钥匙串。
- **隐私可控**：仅在你主动发起任务时，才会把相关文稿发送给你所配置的 Agent 或 API。

在 **设置 › AI 助手** 中选择后端并验证连接即可使用。

### ✍️ 为写作而做的编辑能力

<p align="center">
  <img src="docs/images/details.png" alt="可视化表格编辑、任务清单、告警块与数学公式" width="820">
</p>

- **可视化表格编辑**：在预览里直接增删行列、调整对齐，也可以弹窗编辑，改动实时回写源码。
- **查找与替换**：支持正则、大小写与整词匹配。
- **命令面板**（`⇧⌘K`）：搜索并执行任何操作，还能自定义命令（插入片段、文本替换、Shell 命令）。
- **格式化与语法检查**：一键格式化文稿，检查面板列出问题并支持批量修复。
- **智能粘贴**：把网页或富文本粘贴为干净的 Markdown。
- **5 级工程告警块**：`NOTE` / `TIP` / `IMPORTANT` / `WARNING` / `CAUTION`。
- **自定义快捷键**：所有操作都能在设置里重新绑定。

### 🖼️ 轻量的本地资源管理

- **粘贴或拖入图片**：自动保存到 `./assets/` 或 `./<文件名>.assets/`，并插入相对路径。未保存草稿里的图片会暂存，首次 `⌘S` 时自动迁移。
- **图床上传**：对接 PicGo / PicList 或自定义上传命令，可一键上传整篇文稿的本地图片，也可把远程图片下载到本地。
- **相对链接路由**：点击 `./other.md` 在当前窗口跳转，顶栏有 `◀ / ▶` 历史栈；目标文件不存在时可一键创建。

### 📤 离线多格式导出

| 格式 | 特点 |
| :--- | :--- |
| **PDF** | 连续无断页长卷（超长流程图绝不截断），或 A4 标准分页 |
| **单文件 HTML** | SVG 图表、KaTeX 字体、代码样式与本地贴图全部内联，发给同事断网也能看 |
| **2x 长图 PNG** | 分块离屏拼接，突破 GPU 8192px 纹理上限，适合直接发到群里评审 |

导出时可选白底外发或保持当前深浅色，也可以在文首自动生成目录。

### 🎨 主题

<p align="center">
  <img src="docs/images/dark.png" alt="Nord 深色主题" width="820">
</p>

内置 Typora、GitHub、Paper、Nord 四套主题，也支持可视化编辑自定义主题，或直接导入 CSS 主题。

## 常用快捷键

| 快捷键 | 功能 |
| :--- | :--- |
| `⌘1` / `⌘2` / `⌘3` | 仅编辑器 / 双栏对照 / 仅预览（可就地编辑） |
| 双击预览块 | 就地编辑该块（`⌘↵` 保存 / `Esc` 取消） |
| `⌘/` | 在源码与预览之间切换 |
| `⌃⌘S` | 显示或隐藏大纲边栏 |
| `⇧⌘K` | 命令面板 |
| `⌘F` / `⌥⌘F` | 查找 / 查找与替换 |
| `⇧⌘I` | 图表与评审块速插面板 |
| `⇧⌘E` | 导出（PDF / HTML / PNG） |
| `⌘P` | 打印 |
| `⇧⌘P` | 副屏预览窗口 |
| `⌃⌘T` / `⌃⌘D` | 打字机滚动 / 段落专注 |
| `⌥⇧F` | 格式化文稿 |
| `⇧⌘L` | 语法检查面板 |
| `⌘B` / `⌘I` / `⌘E` / `⌘K` | 粗体 / 斜体 / 行内代码 / 插入链接 |
| `⌘,` | 设置 |

## 从源码构建

需要 macOS 14+ 与 Xcode 15.3+（Swift 5.10）。

```bash
git clone https://github.com/gexiaowei/maki-duo.git
cd maki-duo

swift test                       # 运行核心层单元测试
./scripts/build-app.sh           # 编译 Release 并打包为 dist/Maki Duo.app
open "dist/Maki Duo.app"
```

本地构建使用 ad-hoc 签名，仅供自己使用。对外分发的签名、公证与发布流程见 [docs/RELEASING.md](docs/RELEASING.md)。

## 文档

- [`DESIGN.md`](DESIGN.md)：产品与架构设计
- [`UI_DESIGN.md`](UI_DESIGN.md)：界面设计规范
- [`docs/syntax-and-extensions-test.md`](docs/syntax-and-extensions-test.md)：全语法与扩展自测文档，用 Maki Duo 打开即可体验全部能力
- [`docs/demo/order-service-design.md`](docs/demo/order-service-design.md)：本页截图所用的演示文稿

## 反馈与贡献

遇到问题或有想法，欢迎到 [Issues](https://github.com/gexiaowei/maki-duo/issues) 反馈。提交 PR 前请先运行 `swift test`，确认测试通过。

## 许可证

[MIT](LICENSE) © gexiaowei · 随应用打包的第三方开源软件与字体许可证声明见 [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)。
