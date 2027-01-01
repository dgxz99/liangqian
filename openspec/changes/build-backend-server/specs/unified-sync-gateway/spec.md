# unified-sync-gateway Specification

## Purpose

定义两钱后端 14 张核心表的持久化约束、统一批量同步推送（幂等、全实体 LWW、时钟钳制、预算唯一键合并、批次撤销与账本级权限隔离）、按账本事件水位增量/快照拉取、极简 WebSocket 唤醒信号以及过期事件清理的外部行为规范。

## ADDED Requirements

### Requirement: 同步实体全局主键、金额精度与无名称硬唯一约束
The backend persistence layer SHALL enforce UUIDv7 primary keys, positive 64-bit integer cents (`1 <= amount_cents <= 99_999_999_999`), soft-deletion tombstones (`deleted_at`), Unicode code-point text limits with control-character sanitization, and MUST NOT place unique indexes on user-editable names (`account_books.name`, `categories.name`, `payment_methods.name`).

#### Scenario: 离线同名分类与账本同步不触发唯一约束冲突
- **WHEN** 两台设备离线在同一账本下创建不同 `id` 但同名的分类或支付方式，或推送与云端重名的本地账本
- **THEN** 服务端正常接收并持久化独立记录，不因名称重复拒绝整批推送

#### Scenario: 非法金额或超长文本推送被拒绝
- **WHEN** 同步推送包含 `amount_cents <= 0`、超过 `99_999_999_999` 或超过字段码点硬上限（如 `bills.remark > 512`）的操作项
- **THEN** 服务端拒绝该非法操作并返回明确的校验错误码

### Requirement: 批量幂等推送、批内依赖拓扑与账本级权限隔离
The backend service SHALL expose `POST /api/v1/sync/push` accepting batched operations (`clientOpId`, `accountBookId`, `entityType`, `entityId`, `opType`, `clientUpdatedAt`, `payload`). Duplicate `(user_id, client_op_id)` submissions MUST be idempotent; operations within a book batch MUST apply in FK dependency order; unauthorized books MUST return `BOOK_ACCESS_REVOKED` without blocking other valid books in the same batch.

#### Scenario: 弱网重试相同 clientOpId 幂等成功
- **WHEN** 客户端因超时重发同一批已落库的 `clientOpId` 操作
- **THEN** 服务端直接返回已接受的幂等结果，不重复写入 `account_book_events` 且不重复递增账本 `seq`

#### Scenario: 同批乱序外键与新账本首次认领一次成功
- **WHEN** 单批推送同时包含新账本、分类、导入批次、账单及附件关联，且输入顺序中 `bill_attachment` 早于 `bill` 或 `bill` 早于 `import_batch`
- **THEN** 服务端按依赖拓扑序（`account_book -> category/payment_method/import_batch -> bill/budget -> bill_attachment`）落库，并为新账本自动创建 `owner` 成员与游标

#### Scenario: 被移出共享账本不阻塞个人账本同步
- **WHEN** 已被移出共享账本 B 的用户在同一批 `POST /api/v1/sync/push` 中同时推送共享账本 B 与个人账本 A 的离线变更
- **THEN** 账本 B 的操作项返回 `BOOK_ACCESS_REVOKED`，账本 A 的操作项正常落库并推进账本 A 的事件水位

### Requirement: 全实体 LWW、时钟偏移钳制、预算唯一键合并与导入批次原子撤销
The backend sync processor SHALL resolve concurrent writes via Last-Write-Wins on `updated_at` (with `deleted_at` tombstones), clamping `clientUpdatedAt` more than 5 minutes ahead of server UTC time to server UTC time. `budgets` MUST upsert atomically on `(account_book_id, budget_scope_key)`, and `IMPORT_BATCH_ROLLBACK` MUST atomically soft-delete the batch's bills and stamp `rolled_back_at`.

#### Scenario: 过期写入被 LWW 忽略且超前时钟被钳制
- **WHEN** 设备 A 推送旧时间戳更新，或设备 B 系统时钟快出 1 年推送新更新
- **THEN** 设备 A 的旧写入不覆盖云端较新版本或删除墓碑；设备 B 的 `updated_at` 被钳制为服务端当前 UTC 时间后再参与 LWW，且业务字段 `occurred_at` 保持原值

#### Scenario: 双端离线同月新建预算按业务键 LWW 收敛
- **WHEN** 两台设备离线分别用不同 UUIDv7 为同一账本的 `2026-12` 创建预算并先后推送
- **THEN** 服务端按 `(account_book_id, '2026-12')` 执行 LWW 合并，仅保留一条生效预算并在事件流中下发胜出结果

#### Scenario: 导入批次一键整批原子撤销
- **WHEN** 客户端推送针对某导入批次的 `IMPORT_BATCH_ROLLBACK` 操作
- **THEN** 服务端在同一事务内将该批次下未删除账单写入 `deleted_at`、设置 `import_batches.rolled_back_at`，并追加单条 `IMPORT_BATCH_ROLLBACK` 同步事件

### Requirement: 按账本事件水位增量拉取与低水位 Snapshot 自动降级
The backend service SHALL expose `GET /api/v1/sync/pull` returning per-book sync payloads for active memberships. When `lastSyncedSeq > 0` and `lastSyncedSeq >= min_available_seq`, it SHALL return ordered `DELTA` events (`seq > lastSyncedSeq`), `latestSeq`, and `hasMore`. When `lastSyncedSeq == 0` or below `min_available_seq`, it MUST fall back to `SNAPSHOT` containing synced entities, referenced `media_assets` metadata, `latestSeq`, and `members` projection.

#### Scenario: 正常增量拉取与分页续拉
- **WHEN** 客户端携带有效 `lastSyncedSeq` 调用 `GET /api/v1/sync/pull`
- **THEN** 服务端返回 `mode = DELTA`、严格按 `seq` 升序排列的增量事件、分页标识 `hasMore` 与最新游标

#### Scenario: 首次登录或游标过旧自动降级全量快照
- **WHEN** 客户端首次同步（`lastSyncedSeq = 0`）或长期离线导致本地游标低于账本 `min_available_seq`
- **THEN** 服务端自动返回 `mode = SNAPSHOT`，包含该账本完整业务实体、关联媒体元数据、成员投影（含 `active` 与历史 `removed`）及当前 `latestSeq`

### Requirement: 极简 WebSocket 唤醒信号与过期同步数据清理
The backend service SHALL expose JWT-authenticated `WS /ws/v1/sync` to broadcast lightweight `{type, accountBookId, latestSeq}` wake-up frames (never entity payloads) to connected active members after sync commit. It SHALL also periodically prune aged `sync_client_operations` and `account_book_events` while advancing `min_available_seq`.

#### Scenario: 共享账本写入后触发极简唤醒通知
- **WHEN** 成员 A 通过 `POST /api/v1/sync/push` 提交共享账本变更并成功提交事务
- **THEN** 已连接 `WS /ws/v1/sync` 的同账本其他在线活跃成员收到 `{type, accountBookId, latestSeq}` 唤醒消息；离线成员联网后通过 HTTP Pull 获取一致数据

#### Scenario: 历史事件清理后水位推进安全降级
- **WHEN** 后台定时任务清理超过保留期的旧事件记录
- **THEN** 对应账本的 `min_available_seq` 同步推进至最早保留事件水位，低于该水位的客户端下次 Pull 自动获得 `SNAPSHOT`
