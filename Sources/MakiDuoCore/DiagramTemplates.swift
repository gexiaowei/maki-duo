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
    public static let all: [DiagramTemplate] = [
        DiagramTemplate(
            id: "mermaid-seq",
            category: "图表",
            title: "时序图",
            engineBadge: "Mermaid",
            symbolName: "arrow.left.arrow.right",
            snippet: """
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
            """
        ),
        DiagramTemplate(
            id: "mermaid-td",
            category: "图表",
            title: "流程图",
            engineBadge: "Mermaid",
            symbolName: "arrow.triangle.branch",
            snippet: """
            ```mermaid
            flowchart TD
                A["1. 接收上游业务请求<br/>（校验签名与租户配额）"] --> B{"2. 命中幂等缓存？"}
                B -->|"已命中"| C["直接返回历史处理结果"]
                B -->|"首次请求"| D["3. 执行核心状态机流转<br/>写入事务表 + Outbox 消息"]
                D --> E["4. 异步投递下游事件并返回 200"]
            ```
            """
        ),
        DiagramTemplate(
            id: "graphviz-dag",
            category: "图表",
            title: "依赖拓扑图",
            engineBadge: "Graphviz DOT",
            symbolName: "network",
            snippet: """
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
            """
        ),
        DiagramTemplate(
            id: "nomnoml-uml",
            category: "图表",
            title: "UML 类图",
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
            category: "图表",
            title: "思维导图",
            engineBadge: "Markmap",
            symbolName: "rectangle.connected.to.line.below",
            snippet: """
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
            """
        ),
        DiagramTemplate(
            id: "mermaid-er",
            category: "图表",
            title: "ER 关系图",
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
            category: "图表",
            title: "PlantUML 架构图",
            engineBadge: "PlantUML",
            symbolName: "square.stack.3d.up",
            snippet: """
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
            """
        ),
        DiagramTemplate(
            id: "callout-warning",
            category: "内容块",
            title: "Warning 告警块",
            engineBadge: "Callout",
            symbolName: "exclamationmark.triangle",
            snippet: """
            > [!WARNING]
            > **并发与兼容性注意**：热点记录禁止在长事务内同步调用外部 RPC，请改用本地消息表异步投递。
            """
        ),
        DiagramTemplate(
            id: "callout-important",
            category: "内容块",
            title: "Important 说明块",
            engineBadge: "Callout",
            symbolName: "checkmark.shield",
            snippet: """
            > [!IMPORTANT]
            > **核心幂等契约**：所有写接口重试必须携带相同 `X-Idempotency-Key`，服务端保证在 24h 窗口内最多执行一次。
            """
        ),
        DiagramTemplate(
            id: "api-spec-table",
            category: "内容块",
            title: "表格",
            engineBadge: "Table",
            symbolName: "tablecells",
            snippet: """
            | 字段名 | 类型 | 必填 | 默认值 | 说明与约束 |
            | :--- | :--- | :---: | :---: | :--- |
            | `tenant_id` | `string` | 是 | — | 租户隔离主键，长度 `1~32` |
            | `amount_cents` | `int64` | 是 | — | 交易金额（单位：分，必须 `> 0`） |
            | `idempotency_key` | `string` | 是 | — | 客户端幂等令牌（UUID v4，24h 防重） |
            | `timeout_ms` | `int32` | 否 | `3000` | 下游 RPC 超时阈值（范围 `500~10000`） |
            """
        ),
        DiagramTemplate(
            id: "code-diff",
            category: "内容块",
            title: "Diff 代码块",
            engineBadge: "Diff",
            symbolName: "plus.forwardslash.minus",
            snippet: """
            ```diff:api/order/v1/order.proto
             message CreateOrderRequest {
               string tenant_id = 1;
            -  double amount_yuan = 2; // 废弃：存在浮点精度误差
            +  int64 amount_cents = 2; // 新增：统一以「分」为单位存储
            +  string idempotency_key = 3;
             }
            ```
            """
        ),
        DiagramTemplate(
            id: "katex-complexity",
            category: "内容块",
            title: "数学公式",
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
