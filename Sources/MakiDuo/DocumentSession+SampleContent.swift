import Foundation
import MakiDuoCore

extension DocumentSession {
    // MARK: - Default Welcome Document

    public static var welcomeSampleMarkdown: String {
        L10n.currentLanguage == .simplifiedChinese ? welcomeSampleMarkdownZH : welcomeSampleMarkdownEN
    }

    public static let welcomeSampleMarkdownEN = #"""
    # Order & Inventory Consistency Design

    > [!NOTE]
    > Sample technical RFC in **Maki Duo**. Switch views with `⌘1` / `⌘2` / `⌘3`, open the auxiliary preview with `⇧⌘P`, or toggle the AI sidebar with `⌘J`.

    ## 1. Context & Goals

    During peak traffic events, the monolithic checkout module becomes a database bottleneck due to long-running distributed locks. We are splitting **Order**, **Inventory**, and **Payment** into independent services with three core targets:

    - Checkout API P99 latency **< 120 ms**
    - Strict **zero-oversell** guarantee under concurrent retries
    - End-to-end **idempotent** payment callbacks and replayable events

    ## 2. Checkout Flow & Async Outbox

    ```mermaid
    flowchart TD
        A["1. Receive CreateOrder Request<br/>Validate tenant quota & signature"] --> B{"2. Hit Idempotency Key?"}
        B -->|"Cached"| C["Return Existing Order<br/>HTTP 200 (Idempotent)"]
        B -->|"First Request"| D["3. Reserve SKU Stock via Redis Lua"]
        D -->|"Insufficient"| X["Reject with 409 Out of Stock"]
        D -->|"Reserved"| E["4. Commit Order + Outbox Event<br/>Single PostgreSQL Transaction"]

        subgraph AsyncPipeline["Async Fulfillment Pipeline"]
            direction LR
            F["Outbox Relay"] --> G["Kafka: order.created"]
            G --> H["Inventory & Billing Workers"]
        end

        E --> F
        E --> I["5. Return 201 Created (PENDING)"]
    ```

    ## 3. Idempotent Sequence Diagram

    ```mermaid
    sequenceDiagram
        autonumber
        participant C as Client
        participant G as API Gateway
        participant O as Order Service
        participant R as Redis Cluster
        participant DB as PostgreSQL
        participant P as Payment Service

        C->>G: POST /v1/orders (X-Idempotency-Key)
        G->>O: gRPC CreateOrder(req)
        O->>R: SETNX idem:{key} EX 86400
        alt First Request
            R-->>O: OK + Lua Reserve Stock
            O->>DB: INSERT orders & outbox_events
            DB-->>O: Commit OK
            O-->>C: 201 Created (PENDING)
            C->>P: Pay(order_id)
            P-->>O: Webhook(PAID)
        else Duplicate Retry
            R-->>O: Exists
            O-->>C: 200 OK (Cached Snapshot)
        end
    ```

    ## 4. Service Topology & Breakdown

    ```dot
    digraph ServiceTopology {
        rankdir=LR;
        graph [pad="0.2", nodesep="0.45", ranksep="0.7"];
        node [shape=box, style="rounded,filled", fontname="Helvetica Neue"];
        edge [fontname="Helvetica Neue", fontsize=11];

        Gateway   [label="API Gateway"];
        Order     [label="Order Service"];
        Inventory [label="Inventory Service"];
        Payment   [label="Payment Callback"];
        Redis     [label="Redis Cluster", shape=cylinder];
        Kafka     [label="Kafka EventBus"];
        PG        [label="PostgreSQL", shape=cylinder];

        Gateway -> { Order Payment };
        Order -> Redis [label="Lua Reserve"];
        Order -> PG [label="Local Tx + Outbox"];
        Order -> Kafka [label="Relay"];
        Kafka -> Inventory -> PG;
    }
    ```

    ```markmap
    # Consistency Safeguards
    ## Ingress Protection
    - 24h X-Idempotency-Key deduplication
    - Per-SKU token bucket rate limiting
    ## Storage & Messaging
    - Integer minor-unit amounts (int64 cents)
    - Transactional Outbox + at-least-once relay
    ## Recovery & Compensation
    - Unpaid reservation auto-expiry (15 min TTL)
    - Nightly Redis vs DB stock reconciliation
    ```

    ## 5. Strategy Comparison & Contract Diff

    | Approach | Consistency | Write Throughput | Complexity | Decision |
    | :--- | :---: | :---: | :---: | :--- |
    | Distributed 2PC / XA | Strong | Low | High | Rejected (lock amplification) |
    | Redis Lua + Reservation | Eventual | High | Medium | **Adopted** for stock reservation |
    | Transactional Outbox | Eventual | High | Low | **Adopted** for payment & fulfillment |

    > [!WARNING]
    > Stock reservation TTL (`15m`) must be strictly longer than the payment gateway timeout (`10m`) plus clock-skew buffer, preventing paid orders from hitting expired reservations.

    ```diff:api/order/v1/order.proto
     message CreateOrderRequest {
       string account_id = 1;
    -  double total_amount = 2; // Deprecated: IEEE 754 rounding risk
    +  int64 amount_cents = 2;  // Minor units (int64)
    +  string idempotency_key = 3;
       repeated OrderLine items = 4;
     }
    ```

    Single-shard peak capacity estimate with burst factor $k = 1.6$:

    $$
    QPS_{\max} = \frac{N_{\text{workers}} \times 1000}{T_{\text{db}} + T_{\text{redis}}} \times \frac{1}{k} \approx 12,500 \text{ req/s}
    $$

    ## 6. Review Checklist

    - [x] Idempotency key schema and 24-hour TTL eviction policy
    - [x] Transactional Outbox table partitioning and relay backoff
    - [ ] Load test at 3x peak traffic with chaos fault injection
    - [ ] Canary rollout & 1-click traffic rollback playbook
    """#

    public static let welcomeSampleMarkdownZH = #"""
    # 订单与库存一致性设计方案

    > [!NOTE]
    > **Maki Duo** 示例技术方案。支持 `⌘1` 源码、`⌘2` 双栏、`⌘3` 预览切换，`⇧⌘P` 打开独立副屏预览，`⌘J` 呼出右侧 AI 助手。

    ## 1. 背景与设计目标

    单体交易模块在大促高峰期受限于跨表长事务锁，下单链路延迟明显抖动。本次改造将**订单**、**库存**、**支付回调**拆分为独立服务，核心目标如下：

    - 下单核心接口 P99 延迟 **< 120 ms**
    - 高并发重试场景下严格**零超卖**
    - 支付回调与异步事件**全链路幂等**、可安全重放

    ## 2. 下单主流程与异步 Outbox

    ```mermaid
    flowchart TD
        A["1. 接收创建订单请求<br/>校验签名与用户配额"] --> B{"2. 命中幂等令牌？"}
        B -->|"已命中"| C["返回历史订单快照<br/>HTTP 200 (Idempotent)"]
        B -->|"首次请求"| D["3. Redis Lua 原子预占库存"]
        D -->|"库存不足"| X["快速失败返回 409"]
        D -->|"预占成功"| E["4. 本地事务写入订单表 + Outbox"]

        subgraph AsyncPipeline["异步履约与账务管线"]
            direction LR
            F["Outbox Relay"] --> G["Kafka: order.created"]
            G --> H["库存落库 & 账务消费"]
        end

        E --> F
        E --> I["5. 返回 201 Created (PENDING)"]
    ```

    ## 3. 服务间幂等时序

    ```mermaid
    sequenceDiagram
        autonumber
        participant C as Client
        participant G as API Gateway
        participant O as Order Service
        participant R as Redis Cluster
        participant DB as PostgreSQL
        participant P as Payment Service

        C->>G: POST /v1/orders (X-Idempotency-Key)
        G->>O: gRPC CreateOrder(req)
        O->>R: SETNX idem:{key} EX 86400
        alt 首次请求
            R-->>O: 抢锁成功 + Lua 预扣减库存
            O->>DB: INSERT orders & outbox_events
            DB-->>O: Commit OK
            O-->>C: 201 Created (PENDING)
            C->>P: 发起支付(order_id)
            P-->>O: 支付成功回调(PAID)
        else 并发重复重试
            R-->>O: 已存在幂等记录
            O-->>C: 200 OK (返回已创建订单)
        end
    ```

    ## 4. 服务拓扑与方案拆解

    ```dot
    digraph ServiceTopology {
        rankdir=LR;
        graph [pad="0.2", nodesep="0.45", ranksep="0.7"];
        node [shape=box, style="rounded,filled", fontname="PingFang SC"];
        edge [fontname="PingFang SC", fontsize=11];

        Gateway   [label="API Gateway"];
        Order     [label="Order Service"];
        Inventory [label="Inventory Service"];
        Payment   [label="Payment Callback"];
        Redis     [label="Redis Cluster", shape=cylinder];
        Kafka     [label="Kafka EventBus"];
        PG        [label="PostgreSQL", shape=cylinder];

        Gateway -> { Order Payment };
        Order -> Redis [label="Lua 预占"];
        Order -> PG [label="主事务 + Outbox"];
        Order -> Kafka [label="异步投递"];
        Kafka -> Inventory -> PG;
    }
    ```

    ```markmap
    # 一致性保障要点
    ## 接入防重
    - 24h X-Idempotency-Key 幂等拦截
    - 热点 SKU 令牌桶限流
    ## 存储与消息
    - 金额统一使用 int64 分存储
    - 本地事务表 Outbox 至少投递一次
    ## 补偿与对账
    - 未支付订单 15 分钟自动关单释库
    - Redis 与 DB 库存准实时核对
    ```

    ## 5. 方案对比与接口契约变更

    | 方案 | 一致性模型 | 写入吞吐 | 实现复杂度 | 结论 |
    | :--- | :---: | :---: | :---: | :--- |
    | 分布式两阶段提交 (2PC) | 强一致 | 低 | 高 | 锁竞争严重，放弃 |
    | Redis Lua 预占 + 异步落库 | 最终一致 | 高 | 中 | **采用**（核心库存预扣减） |
    | 本地消息表 (Outbox) | 最终一致 | 高 | 低 | **采用**（支付回调与履约解耦） |

    > [!WARNING]
    > 库存预占 TTL（`15m`）必须大于支付渠道超时关闭时间（`10m`）加时钟漂移冗余，避免出现“支付成功但预占库存已释放”的异常窗口。

    ```diff:api/order/v1/order.proto
     message CreateOrderRequest {
       string account_id = 1;
    -  double total_amount = 2; // 废弃：存在浮点舍入风险
    +  int64 amount_cents = 2;  // 统一以「分」为单位存储 (int64)
    +  string idempotency_key = 3;
       repeated OrderLine items = 4;
     }
    ```

    计入突发流量系数 $k = 1.6$ 后的单分片峰值吞吐估算：

    $$
    QPS_{\max} = \frac{N_{\text{workers}} \times 1000}{T_{\text{db}} + T_{\text{redis}}} \times \frac{1}{k} \approx 12,500 \text{ req/s}
    $$

    ## 6. 评审清单

    - [x] 幂等键编码规则与 24h 过期清理策略
    - [x] Outbox 事件表按天分区与指数退避重试
    - [ ] 大促 3 倍峰值全链路压测与故障注入演练
    - [ ] 灰度切流比例与一键回滚预案
    """#
}
