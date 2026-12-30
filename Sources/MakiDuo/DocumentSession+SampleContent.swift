import Foundation
import MakiDuoCore

extension DocumentSession {
    // MARK: - Default Engineering Showcase Sample

    public static var welcomeSampleMarkdown: String {
        L10n.currentLanguage == .simplifiedChinese ? welcomeSampleMarkdownZH : welcomeSampleMarkdownEN
    }

    public static let welcomeSampleMarkdownEN = #"""
    # Maki Duo Architecture Design Showcase

    Welcome to **Maki Duo** — a native macOS dual-screen Markdown editor built for engineers and architects. Use `⌘1` for focused Source mode, `⌘2` for live Split comparison, `⌘3` for clean Preview, or press **`⇧⌘P` to open a dedicated Auxiliary Preview window** on a second display.

    > [!IMPORTANT]
    > **100% Offline High-Contrast Diagram Stack**: Built-in `Mermaid`, `Graphviz (DOT)`, `Nomnoml`, `Markmap`, and `KaTeX` engines. Double-click any diagram to open the **fullscreen pan & zoom inspector**, or copy a `2x Retina PNG` in one click.

    ## 1. Business Flow Diagram (Mermaid TD)

    ```mermaid
    flowchart TD
        A["1. CRM Scheduler Triggers Survey Push<br/>(Generates taskId & binds survey ID)"] --> B{"2. Delivery Channel"}
        B -->|"Subscribed"| B2["Push Notification<br/>Deep-links into landing screen"]
        B2 --> C1["Identify signed-in member userId<br/>Check completion status / show reward"]
        C1 -->|"User taps Start"| D["4. Launch Embedded Survey Sheet<br/>Pass activityId + trace(userId_taskId)"]
        D --> E["5. User submits answers inside sheet"]
        E -->|"Sheet dismissed"| F["6. Return to landing screen<br/>Auto-refresh completion status"]
    ```

    ## 2. Microservice Call Topology (Graphviz DOT)

    ```dot
    digraph MicroserviceDAG {
        rankdir=LR;
        graph [pad="0.2", nodesep="0.45", ranksep="0.7"];
        node [shape=box, style="rounded,filled", fontname="Helvetica Neue"];
        edge [fontname="Helvetica Neue", fontsize=11];

        Gateway [label="API Gateway"];
        Auth    [label="Auth Service"];
        Order   [label="Order Engine"];
        Worker  [label="Async Worker"];
        Redis   [label="Redis Cluster"];
        Kafka   [label="Kafka Topic"];
        PG      [label="Primary DB"];

        Gateway -> { Auth Order };
        Order -> Redis [label="Lua Reserve"];
        Order -> PG [label="Primary Tx"];
        Order -> Kafka [label="Outbox"];
        Kafka -> Worker -> PG;
    }
    ```

    ## 3. Domain Model & Mind Map

    ```nomnoml
    #direction: right
    [DocumentSession|+fileURL: URL?;+topVisibleLine: Double|+save();+goBack()]
    [<abstract>DiagramRenderer|+renderSVG(code);+retainLastValidFrame()]
    [DocumentSession] -> [DiagramRenderer]
    ```

    ```markmap
    # Maki Duo Highlights
    ## Native macOS Experience
    - Full-height sidebar with Outline & Syntax Check (⌃⌘S)
    - Instant ⌘V screenshot saving & draft migration
    - Relative .md link navigation with ◀/▶ history
    ## Built for Engineers
    - Last-valid diagram frame retained while editing
    - Fullscreen pan/zoom lightbox & 2x PNG copy
    - Privacy-first local PlantUML rendering
    ```

    ## 4. API Contract Table & Diff

    | Parameter | Type | Required | Default | Semantics & Constraints |
    | :--- | :--- | :---: | :---: | :--- |
    | `taskId` | `string` | Yes | — | Unique CRM push task identifier |
    | `activityId` | `string` | Yes | — | Target survey activity ID |
    | `traceKey` | `string` | Yes | `userId_taskId` | Pass-through idempotency key for callbacks |
    | `amount_cents` | `int64` | No | `0` | Reward amount stored in integer minor units |
    | `retry_limit` | `int32` | No | `3` | Max exponential backoff retries on refresh |

    > [!WARNING]
    > **Currency Precision Migration**: Never use `double` in downstream settlement services; always read the integer `amount_cents` field.

    ```diff:api/order/v1/order.proto
     message CreateOrderRequest {
       string account_id = 1;
    -  double amount = 2; // Deprecated: floating-point rounding risk
    +  int64 amount_cents = 2; // Store in minor units (int64)
    +  string idempotency_key = 3;
     }
    ```

    Estimated single-node peak throughput:

    $$
    QPS_{\max} = \frac{N_{\text{threads}} \times 1000}{T_{\text{db}} + T_{\text{cache}}} \approx 14,200 \text{ req/s}
    $$

    ## 5. Launch Checklist (Click Checkboxes Directly in Preview)

    - [x] Native `NSTextView` syntax highlighting with Focus & Typewriter modes
    - [x] `⇧⌘P` auxiliary preview window with line-mapped sync scrolling
    - [ ] Try pressing `⌘V` to paste a screenshot, or click a linked doc [Next Module Design](./next-module.md)
    """#

    public static let welcomeSampleMarkdownZH = #"""
    # Maki Duo 系统架构设计示例

    欢迎使用 **Maki Duo** —— 专为程序设计打造的原生 macOS 双屏 Markdown 创作工具。支持 `⌘1` 沉浸源码、`⌘2` 双栏同步对照、`⌘3` 纯净阅读，以及 **`⇧⌘P` 弹出独立副屏辅助预览窗口**。

    > [!IMPORTANT]
    > **全离线高对比度图表栈**：内置 `Mermaid`、`Graphviz (DOT)`、`Nomnoml`、`Markmap` 与 `KaTeX` 离线引擎。双击任意图表可打开**全屏无级缩放平移检视器**，或一键复制 `2x Retina PNG`。

    ## 1. 业务链路纵向流程图 (Mermaid TD)

    ```mermaid
    flowchart TD
        A["1. CRM 后台发起问卷推送任务<br/>（生成 taskId 并绑定问卷 ID）"] --> B{"2. 消息触达通道"}
        B -->|"已授权订阅"| B2["小程序订阅消息<br/>点击直达小程序引导页"]
        B2 --> C1["自动识别当前登录会员 userId<br/>校验是否已完成填写 / 展示奖励说明"]
        C1 -->|"用户点击「立即参与」按钮"| D["4. 半屏拉起问卷星小程序<br/>透传 activityId + sojumpparm(userId_taskId)"]
        D --> E["5. 用户在半屏浮层内完成答题并提交"]
        E -->|"客户端关闭/返回"| F["6. 回到自有小程序引导页<br/>onShow 自动刷新填写状态"]
    ```

    ## 2. 微服务调用拓扑图 (Graphviz DOT)

    ```dot
    digraph MicroserviceDAG {
        rankdir=LR;
        graph [pad="0.2", nodesep="0.45", ranksep="0.7"];
        node [shape=box, style="rounded,filled", fontname="PingFang SC"];
        edge [fontname="PingFang SC", fontsize=11];

        Gateway [label="API Gateway"];
        Auth    [label="Auth Service"];
        Order   [label="Order Engine"];
        Worker  [label="Async Worker"];
        Redis   [label="Redis Cluster"];
        Kafka   [label="Kafka Topic"];
        PG      [label="Primary DB"];

        Gateway -> { Auth Order };
        Order -> Redis [label="Lua 预扣减"];
        Order -> PG [label="主事务"];
        Order -> Kafka [label="Outbox"];
        Kafka -> Worker -> PG;
    }
    ```

    ## 3. 领域模型与方案脑图

    ```nomnoml
    #direction: right
    [DocumentSession|+fileURL: URL?;+topVisibleLine: Double|+save();+goBack()]
    [<abstract>DiagramRenderer|+renderSVG(code);+retainLastValidFrame()]
    [DocumentSession] -> [DiagramRenderer]
    ```

    ```markmap
    # Maki Duo 核心特性
    ## 原生 macOS 体验
    - 全高毛玻璃大纲边栏 (⌃⌘S)
    - 剪贴板 ⌘V 截图自动落盘与草稿迁移
    - 本地相对 .md 链接跳转与 ◀/▶ 历史栈
    ## 架构师专属增强
    - 语法未闭合时保留上一帧图表不炸屏
    - 双击大图无级缩放与 2x PNG 复制
    - PlantUML 本地隐私安全锁
    ```

    ## 4. 接口参数规范表与契约变更

    | 参数名 | 类型 | 必填 | 对齐/默认值 | 业务语义与边界约束 |
    | :--- | :--- | :---: | :---: | :--- |
    | `taskId` | `string` | 是 | — | CRM 推送任务唯一标识，绑定问卷批次 |
    | `activityId` | `string` | 是 | — | 问卷星小程序目标问卷 ID |
    | `sojumpparm` | `string` | 是 | `userId_taskId` | 透传自定义追踪参数，回调幂等校验主键 |
    | `amount_cents` | `int64` | 否 | `0` | 答题奖励积分/金额（统一以「分」存储） |
    | `retry_limit` | `int32` | 否 | `3` | 状态刷新指数退避最大重试次数 |

    > [!WARNING]
    > **金额字段精度迁移**：请勿在下游结算中使用 `double`，统一读取 `amount_cents` 整型字段。

    ```diff:api/order/v1/order.proto
     message CreateOrderRequest {
       string account_id = 1;
    -  double amount_yuan = 2; // 已废弃：浮点舍入风险
    +  int64 amount_cents = 2; // 统一使用分（int64）存储
    +  string idempotency_key = 3;
     }
    ```

    单节点峰值吞吐边界估算：

    $$
    QPS_{\max} = \frac{N_{\text{threads}} \times 1000}{T_{\text{db}} + T_{\text{cache}}} \approx 14,200 \text{ req/s}
    $$

    ## 5. 上线检查清单（可直接在预览区点击勾选）

    - [x] 原生 `NSTextView` 语法染色与专注/打字机模式
    - [x] `⇧⌘P` 独立副屏辅助预览窗口与行号同步滚动
    - [ ] 试试按 `⌘V` 直接粘贴一张截图，或点击关联文档 [下一篇设计稿](./next-module.md)
    """#
}
