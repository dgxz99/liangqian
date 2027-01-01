# Design

## Context

参见 [proposal.md](proposal.md) 的背景说明。本项目二期后端（`server/`）需在不引入 Redis、不提供服务端统计聚合接口的前提下，以单机低配容器护栏（Spring Boot `mem_limit: 512m`，PostgreSQL 17 `mem_limit: 256m`）稳定支撑多端离线同步、纯邮箱无状态认证、图片秒传去重及多人共享账本协作。

一期 Flutter 客户端已归档并在 `app/lib/data/sync/sync_contracts.dart`、`app/lib/data/database/app_database.dart`、`app/lib/utils/input_limits.dart` 固化了本地 11 表模型、输入硬上限与认证/同步接缝。本设计面向 Change 2A（`build-backend-server`），锁死服务端架构、数据模型微调、RESTful 协议与集成测试方案，为后续 Change 2B（`integrate-flutter-cloud-sync`）提供零歧义契约。

## Goals / Non-Goals

**Goals:**
- 以 Maven + JDK 25 + Spring Boot `4.2.1` + MyBatis-Flex + PostgreSQL 17 + Flyway + Caffeine + Sa-Token JWT + Lombok + SpringDoc OpenAPI（Swagger）落地简洁可扩展的经典分层单体服务。
- 严格落地 14 张核心服务端表、全量 UUIDv7、整数分金额、全实体 LWW + 时钟钳制、预算业务键合并、批内拓扑排序及低水位 Snapshot 降级。
- 对外提供统一响应信封 `ApiResponse<T>` 与经典 4 动词 RESTful API（`GET`/`POST`/`PUT`/`DELETE`，无 `PATCH`），并维持 `POST /api/v1/sync/push`、`GET /api/v1/sync/pull`、`WS /ws/v1/sync` 既定同步端点。
- 落地 `ObjectStorage` 接口与 `LocalFileStorage` 本地安全存储、可插拔 `EmailSender`（`dev`/`test` Stub + `prod` SMTP）及 `deploy/` 统一容器编排。
- 确保全部核心逻辑具备规范 Javadoc、关键步骤中文注释、脱敏分级日志，并通过单元测试 + PostgreSQL 17 集成测试与低配容器内存实测。

**Non-Goals:**
- 不修改 `app/` 下 Flutter 客户端代码与一期 7 份客户端规格（归入 Change 2B）。
- 不引入 Redis、消息队列、微服务拆分或服务端统计聚合/报表接口。
- 不实现 S3/RustFS 具体驱动（仅定义 `ObjectStorage` 接口与 `LocalFileStorage` 默认实现）。
- 不强制在 `deploy/docker-compose.yml` 中捆绑 Nginx 容器（仅提供 `deploy/nginx.conf.example` 参考配置）。

## Decisions

### 1. 构建与依赖栈：Maven + JDK 25 + Spring Boot 4.2.1 + MyBatis-Flex

- **决策**：采用 Maven（配套 `mvnw`）+ JDK 25（LTS）+ Spring Boot `4.2.1` + `mybatis-flex-spring-boot4-starter`（`1.11.6+`）+ `sa-token-spring-boot4-starter`（`1.46.0+`）+ `sa-token-jwt` + `lombok`（`1.18.48+`）+ `springdoc-openapi-starter-webmvc-ui`（`3.1.1+`）+ `caffeine` + `flyway-core` & `flyway-database-postgresql`。
- **理由**：
  - Spring Boot 4.2.x 原生支持 JDK 25 LTS 且本机工具链直接就绪；Maven 无需额外安装构建工具。
  - 相比 Hibernate/JPA，MyBatis-Flex 极轻量、无实体代理与一级缓存膨胀，契合 `512m` 内存护栏；日常查询使用 `BaseMapper` + `QueryWrapper`，而 LWW 原子 Upsert 与游标递增直接在 Mapper/XML 编写 PostgreSQL 原生 SQL（`ON CONFLICT ... DO UPDATE ... WHERE`、`UPDATE ... RETURNING`），兼顾开发效率与并发精确性。
  - `maven-compiler-plugin` 显式配置 `annotationProcessorPaths`（`lombok` 优先），避免 JDK 25 下注解处理器冲突。
- **备选方案**：Spring Data JDBC（手写批量与动态查询略繁琐）、MyBatis-Plus（功能重叠但内存与插件体系略重）。

### 2. 包结构：经典扁平分层，避免过度切分

- **决策**：`com.liangqian.server` 下采用经典分层目录，不按业务域拆顶层子包：
  ```text
  com.liangqian.server/
  ├── LiangqianServerApplication.java
  ├── api/           # AuthController, UserController, SyncController, MediaController,
  │                  # BookMemberController, BookInviteController, ws/SyncWakeupWebSocketHandler
  ├── service/       # AuthService, UserService, SyncService, MediaService, BookCollaborationService, EmailSender
  │   └── impl/      # 对应实现类（含 StubEmailSender / SmtpEmailSender）
  ├── mapper/        # MyBatis-Flex Mapper 接口（复杂 PG LWW SQL 放 resources/mapper/*.xml）
  ├── pojo/
  │   ├── entity/    # 14 张表数据库实体
  │   ├── enums/     # ErrorCode, TransactionType, BookType, BookMemberRole, BookMemberStatus, SyncOpType 等
  │   ├── req/       # 接口请求体（带 Bean Validation 注解）
  │   └── resp/      # ApiResponse<T> 统一信封 + 响应 VO
  ├── storage/       # ObjectStorage 接口 + LocalFileStorage
  ├── config/        # Sa-Token/JWT, Caffeine, WebSocket, OpenAPI, MyBatis-Flex, WebMvc, Clock 配置
  ├── exception/     # BizException, GlobalExceptionHandler
  └── utils/         # UuidV7Utils, InputSanitizer, PasswordUtils, SecurityUtils
  ```
- **理由**：当前项目 6 个 Controller、5~6 个 Service，扁平分层查找直观、文件不碎片化；后续模块膨胀时只需在 `req`/`resp` 或 `service` 内自然增加二级目录即可平滑扩展。

### 3. 数据模型基线微调：对齐一期纯邮箱认证契约

- **决策**：`V1__init_schema.sql` 完整建立架构文档定义的 14 张表，同时针对一期已落地的纯邮箱认证模型做以下精确收口：
  1. `users.email` 设为 `VARCHAR(254) NOT NULL`（小写归一化存储），使用部分唯一索引 `CREATE UNIQUE INDEX uk_users_email_active ON users (email) WHERE status = 'active'`；注销账号时将 `status = 'cancelled'`、`nickname = '已注销用户#' || shortCode`，并把 `email` 改写为脱敏占位 `cancelled_<id>@deleted.local`，确保原邮箱可重新注册全新账号且不破坏历史 `user_id` 外键引用。
  2. `users.password_hash` 改为 **`NULL` 允许**（支持仅验证码首次登录建号，`hasPassword = (password_hash != null)`）。
  3. `users.username` 改为 **`NULL` 允许**（移除 `NOT NULL UNIQUE` 约束，避免与纯邮箱注册流程冲突，同时保留列位便于未来按需扩展）。
  4. `account_books.name`、`categories.name`、`payment_methods.name` 严格不建唯一索引；`bills.amount_cents` 与 `budgets.amount_cents` 建 `CHECK (amount_cents > 0 AND amount_cents <= 99999999999)` 约束。
  5. 同步基础设施表 `account_book_event_cursor`、`account_book_events`（`UNIQUE (account_book_id, seq)`）与 `sync_client_operations`（`PK (user_id, client_op_id)`）按账本隔离，支持行级锁递增游标。

### 4. 参数校验策略：Jakarta Bean Validation 为主 + `InputSanitizer` 码点补位

- **决策**：
  - 引入 `spring-boot-starter-validation`，请求 POJO 使用标准注解 `@NotNull`、`@NotBlank`、`@Email`、`@Pattern`、`@Min`、`@Max`、`@Size`、`@Valid`。
  - 统一由 `InputSanitizer` 工具类在 Service 落库前镜像 `app/lib/utils/input_limits.dart` 的清洗与 **Unicode 码点（`codePointCount`）** 硬上限校验（单行去 `\r\n\t` 与控制字符、多行归一化 `\n` 去非换行控制字符、密码严禁 `trim()` 原样正则校验）。
  - 跨字段业务条件（如确认密码一致、改密验证方式二选一、同步操作项内部 payload 结构）在 Service 中显式判断并抛出 `BizException`，由 `GlobalExceptionHandler` 映射为统一 `ApiResponse` 错误体。

### 5. 统一同步网关（LWW、拓扑序、幂等、预算合并与唤醒）

- **决策**：
  - **幂等键**：按 `(user_id, client_op_id)` 查 `sync_client_operations`，命中直接返回 `DUPLICATE_ACCEPTED`（不写事件、不增 `seq`）。
  - **账本分桶与权限隔离**：将一批操作（上限 200 条）按 `accountBookId` 分桶，每个账本独立事务提交。若用户不是目标账本的 `active` 成员（新创建且 `owner_user_id == currentUser` 的 `account_book` 除外），该账本内全部操作返回 `BOOK_ACCESS_REVOKED`，同批其他合法账本正常提交。
  - **批内拓扑排序**：单账本事务内按 `account_book (1) -> category / payment_method / import_batch (2) -> bill / budget (3) -> bill_attachment (4)` 排序后落库，兼容客户端 `sync_outbox` 可能出现的子实体先于父实体入队情况。
  - **时钟偏移钳制**：`effectiveUpdatedAt = min(clientUpdatedAt, serverNow + 5min)`（超过 `+5min` 则钳制为 `serverNow` 并记录 `WARN` 日志）；业务发生时间 `bills.occurred_at` 原样保留不钳制。
  - **原子 LWW SQL**：
    - 常规实体：`INSERT INTO ... ON CONFLICT (id) DO UPDATE SET ... WHERE target.updated_at <= EXCLUDED.updated_at`（同毫秒后到胜出，老时间戳忽略，保留较新 `deleted_at` 墓碑防止误复活）。
    - `budgets`：`INSERT INTO budgets ... ON CONFLICT (account_book_id, budget_scope_key) DO UPDATE SET ... WHERE budgets.updated_at <= EXCLUDED.updated_at`，确保双端同月离线新建预算以单一记录收敛，并将胜出行的完整快照写入事件流。
    - `IMPORT_BATCH_ROLLBACK`：在同一事务内对 `bills WHERE account_book_id = ? AND import_batch_id = ? AND deleted_at IS NULL` 统一写 `deleted_at` / `updated_at`，更新 `import_batches.rolled_back_at`，并追加单条 `IMPORT_BATCH_ROLLBACK` 事件。
  - **游标锁与 WS 唤醒**：通过 `SELECT ... FOR UPDATE` 或原子 `UPDATE account_book_event_cursor SET next_seq = next_seq + :count RETURNING next_seq` 分配严格连续的账本 `seq`；事务提交后通过 Spring `TransactionSynchronizationManager.registerSynchronization(afterCommit)` 触发 `SyncWakeupWebSocketHandler` 向同账本其他在线活跃成员广播 `{type: "SYNC_WAKEUP", accountBookId, latestSeq}`。
  - **Pull 与 Snapshot 降级**：`GET /api/v1/sync/pull` 接收客户端各账本 `cursors`（查询参数或默认拉取当前用户全部有效账本）。当 `clientSeq == 0` 或 `clientSeq < min_available_seq` 时返回 `mode = SNAPSHOT`（含 7 类同步表全量有效/必要墓碑记录、关联 `media_assets` 元数据、`members` 成员投影及 `latestSeq`）；否则按页（默认 500 条）返回 `mode = DELTA` 事件与 `hasMore`。
  - **定时清理**：每日低峰 `@Scheduled` 任务清理超过 14 天的 `sync_client_operations` 与超过 30 天的 `account_book_events`（单账本至少保留最近 1000 条），同步推进 `min_available_seq`。

### 6. 无 Redis 认证与安全缓存（Sa-Token JWT + Caffeine）

- **决策**：
  - Sa-Token 使用 `StpLogicJwtForStateless`，签发携带 `uid`、`tv`（`tokenVersion`）的签名 JWT。
  - 全局鉴权拦截器（覆盖 REST 与 WS 握手）先验 JWT 签名与过期，再通过 Caffeine 热缓存（TTL 60s，最大容量 10,000）读取 `(status, tokenVersion)`（未命中回源 PG `users` 表）；仅当 `status == 'active'` 且 `jwt.tv == current.tokenVersion` 时放行，否则返回 HTTP `401`。
  - 改密、重置密码、退出其他设备、注销账号在数据库更新 `token_version + 1` 后**同步主动驱逐（invalidate）Caffeine 对应 key**，确保毫秒级生效。
  - 邮箱验证码使用独立 Caffeine 缓存（5 分钟过期、60 秒发送冷却、单码最多 5 次失败试错、校验成功即 `invalidate` 单次消费）。

### 7. RESTful API 规范与统一响应信封

- **决策**：
  - 严格使用经典 4 动词（`GET`/`POST`/`PUT`/`DELETE`），全站不使用 `PATCH`。
  - 除 `GET /api/v1/media/{assetId}`（流式二进制 + `ETag`/`304`）和 `WS /ws/v1/sync` 外，所有接口返回统一信封 `ApiResponse<T>`：`{ code, message, data, timestamp }`（成功 `code = "OK"`，业务异常返回语义错误码如 `VALIDATION_ERROR`、`UNAUTHORIZED`、`FORBIDDEN`、`EMAIL_CODE_INVALID`、`BOOK_ACCESS_REVOKED`、`OWNER_TRANSFER_REQUIRED` 等）。

### 8. 媒体对象存储与 `deploy/` 容器化编排

- **决策**：
  - `ObjectStorage` 接口定义 `put(key, inputStream, size)`、`get(key)`、`exists(key)`、`delete(key)`；`LocalFileStorage` 使用 `Path.normalize()` 强校验目标路径必须位于配置的 `rootDir` 内，先写 `.tmp` 临时文件再 `Files.move(..., ATOMIC_MOVE, REPLACE_EXISTING)` 落盘。
  - `POST /api/v1/media/instant-uploads` 与 `POST /api/v1/media` 均接受客户端 UUIDv7 `assetId`，服务端按 `sha256` 查找已有物理文件复用 `storage_key`（不改写客户端 `assetId`）。
  - 所有部署文件统一集中至 `deploy/`：`deploy/Dockerfile`（构建上下文指向上级或 `../server`，多阶段构建 `maven` + `eclipse-temurin:25-jre-alpine`，非 root 用户运行，内建 JVM 参数 `-Xms128m -Xmx256m -XX:MaxMetaspaceSize=128m`）、`deploy/docker-compose.yml`（`server` `mem_limit: 512m` + `postgres:17-alpine` `mem_limit: 256m` + 本地媒体卷 + 健康检查）、`deploy/.env.example`、`deploy/nginx.conf.example`。

### 9. 注释、日志与多环境配置规范

- **决策**：
  - 公共类、接口、Controller 方法、Service 方法、工具类与核心 POJO 均编写清晰 Javadoc；核心算法（LWW、时钟钳制、幂等与拓扑排序、令牌版本校验、注销脱敏、路径防穿越）配中文步骤注释。
  - SLF4J 结构化分级日志：`INFO` 记录认证/同步批/共享成员关键事件，`WARN` 记录限流/越权/时钟钳制/降级快照，`ERROR` 记录系统异常；严格禁止打印密码原文、JWT、生产环境验证码与 SMTP 凭据。
  - `application.yml`（公共基线）+ `application-dev.yml`（默认本地开发，连 `deploy/docker-compose.dev.yml` 的 PG17、开启 Swagger UI `/swagger-ui.html`、打印调试 SQL、启用 `StubEmailSender` 输出验证码到日志）+ `application-prod.yml`（关闭 Swagger UI、全量环境变量注入、真实 SMTP 发信）。

## Risks / Trade-offs

- **[单实例进程内 Caffeine 限制]** → 验证码与 WS 连接状态存在进程内存中，当前面向 2h2g 单机自托管完全最优；未来若横向扩容多实例，只需替换 `EmailCodeStore` / `TokenVersionCache` / WS 广播实现为 Redis Pub/Sub，业务 Service 层零改动。
- **[JDK 25 + MyBatis-Flex + Lombok 注解处理兼容性]** → 在 M0 骨架阶段第一时间跑通 `mvn test` 与实体编译验证，显式声明 `maven-compiler-plugin` 的 `annotationProcessorPaths` 并优先使用简洁实体与显式 SQL，避免过度依赖复杂 APT 代码生成。
- **[批量导入推送内存峰值]** → 限制单次 `POST /api/v1/sync/push` 操作数上限（200 条）并在 M4 集成阶段直接用 `deploy/docker-compose.yml` 在 `512m / 256m` 内存限制下压测 2,000 条账单分批推送，确保无 OOM。
- **[客户端一期 `sync_outbox` 部分载荷缺口]** → 服务端 `push` 要求标准完整载荷与 `clientUpdatedAt`，并在批内做外键拓扑排序；Change 2B 对接客户端时由 `CloudSyncEngine` 从本地 Drift 读取完整行快照后再推送，双向兜底零冲突。

## Migration Plan

1. **开发与验证**：本地启动 `docker compose -f deploy/docker-compose.dev.yml up -d --wait`，以 `dev` Profile 跑通 Flyway 自动建表、Swagger 文档及全套单元/集成测试。
2. **首次生产部署**：复制 `deploy/.env.example` 为 `deploy/.env` 并配置 `JWT_SECRET`、数据库密码与 SMTP 凭据；执行 `docker compose -f deploy/docker-compose.yml up -d --build`，Flyway 自动完成 14 表初始化；如需公网 HTTPS/WSS，参考 `deploy/nginx.conf.example` 配置宿主机反代。
3. **回滚策略**：本变更为全新后端服务，无存量线上库迁移风险；若容器升级异常，直接回退镜像标签并保留宿主机 PostgreSQL 数据卷与媒体目录卷。
