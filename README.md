<p align="center">
  <img src="assets/logo/logo-light.svg" width="96" height="96" alt="两钱 LIANGQIAN Logo" />
</p>

<h1 align="center">两钱 · 两钱记账 (LIANGQIAN)</h1>

<p align="center">
  <strong>两钱烟火，三餐四季。</strong><br/>
  一款无广告、Local-First、离线丝滑、支持多人共享与生活照片记录的跨平台轻量记账应用。
</p>

---

## 核心特性

- **本地优先（Local-First）**：客户端内置 Drift SQLite 作为唯一数据源，未登录即可完整记账与查看实时统计；登录后后台自动静默同步，断网或服务端不可用期间不阻塞交互、不强制登出。
- **全量 UUIDv7 + 全实体 LWW**：客户端离线即生成全局有序主键，通过统一批量同步网关（`POST /api/v1/sync/push` + `GET /api/v1/sync/pull`）与极简 WebSocket 唤醒信号实现多人共享实时刷新。
- **轻量简洁服务端**：Spring Boot 4（Java 21）+ PostgreSQL + Flyway + Caffeine 进程内缓存（无 Redis）+ 抽象 `ObjectStorage` 存储接口，便于单机自托管部署。
- **现代轻磨砂 UI（海盐青瓷）**：浅霜白玻璃美学 + 底部悬浮毛玻璃胶囊 3 项底栏（`明细 | + | 统计`）+ 右上角头像进「我的」，支持浅/深色自适应、4 套强调色主题以及美食/生活照与消费凭证图片记录。
- **第三方账单导入**：支持小米钱包、鲨鱼记账与通用 CSV 两阶段导入，具备分类/支付方式映射预览、重复指纹防重与按批次一键撤销。

## 项目结构

```text
liangqian/
├── app/            # Flutter Local-First 跨平台客户端
├── server/         # Spring Boot 4 + PostgreSQL 同步与协作后端
├── deploy/         # Docker Compose 部署配置
├── assets/logo/    # 品牌矢量 Logo（浅霜白玻璃底 / 深色自适应 / 透明标志）
├── docs/           # 架构、数据模型、UI 交互规范与架构图
└── openspec/       # OpenSpec 领域术语、架构决策与规格工作区
```

## 设计文档

- [架构与数据模型设计](docs/架构与数据模型设计.md)
- [UI 与交互设计规范](docs/UI与交互设计规范.md)
