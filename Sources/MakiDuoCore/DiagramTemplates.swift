import Foundation

public struct DiagramTemplate: Identifiable, Equatable, Sendable {
    public let id: String
    public let category: String
    public let title: String
    public let engineBadge: String
    public let symbolName: String
    public let snippet: String

    public init(id: String, category: String, title: String, engineBadge: String, symbolName: String, snippet: String) {
        self.id = id
        self.category = category
        self.title = title
        self.engineBadge = engineBadge
        self.symbolName = symbolName
        self.snippet = snippet
    }
}

public enum DiagramTemplates {
    public static var all: [DiagramTemplate] {
        let isZH = (L10n.currentLanguage == .simplifiedChinese)
        let diagramCat = L10n.tr("template.category.diagram")
        let blockCat = L10n.tr("template.category.block")

        return [
            DiagramTemplate(
                id: "mermaid-seq",
                category: diagramCat,
                title: L10n.tr("template.title.mermaid_seq"),
                engineBadge: "Mermaid",
                symbolName: "arrow.left.arrow.right",
                snippet: isZH ? """
                ```mermaid
                sequenceDiagram
                    autonumber
                    participant C as Client
                    participant G as API Gateway
                    participant S as OrderService
                    participant DB as PostgreSQL

                    C->>G: POST /v1/orders (Idempotency-Key)
                    G->>S: RPC CreateOrder(req)
                    S->>DB: BEGIN & 扣减库存与写入幂等键
                    DB-->>S: Commit OK
                    S-->>G: OrderCreated(order_id)
                    G-->>C: 200 OK { order_id, status }
                ```
                """ : """
                ```mermaid
                sequenceDiagram
                    autonumber
                    participant C as Client
                    participant G as API Gateway
                    participant S as OrderService
                    participant DB as PostgreSQL

                    C->>G: POST /v1/orders (Idempotency-Key)
                    G->>S: RPC CreateOrder(req)
                    S->>DB: BEGIN & reserve stock + idempotency key
                    DB-->>S: Commit OK
                    S-->>G: OrderCreated(order_id)
                    G-->>C: 200 OK { order_id, status }
                ```
                """
            ),
            DiagramTemplate(
                id: "mermaid-td",
                category: diagramCat,
                title: L10n.tr("template.title.mermaid_td"),
                engineBadge: "Mermaid",
                symbolName: "arrow.triangle.branch",
                snippet: isZH ? """
                ```mermaid
                flowchart TD
                    A["1. 接收上游业务请求<br/>（校验签名与租户配额）"] --> B{"2. 命中幂等缓存？"}
                    B -->|"已命中"| C["直接返回历史处理结果"]
                    B -->|"首次请求"| D["3. 执行核心状态机流转<br/>写入事务表 + Outbox 消息"]
                    D --> E["4. 异步投递下游事件并返回 200"]
                ```
                """ : """
                ```mermaid
                flowchart TD
                    A["1. Receive Upstream Request<br/>(Verify signature & tenant quota)"] --> B{"2. Idempotency Cache Hit?"}
                    B -->|"Hit"| C["Return Cached Response"]
                    B -->|"First Request"| D["3. Run Core State Machine<br/>Write DB Transaction + Outbox Event"]
                    D --> E["4. Publish Event Asynchronously & Return 200"]
                ```
                """
            ),
            DiagramTemplate(
                id: "graphviz-dag",
                category: diagramCat,
                title: L10n.tr("template.title.graphviz_dag"),
                engineBadge: "Graphviz DOT",
                symbolName: "network",
                snippet: isZH ? """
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
                    Order -> Redis [label="预扣库存"];
                    Order -> PG [label="主事务"];
                    Order -> Kafka [label="Outbox"];
                    Kafka -> Billing -> PG;
                }
                ```
                """ : """
                ```dot
                digraph ServiceTopology {
                    rankdir=LR;
                    graph [pad="0.25", nodesep="0.45", ranksep="0.75"];
                    node [shape=box, style="rounded,filled", fontname="Helvetica Neue"];
                    edge [fontname="Helvetica Neue", fontsize=11];

                    Gateway [label="API Gateway"];
                    Auth    [label="Auth Service"];
                    Order   [label="Order Engine"];
                    Billing [label="Billing Worker"];
                    Redis   [label="Redis Cluster", shape=cylinder];
                    Kafka   [label="Kafka EventBus"];
                    PG      [label="Primary DB", shape=cylinder];

                    Gateway -> { Auth Order };
                    Order -> Redis [label="Reserve Stock"];
                    Order -> PG [label="Primary Tx"];
                    Order -> Kafka [label="Outbox"];
                    Kafka -> Billing -> PG;
                }
                ```
                """
            ),
            DiagramTemplate(
                id: "nomnoml-uml",
                category: diagramCat,
                title: L10n.tr("template.title.nomnoml_uml"),
                engineBadge: "Nomnoml",
                symbolName: "rectangle.3.group",
                snippet: """
                ```nomnoml
                #direction: right
                [OrderAggregate|+orderId: UUID;+tenantId: String;+status: OrderStatus|+submit();+cancel()]
                [<abstract>PaymentGateway|+charge(cents: Int64);+refund(txId: String)]
                [OrderAggregate] -> [PaymentGateway]
                [StripeAdapter] -:> [PaymentGateway]
                ```
                """
            ),
            DiagramTemplate(
                id: "markmap-tree",
                category: diagramCat,
                title: L10n.tr("template.title.markmap_tree"),
                engineBadge: "Markmap",
                symbolName: "rectangle.connected.to.line.below",
                snippet: isZH ? """
                ```markmap
                # 系统重构技术方案
                ## 1. 接入网关层
                - 统一鉴权与速率限制
                - 灰度流量染色路由
                ## 2. 核心交易域
                - 幂等防重状态机
                - 本地消息表最终一致
                ## 3. 可观测与容灾
                - OpenTelemetry 全链路追踪
                - 核心降级开关与演练
                ```
                """ : """
                ```markmap
                # System Refactoring Proposal
                ## 1. Edge Gateway
                - Unified Auth & Rate Limiting
                - Canary Traffic Routing
                ## 2. Core Transaction Domain
                - Idempotent State Machine
                - Transactional Outbox Pattern
                ## 3. Observability & Resilience
                - OpenTelemetry Tracing
                - Circuit Breakers & Game Days
                ```
                """
            ),
            DiagramTemplate(
                id: "mermaid-er",
                category: diagramCat,
                title: L10n.tr("template.title.mermaid_er"),
                engineBadge: "Mermaid",
                symbolName: "cylinder.split.1x2",
                snippet: """
                ```mermaid
                erDiagram
                    TENANT ||--o{ ORDER : places
                    ORDER ||--|{ ORDER_ITEM : contains
                    ORDER {
                        bigint id PK
                        varchar tenant_id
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
                ```
                """
            ),
            DiagramTemplate(
                id: "plantuml-c4",
                category: diagramCat,
                title: L10n.tr("template.title.plantuml_c4"),
                engineBadge: "PlantUML",
                symbolName: "square.stack.3d.up",
                snippet: isZH ? """
                ```plantuml
                @startuml
                actor "客户端" as User
                boundary "API Gateway" as GW
                control "Order Service" as Svc
                database "PostgreSQL" as DB

                User -> GW : HTTPS POST /orders
                GW -> Svc : gRPC CreateOrder
                Svc -> DB : INSERT INTO orders
                DB --> Svc : OK
                Svc --> User : 200 Created
                @enduml
                ```
                """ : """
                ```plantuml
                @startuml
                actor "Client" as User
                boundary "API Gateway" as GW
                control "Order Service" as Svc
                database "PostgreSQL" as DB

                User -> GW : HTTPS POST /orders
                GW -> Svc : gRPC CreateOrder
                Svc -> DB : INSERT INTO orders
                DB --> Svc : OK
                Svc --> User : 200 Created
                @enduml
                ```
                """
            ),
            DiagramTemplate(
                id: "callout-warning",
                category: blockCat,
                title: L10n.tr("template.title.callout_warning"),
                engineBadge: "Callout",
                symbolName: "exclamationmark.triangle",
                snippet: isZH ? """
                > [!WARNING]
                > **并发与兼容性注意**：热点记录禁止在长事务内同步调用外部 RPC，请改用本地消息表异步投递。
                """ : """
                > [!WARNING]
                > **Concurrency & Compatibility**: Avoid synchronous external RPC calls inside long database transactions; publish via the outbox table instead.
                """
            ),
            DiagramTemplate(
                id: "callout-important",
                category: blockCat,
                title: L10n.tr("template.title.callout_important"),
                engineBadge: "Callout",
                symbolName: "checkmark.shield",
                snippet: isZH ? """
                > [!IMPORTANT]
                > **核心幂等契约**：所有写接口重试必须携带相同 `X-Idempotency-Key`，服务端保证在 24h 窗口内最多执行一次。
                """ : """
                > [!IMPORTANT]
                > **Idempotency Contract**: Every write retry must reuse the same `X-Idempotency-Key`; the server guarantees at-most-once execution within 24 hours.
                """
            ),
            DiagramTemplate(
                id: "api-spec-table",
                category: blockCat,
                title: L10n.tr("template.title.api_spec_table"),
                engineBadge: "Table",
                symbolName: "tablecells",
                snippet: isZH ? """
                | 字段名 | 类型 | 必填 | 默认值 | 说明与约束 |
                | :--- | :--- | :---: | :---: | :--- |
                | `tenant_id` | `string` | 是 | — | 租户隔离主键，长度 `1~32` |
                | `amount_cents` | `int64` | 是 | — | 交易金额（单位：分，必须 `> 0`） |
                | `idempotency_key` | `string` | 是 | — | 客户端幂等令牌（UUID v4，24h 防重） |
                | `timeout_ms` | `int32` | 否 | `3000` | 下游 RPC 超时阈值（范围 `500~10000`） |
                """ : """
                | Field | Type | Required | Default | Description & Constraints |
                | :--- | :--- | :---: | :---: | :--- |
                | `tenant_id` | `string` | Yes | — | Tenant isolation key (`1..32` chars) |
                | `amount_cents` | `int64` | Yes | — | Transaction amount in minor units (`> 0`) |
                | `idempotency_key` | `string` | Yes | — | Client deduplication token (UUID v4, 24h TTL) |
                | `timeout_ms` | `int32` | No | `3000` | Downstream RPC timeout (`500..10000`) |
                """
            ),
            DiagramTemplate(
                id: "code-diff",
                category: blockCat,
                title: L10n.tr("template.title.code_diff"),
                engineBadge: "Diff",
                symbolName: "plus.forwardslash.minus",
                snippet: isZH ? """
                ```diff:api/order/v1/order.proto
                 message CreateOrderRequest {
                   string tenant_id = 1;
                -  double amount_yuan = 2; // 废弃：存在浮点精度误差
                +  int64 amount_cents = 2; // 新增：统一以「分」为单位存储
                +  string idempotency_key = 3;
                 }
                ```
                """ : """
                ```diff:api/order/v1/order.proto
                 message CreateOrderRequest {
                   string tenant_id = 1;
                -  double amount = 2; // Deprecated: floating-point rounding risk
                +  int64 amount_cents = 2; // Added: integer minor units
                +  string idempotency_key = 3;
                 }
                ```
                """
            ),
            DiagramTemplate(
                id: "katex-complexity",
                category: blockCat,
                title: L10n.tr("template.title.katex_complexity"),
                engineBadge: "KaTeX",
                symbolName: "function",
                snippet: """
                $$
                QPS_{\\max} = \\frac{N_{\\text{workers}} \\times 1000}{T_{\\text{db}} + T_{\\text{rpc}}} \\approx 12,500 \\text{ req/s}
                $$
                """
            )
        ]
    }
}
