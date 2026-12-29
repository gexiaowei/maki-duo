# 订单服务拆分方案

> [!NOTE]
> 本文是 **Maki Duo** 的演示文档：一份典型的技术方案评审稿，包含流程图、时序图、接口定义和评审清单。

## 1. 背景与目标

单体订单模块在大促期间成为瓶颈，计划将**下单**、**库存**、**支付**拆分为独立服务，目标：

- 下单接口 P99 延迟 **< 200ms**
- 库存扣减保证**不超卖**
- 支付回调**幂等**，可重放

## 2. 下单主流程

```mermaid
flowchart TD
    A[用户提交订单] --> B{库存预占}
    B -- 成功 --> C[创建订单<br/>状态: PENDING]
    B -- 失败 --> X[返回库存不足]
    C --> D[发起支付]
    D --> E{支付结果}
    E -- 成功 --> F[确认扣减库存<br/>订单: PAID]
    E -- 超时/失败 --> G[释放预占库存<br/>订单: CANCELLED]
```

## 3. 服务间时序

```mermaid
sequenceDiagram
    participant C as Client
    participant O as Order
    participant I as Inventory
    participant P as Payment
    C->>O: POST /orders
    O->>I: reserve(sku, qty)
    I-->>O: reserved
    O-->>C: 201 Created (PENDING)
    C->>P: pay(orderId)
    P-->>O: callback(PAID)
    O->>I: commit(orderId)
```

## 4. 接口定义

```proto:api/order.proto
service OrderService {
  rpc CreateOrder(CreateOrderRequest) returns (Order);
  rpc GetOrder(GetOrderRequest) returns (Order);
}

message CreateOrderRequest {
  string user_id = 1;
  repeated Item items = 2;
  string idempotency_key = 3;
}
```

## 5. 方案对比

| 方案 | 一致性 | 复杂度 | 结论 |
| :--- | :---: | :---: | :--- |
| 两阶段提交 (2PC) | 强一致 | 高 | 吞吐受限，放弃 |
| TCC | 最终一致 | 中 | **采用**（库存预占） |
| 本地消息表 | 最终一致 | 低 | **采用**（支付回调） |

## 6. 评审清单

- [x] 库存预占超时自动释放
- [x] 支付回调幂等键设计
- [ ] 压测报告（大促 3 倍峰值）
- [ ] 灰度与回滚预案

> [!WARNING]
> 预占库存的 TTL 必须小于支付超时时间，否则存在“已支付但库存已释放”的窗口。

吞吐估算：$QPS_{peak} = \dfrac{N_{orders}}{T_{window}} \times k$，其中 $k$ 为突发系数。
