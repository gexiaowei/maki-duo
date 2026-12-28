# Maki Duo 全语法与扩展测试文档

本文档用于全面验证 **Maki Duo** 支持的所有 **Markdown 标准/GFM 语法**、**离线图表引擎**、**KaTeX 数学公式**、**代码块增强**、**5 级工程告警块**、**原生 HTML 内嵌**、**本地图片/链接路由** 以及 **预览交互与导出能力**。

> [!NOTE]
> **快速测试提示**：建议在 `⌘2` 双栏模式下打开本文档，依次体验左侧 `NSTextView` 实时语法染色、大纲目录联动（`⌃⌘S`）、行号同步滚动、双击图表全屏缩放、点击任务复选框回写源码、以及 `⇧⌘E` 多格式离线导出（PDF / 单文件 HTML / 2x PNG）。

---

## 1. 标题层级与大纲锚点

下面测试 H1~H6、可选闭合 `#` 语法、标题内行内样式，以及同名标题的自动 slug 去重能力：

### 1.1 三级标题（带闭合井号） ###

#### 1.1.1 四级标题：包含 `inlineCode` 与 **粗体**

##### 1.1.1.1 五级标题：包含 *斜体* 与 [页内锚点跳转](#6-katex-数学公式扩展)

###### 1.1.1.1.1 六级标题：最小层级标题

#### 同名标题去重测试

第一处同名小节（slug 应为 `同名标题去重测试`）。

#### 同名标题去重测试

第二处同名小节（slug 应自动去重为 `同名标题去重测试-1`，用于验证大纲跳转与锚点唯一性）。

---

## 2. 行内排版、转义与自动链接

- **星号粗体** 与 __下划线粗体__
- *星号斜体* 与 _下划线斜体_
- ***粗斜体组合*** 与 ~~删除线文本~~
- 行内代码：`git status --short`，以及包含反引号的嵌套行内代码：`` `const x = 1` ``
- 组合样式：**粗体中嵌套 `inline_code` 与 *斜体* 以及 ~~旧方案~~**
- 字符转义：\*非斜体\*、\_非下划线\_、\`非代码\`、\#非标题、\[非链接\]\(https://example.com\)
- 硬换行测试（第一行末尾加反斜杠）：\
  这是紧随其后的第二行（同一段落内换行）。
- 自动链接识别（`linkify: true`）：直接输入 https://github.com 或联系邮箱 dev@example.com ，以及尖括号自动链接 <https://commonmark.org> 。
- 引用式链接：参考 [CommonMark 规范][cm-spec] 与 [KaTeX 支持的函数表][katex-fn]。

[cm-spec]: https://spec.commonmark.org/ "CommonMark Specification"
[katex-fn]: https://katex.org/docs/supported.html "KaTeX Supported Functions"

---

## 3. 列表、嵌套结构与交互式任务清单

### 3.1 无序列表与多层嵌套

- 一级无序项（`-` 标记）
  * 二级无序项（`*` 标记）
    + 三级无序项（`+` 标记）
      - 四级无序项：支持行内 `code` 与 **强调**
- 包含多段落与引用块的列表项：

  这是同一列表项下的第二个段落。

  > 列表项内部嵌套的引用说明。

### 3.2 有序列表与混排

1. 第一步：编写 Markdown 源文档
   1. 启用打字机居中滚动（`⌃⌘T`）
   2. 启用段落专注模式（`⌃⌘D`）
2. 第二步：在双栏或独立副屏（`⇧⌘P`）实时审阅
   - 支持外接副屏自动投放
   - 支持源码行号精确同步滚动
3. 第三步：一键导出离线评审文档（`⇧⌘E`）

从自定义序号继续：

10. 第 10 项（验证 `start="10"`）
11. 第 11 项

### 3.3 交互式任务清单（支持预览区直接点击回写源码）

- [x] 已完成任务（小写 `x`）：验证勾选样式与编辑器绿色高亮
- [X] 已完成任务（大写 `X`）：点击可取消勾选并回写为 `[ ]`
- [ ] 待完成任务 1：在右侧预览区直接点击此复选框，观察左侧源码是否自动变为 `[x]`
- [ ] 待完成任务 2：验证 `Enter` 智能续行与空行退出列表

---

## 4. 分隔线、引用块与 5 级工程告警块

### 4.1 三种分隔线语法

---

***

___

### 4.2 普通引用与多层嵌套引用

> 一级引用：优秀的架构文档应当在断网环境下也能完整阅读与精确复现。
>
> > 二级嵌套引用：图表应具备高对比度深浅色自适应能力，并避免语法未闭合时页面跳动。
> >
> > - 嵌套引用中的无序列表项 A
> > - 嵌套引用中的无序列表项 B

### 4.3 五级 GitHub 风格工程告警块 (Callouts)

> [!NOTE]
> **NOTE（补充信息）**：用于提供背景说明、版本兼容备注或设计上下文，包含行内代码 `enableKaTeX = true`。

> [!TIP]
> **TIP（最佳实践）**：双击任意渲染后的架构图，即可进入**点阵画布全屏无级缩放与拖拽平移检视器**。

> [!IMPORTANT]
> **IMPORTANT（核心契约）**：所有写接口重试必须携带相同的 `X-Idempotency-Key`，服务端保证在 24h 窗口内最多执行一次。

> [!WARNING]
> **WARNING（风险提示）**：热点账户记录禁止在数据库长事务内同步调用外部 RPC，请改用本地消息表（Outbox）异步投递。

> [!CAUTION]
> **CAUTION（破坏性变更告警）**：直接删除历史迁移脚本或修改已发布字段的 Protobuf Tag 编号会导致线上反序列化失败！

---

## 5. 工程圆角表格（对齐、富文本与宽表滚动）

### 5.1 多对齐方式与单元格内富文本

| 字段名（左对齐） | 数据类型（左对齐） | 必填（居中） | 默认值（居中） | 延迟上限（右对齐） | 说明与约束（左对齐） |
| :--- | :--- | :---: | :---: | ---: | :--- |
| `tenant_id` | `string` | **是** | — | `5 ms` | 租户隔离主键，支持转义竖线 `a \| b` |
| `amount_cents` | `int64` | **是** | `0` | `12 ms` | 统一以「分」存储，~~禁止 `double`~~ |
| `idempotency_key` | `string` | **是** | UUID v4 | `8 ms` | 24h 幂等防重令牌，参考 [接口规范](#7-代码块highlightjs路径徽标与-diff) |
| `timeout_ms` | `int32` | 否 | `3000` | `10000 ms` | 下游 RPC 超时阈值，越界返回 `400` |

### 5.2 宽表横向滚动测试

| 服务名称 | 所属域 | 协议 | 读 QPS | 写 QPS | P50 延迟 | P99 延迟 | 存储引擎 | 容灾等级 | 负责人 |
| :--- | :--- | :---: | ---: | ---: | ---: | ---: | :--- | :---: | :--- |
| `api-gateway` | 接入层 | HTTP/3 + gRPC | 120,000 | 35,000 | 1.8 ms | 9.2 ms | Redis Cluster | Multi-AZ | Platform |
| `order-engine` | 交易域 | gRPC | 42,000 | 18,500 | 6.4 ms | 28.5 ms | PostgreSQL 16 | RPO=0 | Core Trade |
| `billing-worker` | 账务域 | Kafka Consumer | 8,200 | 16,000 | 11.2 ms | 45.0 ms | PostgreSQL + ClickHouse | RPO<5s | FinTech |

---

## 6. KaTeX 数学公式扩展

Maki Duo 内置离线 `KaTeX` 引擎及本地 `.woff2` 字体，支持全部 4 种定界符：

### 6.1 行内公式（`$...$` 与 `\\(...\\)`）

- 美元符号行内公式：当时间复杂度为 $O(n \log n)$ 且空间复杂度为 $O(n)$ 时，欧拉恒等式为 $e^{i\pi} + 1 = 0$。
- 反斜杠括号行内公式：系统可用性 \\(A = \frac{\text{MTBF}}{\text{MTBF} + \text{MTTR}}\\) 在 5 个 9 标准下年停机时间不超过 \\(5.26 \text{ min}\\)。

### 6.2 块级公式（`$$...$$` 与 `\\[...\\]`）

双美元符块级公式（吞吐估算与积分）：

$$
QPS_{\max} = \frac{N_{\text{workers}} \times 1000}{T_{\text{db}} + T_{\text{rpc}}} \approx 14,200 \text{ req/s}, \qquad
\int_{-\infty}^{+\infty} e^{-x^2}\thinspace dx = \sqrt{\pi}
$$

反斜杠方括号块级公式（矩阵与分段函数）：

\\[
\mathbf{T} = \begin{bmatrix}
\cos\theta & -\sin\theta & t_x \cr
\sin\theta & \cos\theta & t_y \cr
0 & 0 & 1
\end{bmatrix},
\qquad
f(x) = \begin{cases}
x^2 + 1, & x \ge 0 \cr
-x, & x < 0
\end{cases}
\\]

多行对齐公式（`aligned`）：

$$
\begin{aligned}
\mathcal{L}(\theta) &= -\frac{1}{N} \sum_{i=1}^{N} \left[ y_i \log \hat{y}\_i + (1 - y_i)\log(1 - \hat{y}\_i) \right] + \frac{\lambda}{2}\lVert\theta\rVert\_2^2 \cr
\nabla_\theta \mathcal{L} &= \frac{1}{N} X^\top (\hat{y} - y) + \lambda \theta
\end{aligned}
$$

---

## 7. 代码块（`highlight.js`、路径徽标与 `diff`）

### 7.1 带文件路径徽标的高亮代码块（`lang:path/to/file`）

```swift:Sources/MakiDuoCore/ExampleRouter.swift
import Foundation

public struct RouteResult: Equatable, Sendable {
    public let targetPath: String
    public let anchor: String?

    public func describe() -> String {
        guard let anchor else { return targetPath }
        return "\(targetPath)#\(anchor)"
    }
}
```

```typescript:web/sdk/idempotency.ts
export interface CreateOrderInput {
  tenantId: string;
  amountCents: bigint;
  idempotencyKey: string;
}

export async function createOrder(input: CreateOrderInput): Promise<{ orderId: string }> {
  const res = await fetch("/v1/orders", {
    method: "POST",
    headers: { "X-Idempotency-Key": input.idempotencyKey },
    body: JSON.stringify({ ...input, amountCents: input.amountCents.toString() }),
  });
  if (!res.ok) throw new Error(`HTTP ${res.status}`);
  return res.json();
}
```

### 7.2 `diff` 增删行着色（含文件路径徽标）

```diff:api/order/v1/order.proto
 message CreateOrderRequest {
   string tenant_id = 1;
-  double amount_yuan = 2; // 废弃：存在 IEEE 754 浮点精度误差
+  int64 amount_cents = 2; // 新增：统一以「分」为单位存储
+  string idempotency_key = 3; // 新增：24h 幂等令牌
   int32 timeout_ms = 4;
 }
```

### 7.3 多语言高亮、波浪线围栏与嵌套围栏

```sql:migrations/001_orders.sql
CREATE TABLE orders (
    id BIGINT PRIMARY KEY,
    tenant_id VARCHAR(32) NOT NULL,
    amount_cents BIGINT NOT NULL CHECK (amount_cents > 0),
    idempotency_key VARCHAR(64) NOT NULL UNIQUE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
```

```bash
# 运行核心单元测试并构建原生 .app
swift run MakiDuoTestRunner && ./scripts/build-app.sh
```

波浪线围栏（`~~~json`）：

~~~json:config/gateway.json
{
  "rateLimit": { "qps": 12000, "burst": 24000 },
  "retry": { "maxAttempts": 3, "backoffMs": [50, 150, 500] },
  "offlineMode": true
}
~~~

四反引号嵌套展示 Markdown 代码块：

````markdown
```python
def fib(n: int) -> int:
    a, b = 0, 1
    for _ in range(n):
        a, b = b, a + b
    return a
```
````

无语言标识的纯文本代码块：

```
Plain text block without explicit language tag.
Line 2: 0123456789  ABCDEFGHIJKLMNOPQRSTUVWXYZ
```

---

## 8. 离线架构图表引擎全覆盖

> [!TIP]
> 以下所有图表卡片均支持右上角工具栏：**全屏缩放**（或双击画布）、**复制 2x PNG**、**复制 SVG**、**定位源码**。

### 8.1 Mermaid — 纵向业务流程图 (`flowchart TD` + 子图 + 多行 `<br/>`)

```mermaid
flowchart TD
    A["1. 接收上游业务请求<br/>（校验签名与租户配额）"] --> B{"2. 命中幂等缓存？"}
    B -->|"已命中"| C["直接返回历史处理结果<br/>HTTP 200 (Idempotent)"]
    B -->|"首次请求"| D["3. 执行核心状态机流转<br/>写入主事务表 + Outbox"]

    subgraph AsyncPipeline["异步事件与履约管线"]
        direction LR
        E["Outbox Relay<br/>扫描未投递事件"] --> F["Kafka Topic<br/>order.created"]
        F --> G["Billing Worker<br/>异步入账"]
    end

    D --> E
    D --> H["4. 立即返回 200 Created"]
```

### 8.2 Mermaid — 接口时序图 (`sequenceDiagram`)

```mermaid
sequenceDiagram
    autonumber
    participant C as Client
    participant G as API Gateway
    participant S as OrderService
    participant R as Redis
    participant DB as PostgreSQL

    C->>G: POST /v1/orders (X-Idempotency-Key)
    G->>S: gRPC CreateOrder(req)
    S->>R: SETNX idem:{key} EX 86400
    alt 首次请求（抢锁成功）
        R-->>S: OK
        S->>DB: BEGIN / INSERT orders + outbox / COMMIT
        DB-->>S: Commit OK
        S-->>G: OrderCreated(order_id)
        G-->>C: 200 OK
    else 并发重复请求
        R-->>S: Already Exists
        S-->>G: Return Cached Order
        G-->>C: 200 OK (Cached)
    end
```

### 8.3 Mermaid — 实体关系图 (`erDiagram`)

```mermaid
erDiagram
    TENANT ||--o{ ORDER : places
    ORDER ||--|{ ORDER_ITEM : contains
    ORDER ||--o| PAYMENT_RECORD : settled_by

    TENANT {
        varchar id PK
        varchar name
        int rate_limit_qps
    }
    ORDER {
        bigint id PK
        varchar tenant_id FK
        bigint amount_cents
        varchar idempotency_key UK
        timestamp created_at
    }
    ORDER_ITEM {
        bigint id PK
        bigint order_id FK
        varchar sku_code
        int quantity
    }
    PAYMENT_RECORD {
        bigint id PK
        bigint order_id FK
        varchar channel
        varchar status
    }
```

### 8.4 Mermaid — 状态机 (`stateDiagram-v2`)

```mermaid
stateDiagram-v2
    [*] --> Created: 创建订单
    Created --> Paying: 发起支付
    Created --> Cancelled: 超时关闭 / 用户取消
    Paying --> Paid: 支付回调成功
    Paying --> Failed: 支付失败
    Failed --> Paying: 用户重试
    Paid --> Refunded: 发起全额退款
    Paid --> [*]
    Cancelled --> [*]
    Refunded --> [*]
```

### 8.5 Mermaid — 类图 (`classDiagram`)

```mermaid
classDiagram
    class DocumentSession {
        +URL? fileURL
        +String markdownText
        +Bool isDirty
        +save() Bool
        +goBack()
    }
    class MarkdownAnalyzer {
        +analyze(text) MarkdownAnalysis
        +makeSlug(rawTitle) String
    }
    class LocalLinkRouter {
        +resolve(href, baseDir) LinkRouteAction
    }
    DocumentSession --> MarkdownAnalyzer : uses
    DocumentSession --> LocalLinkRouter : routes links
```

### 8.6 Mermaid — 甘特图 (`gantt`) 与饼图 (`pie`)

```mermaid
gantt
    title 交易中台 V2 迭代排期
    dateFormat YYYY-MM-DD
    section 架构设计
    接口契约评审       :done, des1, 2026-12-01, 3d
    数据库分片方案     :done, des2, after des1, 3d
    section 核心研发
    幂等状态机实现     :active, dev1, after des2, 5d
    Outbox 异步投递    :dev2, after dev1, 4d
    section 压测上线
    全链路压测与演练   :test1, after dev2, 3d
```

```mermaid
pie showData
    title 端到端请求耗时占比 (ms)
    "数据库主事务" : 42
    "下游风控 RPC" : 28
    "Redis 幂等与缓存" : 12
    "网关鉴权与序列化" : 18
```

### 8.7 Graphviz DOT — `dot` 语言标识（微服务依赖拓扑）

```dot
digraph ServiceTopology {
    rankdir=LR;
    graph [pad="0.25", nodesep="0.45", ranksep="0.75"];
    node [shape=box, style="rounded,filled", fontname="PingFang SC"];
    edge [fontname="PingFang SC", fontsize=11];

    Gateway [label="API Gateway"];
    Auth    [label="Auth Service"];
    Order   [label="Order Engine"];
    Billing [label="Billing Worker"];
    Redis   [label="Redis Cluster", shape=cylinder];
    Kafka   [label="Kafka EventBus"];
    PG      [label="Primary DB", shape=cylinder];

    Gateway -> { Auth Order };
    Order -> Redis [label="Lua 预扣减"];
    Order -> PG [label="主事务"];
    Order -> Kafka [label="Outbox"];
    Kafka -> Billing -> PG;
}
```

### 8.8 Graphviz DOT — `graphviz` 别名（分层集群子图）

```graphviz
digraph LayeredCluster {
    rankdir=TB;
    graph [pad="0.2", nodesep="0.4", ranksep="0.55"];
    node [shape=box, style="rounded,filled", fontname="PingFang SC"];

    subgraph cluster_edge {
        label="接入层";
        CDN [label="Edge CDN"];
        WAF [label="WAF + LB"];
        CDN -> WAF;
    }

    subgraph cluster_app {
        label="业务服务层";
        SVC_A [label="Catalog Service"];
        SVC_B [label="Checkout Service"];
    }

    WAF -> SVC_A [label="只读流量"];
    WAF -> SVC_B [label="交易流量"];
    SVC_B -> SVC_A [label="校验价格"];
}
```

### 8.9 Nomnoml — 统一视觉风格 UML 类图 (`nomnoml`)

```nomnoml
#direction: right
[OrderAggregate|+orderId: UUID;+tenantId: String;+status: OrderStatus|+submit();+cancel()]
[<abstract>PaymentGateway|+charge(cents: Int64);+refund(txId: String)]
[StripeAdapter|+apiKey: Secret|+charge(cents: Int64);+refund(txId: String)]
[<database>OrderRepository|+save(agg);+findById(id)]

[OrderAggregate] -> [PaymentGateway]
[StripeAdapter] -:> [PaymentGateway]
[OrderAggregate] --> [OrderRepository]
```

### 8.10 Markmap — 离线思维导图 (`markmap`)

```markmap
# Maki Duo 全语法与扩展矩阵
## 1. 基础与 GFM 扩展
- 标题大纲与 Slug 去重
- 5 级工程 Callout 告警块
- 圆角表格与宽表横向滚动
- 可交互复选框源码回写
## 2. 架构图表栈
- Mermaid（流程 / 时序 / ER / 状态 / 类 / 甘特 / 饼图）
- Graphviz（dot / graphviz）
- Nomnoml UML 类图
- Markmap 离线脑图
- PlantUML（plantuml / puml 隐私锁）
## 3. 工程效率特性
- KaTeX 离线数学公式
- highlight.js 路径徽标与 Diff
- 本地相对链接路由与 ◀/▶ 历史栈
- PDF / 单文件 HTML / 2x PNG 离线导出
```

### 8.11 PlantUML — `plantuml` 与 `puml` 别名（本地隐私安全锁）

> [!NOTE]
> 默认处于**本机 CLI 隐私安全锁**模式：若本机已安装 `plantuml`（如 `brew install plantuml`）将离线直出 SVG；未安装时会在图表区展示安全提示，也可在 `⌘,` 设置中切换为企业内网或公网服务。

使用 `plantuml` 标识：

```plantuml
@startuml
actor "客户端" as User
boundary "API Gateway" as GW
control "Order Service" as Svc
database "PostgreSQL" as DB

User -> GW : HTTPS POST /v1/orders
GW -> Svc : gRPC CreateOrder
Svc -> DB : INSERT INTO orders
DB --> Svc : OK
Svc --> User : 200 Created
@enduml
```

使用 `puml` 别名：

```puml
@startuml
package "Maki Duo.app" {
  [NSTextView Editor] --> [MarkdownAnalyzer]
  [WKWebView Preview] --> [LocalLinkRouter]
  [DocumentExporter] --> [WKWebView Preview]
}
@enduml
```

---

## 9. 原生 HTML 内嵌扩展 (`html: true`)

Maki Duo 的 `markdown-it` 实例开启了 `html: true`，以下原生 HTML 标签可直接渲染：

1. **快捷键标签 `<kbd>`**：按 <kbd>⌃</kbd><kbd>⌘</kbd><kbd>S</kbd> 切换大纲，按 <kbd>⇧</kbd><kbd>⌘</kbd><kbd>P</kbd> 弹出副屏预览，按 <kbd>⇧</kbd><kbd>⌘</kbd><kbd>E</kbd> 导出文档。
2. **上下标与高亮标记**：水分子 H<sub>2</sub>O、吞吐上限 2<sup>16</sup> = 65,536、<mark>重点审阅条款</mark>、缩写提示 <abbr title="Application Programming Interface">API</abbr>。
3. **原生折叠面板 `<details>` / `<summary>`**：

<details>
<summary>点击展开：查看离线导出管线与图片内联说明</summary>

- 导出 **单文件离线 HTML** 时，已渲染的 SVG 架构图、`KaTeX` 字体（Base64 `.woff2`）、代码高亮 CSS 与本地相对路径图片会自动内联打包。
- 导出 **2x Retina 长图 PNG** 时，采用分块离屏拼接突破 GPU 纹理高度上限。

</details>

---

## 10. 本地图片与相对链接路由测试

### 10.1 本地相对路径图片（`maki://local/` 离线协议）

Markdown 语法引用仓库内真实图片（测试 `../` 上级相对路径解析与图片标题）：

![Maki Duo 应用图标](../assets/logos/optical-m-1024.png "Maki Duo App Icon")

表格内嵌入 Markdown 相对路径图片（同时验证深浅两版图标与表格自适应）：

| 浅色光学图标 | 深色光学图标 |
| :---: | :---: |
| ![Optical M Light](../assets/logos/optical-m-1024.png) | ![Optical M Dark](../assets/logos/optical-m-dark-1024.png) |

### 10.2 本地与外部链接路由（`LocalLinkRouter`）

| 链接类型 | 测试链接 | 预期行为 |
| :--- | :--- | :--- |
| 页内标题锚点 | [回到文档顶部](#maki-duo-全语法与扩展测试文档) | 平滑滚动至对应标题 |
| 已存在的本地 `.md` | [打开项目 README](../README.md) | 当前窗口打开并压入顶栏 `◀ / ▶` 历史栈（`⌘ + 点击` 可新窗口打开） |
| 本地 `.md` 带锚点 | [打开 README 核心特性](../README.md#核心特性) | 切换文档并定位到指定标题 |
| 无后缀 Wiki 风格链接 | [打开设计文档 DESIGN](../DESIGN) | 自动补全 `.md` 并打开 |
| 尚不存在的本地 `.md` | [测试一键创建新文档](./sandbox-draft.md) | 弹出提示询问是否自动创建并打开 |
| 本地非 Markdown 文件 | [打开 Package.swift](../Package.swift) | 调用 macOS 默认应用打开 |
| 外部网页链接 | [访问 Markdown-it 仓库](https://github.com/markdown-it/markdown-it) | 调用系统默认浏览器打开 |
| 邮件链接 | [发送反馈邮件](mailto:dev@example.com) | 调用默认邮件客户端 |

---

## 11. 交互与防炸屏容错自测清单

完成静态渲染核验后，可按以下清单测试动态交互能力：

- [ ] **防炸屏容错**：任意删掉上方某个 Mermaid 节点末尾的 `"]`，确认图表**保留上一帧有效 SVG**（半透明降级），底部出现单行琥珀色提示条，页面零跳动；补回引号后自动恢复。
- [ ] **大图全屏检视器**：双击任意架构图，测试滚轮缩放、鼠标拖拽平移、`1:1` 复位、顶部 `PNG` 复制及 `Esc` 关闭。
- [ ] **剪贴板贴图 (`⌘V`)**：截图后在编辑器中按 `⌘V`，验证图片自动落盘并插入相对路径。
- [ ] **外观与主题切换 (`⌘,`)**：依次切换 `Typora` / `GitHub` / `Paper` / `Nord` 主题以及浅色/深色外观，验证图表节点、边标签胶囊与代码高亮的 WCAG 对比度。
- [ ] **多格式离线导出 (`⇧⌘E`)**：分别导出 **PDF（连续长卷 & A4 分页）**、**离线单文件 HTML**、**2x Retina 长图 PNG**，确认目录生成、图表完整无截断、KaTeX 公式字体与本地图片均正常呈现。
