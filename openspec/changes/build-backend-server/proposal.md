# Proposal

## Why

「两钱（LIANGQIAN）」一期纯本地优先 Flutter 客户端已完成归档并预留了完整的同步与认证契约接缝，但云端账号体系、多端离线同步网关、图片秒传存储及多人共享账本协作尚无后端支撑。本变更在 `server/` 独立落地轻量低配单机友好（2h2g，容器内存 512m/256m）的云端后端服务与生产部署编排，并通过 PostgreSQL 17 全链路集成测试锁死接口与同步契约，为后续二期 B 阶段 Flutter 客户端云同步联调奠定稳定基线。

## What Changes

- **后端工程基线与持久化层（`server/`）**：
  - 基于 Maven + JDK 25 + Spring Boot 4.2.1 + MyBatis-Flex + PostgreSQL 17 + Flyway + Caffeine（无 Redis）+ Sa-Token 无状态 JWT + Lombok + SpringDoc OpenAPI（Swagger UI）构建经典分层单体服务（`api`、`service`+`impl`、`mapper`、`pojo/{entity,enums,req,resp}`、`storage`、`config`、`exception`、`utils`）。
  - 通过 Flyway `V1__init_schema.sql` 落地 14 张核心服务端表、索引及 `CHECK` 约束；对齐一期纯邮箱认证契约（`users.email` 必填并支持注销后释放复用、`users.password_hash` 允许为空以支持仅验证码登录）。
  - 建立统一响应信封 `ApiResponse<T>`、全局异常处理、Jakarta Bean Validation 注解校验 + `InputSanitizer` Unicode 码点清洗基线（与 `app/lib/utils/input_limits.dart` 硬上限强一致）、规范 Javadoc 与关键步骤中文注释、分级脱敏日志及 `dev`/`prod` 多环境配置。
- **纯邮箱账号认证、安全与用户资料（RESTful）**：
  - 提供发送 6 位邮箱验证码（Caffeine 5 分钟 TTL、冷却、5 次试错、单次消费；`dev`/`test` 走 `StubEmailSender`，`prod` 走 SMTP）、邮箱注册、验证码登录、密码登录、重置密码、登录态改密、退出当前端/其他设备（`token_version` 自增 + Caffeine 热缓存失效旧 JWT）、当前用户资料读写及永久注销账号（共享账本 `owner` 校验 + `已注销用户#XXXX` 脱敏 + 邮箱释放）。
- **统一同步网关与 WebSocket 唤醒信号**：
  - 落地 `POST /api/v1/sync/push`（按 `(user_id, client_op_id)` 幂等、账本级权限校验与 `BOOK_ACCESS_REVOKED` 局部隔离、批内依赖拓扑落库、全实体 LWW 与时钟偏移钳制、`budgets` 按 `(account_book_id, budget_scope_key)` 合并、`IMPORT_BATCH_ROLLBACK` 原子撤销）与 `GET /api/v1/sync/pull`（按账本 `seq` 增量拉取、低于 `min_available_seq` 自动降级 `SNAPSHOT` 并附带成员投影）。
  - 落地 `WS /ws/v1/sync` 极简唤醒通道（JWT 握手鉴权，仅广播 `{accountBookId, latestSeq}`）及过期事件/幂等记录定时清理任务。
- **统一媒体存储抽象与鉴权下载**：
  - 抽象 `ObjectStorage` 接口并落地 `LocalFileStorage`（防路径穿越、原子落盘），提供基于 `sha256` 的秒传复用绑定客户端 `assetId`、媒体上传（MIME/大小/`sha256` 校验）及按成员权限的流式鉴权下载（支持 `ETag`/`304`）。
- **多人共享账本成员权限与邀请流转**：
  - 落地 `owner`/`admin`/`member` 权限矩阵（`member` 可协作读写账本业务实体，成员管理/邀请/删账本限 `admin`/`owner`）、成员列表与历史离场追溯、角色/昵称更新、移出/主动退出/所有者转移及高熵邀请凭证的创建、预览、接受与撤销。
- **容器化生产部署编排（`deploy/`）**：
  - 在 `deploy/` 统一新增 `Dockerfile`（多阶段构建 + 轻量 JRE 25 + 非 root 用户）、`docker-compose.yml`（仅 `server` 512m + `postgres` 256m 双容器与本地媒体卷）、`.env.example` 及可选反向代理模板 `nginx.conf.example`（HTTPS 与 `/ws/v1/sync` 转发）。
- **明确排除项（留待 Change 2B）**：
  - 本变更不修改 `app/` 下 Flutter 客户端代码与一期 7 份客户端主规格，不引入 Redis、服务端统计聚合接口或资产账户余额模型。

## Capabilities

### New Capabilities
- `email-auth-and-account`: 纯邮箱账号注册/登录、Caffeine 验证码风控、无状态 JWT + `token_version` 令牌版本控制、密码重置与修改、账号注销脱敏与用户资料管理。
- `unified-sync-gateway`: 14 表后端持久化基线、批量幂等推送（LWW、时钟钳制、预算业务键合并、批次撤销、账本级权限隔离）、按账本 `seq` 增量与低水位 Snapshot 降级拉取、极简 WebSocket 唤醒及事件水位清理。
- `media-object-storage`: `ObjectStorage` 存储抽象与 `LocalFileStorage` 安全落盘、基于 `sha256` 的秒传去重（保留客户端 UUIDv7 `assetId`）、媒体上传校验与成员权限流式鉴权下载。
- `shared-book-collaboration`: 多人共享账本 `owner`/`admin`/`member` 权限守卫、成员列表与历史追溯、角色与称呼管理、移出/退出/所有者转移及高熵邀请凭证全生命周期流转。

### Modified Capabilities
<!-- 本变更为纯后端新建服务与部署编排，不改变一期 7 份 Flutter 客户端规格的既有行为需求 -->

## Impact

- **新增代码与配置**：`server/` 全套 Maven + Spring Boot 4.2.1 后端源码、Flyway SQL 迁移脚本与单元/集成测试；`deploy/Dockerfile`、`deploy/docker-compose.yml`、`deploy/.env.example`、`deploy/nginx.conf.example`。
- **接口契约**：对外提供遵循 4 动词 RESTful 风格（`GET`/`POST`/`PUT`/`DELETE`，不使用 `PATCH`）的 `/api/v1/**` 接口与 `/ws/v1/sync` WebSocket 端点，并自动生成 OpenAPI 3 / Swagger 文档（仅 `dev` 环境开启）。
- **运行与运维依赖**：Java 25（LTS）、PostgreSQL 17、宿主机本地媒体目录卷；零 Redis 依赖；面向 2h2g 单机自托管提供明确容器内存护栏与低配压测验证。
- **后续演进衔接**：完成后直接进入 Change 2B（`integrate-flutter-cloud-sync`），对接 `app/lib/data/sync/sync_contracts.dart` 预留的 `AuthGateway` 与 `SyncEngine` 接缝，并同步更新 `openspec/config.yaml` 及架构文档中 `users` 表的纯邮箱字段微调说明。
