# local-ledger-storage Specification

## Purpose

定义客户端本地优先（Local-First）持久化数据模型、主键与金额精度约定、软删除墓碑规则以及面向第二批云同步预留的本地基础设施表与边界契约。

## Requirements

### Requirement: 客户端本地主库冷启动零网络阻塞
The client application SHALL use its local embedded relational database as the single source of truth for all ledger reads and writes, and MUST allow complete offline startup, bookkeeping, budget tracking, search, and analytics without signing in or requiring network connectivity.

#### Scenario: 无网络首次冷启动
- **WHEN** 用户在完全断网且未登录状态下首次启动客户端
- **THEN** 应用立即初始化本地数据库与默认本地账本（`sync_scope = 'local_only'`），无阻塞进入明细首页且可直接记账与查看统计

#### Scenario: 本地写入即时生效
- **WHEN** 用户在离线状态下新增、编辑或删除任意账单、分类、支付方式或预算
- **THEN** 变更立即持久化到本地数据库，相关页面在本地响应式数据流驱动下即时更新，不等待任何网络请求

### Requirement: 全量 UUIDv7 主键与整数分金额约束
The client persistence layer SHALL generate time-ordered UUIDv7 identifiers locally for every core entity (`account_books`, `categories`, `payment_methods`, `bills`, `budgets`, `import_batches`, `media_assets`, `bill_attachments`) and MUST store all monetary amounts as positive 64-bit integer cents (`amount_cents`) and all timestamps as UTC epoch milliseconds.

#### Scenario: 离线生成全局主键
- **WHEN** 客户端离线创建新账本、分类、支付方式、账单、预算、导入批次或媒体附件记录
- **THEN** 每条记录的主键均为符合 RFC 9562 的 36 字符 UUIDv7 字符串，且按创建时间单调可排序

#### Scenario: 整数分精确金额存储
- **WHEN** 用户保存一笔金额为 `¥32.50` 的账单或设置 `¥4,000.00` 的预算
- **THEN** 本地存储的 `amount_cents` 分别为 `3250` 与 `400000`，金额为 `0` 或负数的写入必须被校验拒绝

### Requirement: 软删除墓碑与无名称硬唯一索引
The client persistence layer SHALL record logical deletions using a nullable `deleted_at` tombstone timestamp rather than physically deleting synced business entities, and MUST NOT enforce database-level unique constraints on user-editable name columns (`account_books.name`, `categories.name`, `payment_methods.name`).

#### Scenario: 软删除账单保留墓碑
- **WHEN** 用户删除一笔账单
- **THEN** 该账单记录保留在本地数据库中并写入 `deleted_at` 与更新后的 `updated_at`，常规列表与统计查询自动将其过滤

#### Scenario: 数据库层允许离线同名并由界面层防重
- **WHEN** 两份同名账本或分类记录因后续同步或导入需要同时存在于本地数据库
- **THEN** 数据库 Schema 不因名称唯一约束报错，同时界面手动新建表单向用户提示避免主动创建同名项

### Requirement: 第二批云同步基础设施表与接口边界预留
The client persistence layer SHALL provision the sync-ready local tables (`sync_outbox`, `sync_cursors`, `local_book_members`) and maintain repository and sync-engine abstraction boundaries so that second-batch cloud sync integration requires no schema rewrite of core ledger tables.

#### Scenario: 纯本地账本写入不触发远端网络请求
- **WHEN** 用户对 `sync_scope = 'local_only'` 的账本执行新增、修改或删除操作
- **THEN** 本地数据写入正常完成，应用不向远端发起任何登录、同步或 WebSocket 请求，且 `sync_outbox`、`sync_cursors`、`local_book_members` 表结构保持可用

#### Scenario: 预算按作用域键唯一收敛
- **WHEN** 客户端在同一账本下反复更新 `'DEFAULT'` 或特定 `'YYYY-MM'` 月份的预算
- **THEN** `budgets` 表按 `(account_book_id, budget_scope_key)` 唯一键执行更新合并，确保同一作用域仅存在一条有效预算记录
