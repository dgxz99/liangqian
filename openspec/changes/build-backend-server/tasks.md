# Tasks

## 1. 工程骨架、Flyway 14 表基线与公共设施（M0）

- [x] 1.1 初始化 `server/` Maven 工程骨架（`pom.xml` + `mvnw`，锁定 JDK 25、Spring Boot `4.2.1`、MyBatis-Flex `spring-boot4-starter`、Sa-Token `spring-boot4-starter` + JWT、Caffeine、Flyway、PostgreSQL 驱动、Jakarta Validation、Lombok `annotationProcessorPaths`、SpringDoc OpenAPI），创建 `application.yml`、`application-dev.yml`、`application-prod.yml` 与标准经典分层目录（`api`、`service/impl`、`mapper`、`pojo/{entity,enums,req,resp}`、`storage`、`config`、`exception`、`utils`），验证 `mvn test-compile` 编译通过
- [ ] 1.2 编写 Flyway 迁移脚本 `server/src/main/resources/db/migration/V1__init_schema.sql` 落地 14 张核心服务端表、复合索引、`CHECK (amount_cents > 0 AND amount_cents <= 99999999999)` 约束、`users` 纯邮箱部分唯一索引（`WHERE status = 'active'`）与可空 `password_hash`/`username`、以及 14 个 MyBatis-Flex 实体与枚举类（配完整 Javadoc），启动 `deploy/docker-compose.dev.yml` 后运行 Flyway 迁移与表约束集成测试验证建表与约束生效
- [ ] 1.3 实现统一响应信封 `ApiResponse<T>`、语义错误码枚举 `ErrorCode`、`BizException`、`GlobalExceptionHandler`（覆盖 Bean Validation 与业务/系统异常分级脱敏日志）、`UuidV7Utils`、`InputSanitizer`（镜像 `app/lib/utils/input_limits.dart` 的 Unicode 码点校验与清洗规则）、`OpenApiConfig` 与可控 `Clock` Bean，编写并跑通 `UuidV7Utils` 与 `InputSanitizer` 单元测试（含 Emoji 码点边界与控制字符清洗）

## 2. 纯邮箱账号认证、令牌版本安全与用户资料（M1）

- [ ] 2.1 实现 Caffeine 邮箱验证码缓存与风控组件（5 分钟 TTL、60 秒冷却、5 次试错作废、单次消费）、`EmailSender` 抽象及 `StubEmailSender`（`dev`/`test` 日志打印与测试捕获）/`SmtpEmailSender`（`prod` SMTP）实现，编写单元测试验证 TTL、冷却限频、5 次试错作废与单次消费行为
- [ ] 2.2 配置 Sa-Token 无状态 JWT（`StpLogicJwtForStateless`，签入 `uid` 与 `tv`）及基于 Caffeine 热缓存（主动驱逐）的全局鉴权与 `token_version` / `active` 状态拦截器，编写单元测试验证有效令牌放行、旧版本/已注销用户令牌立即返回 `401` 且重启后回源 DB 仍放行
- [ ] 2.3 实现 `AuthService` / `UserService` 与 `AuthController` / `UserController`（RESTful 4 动词：`POST /api/v1/auth/email-codes`、`POST /api/v1/auth/users`、`POST /api/v1/auth/sessions/email-code`、`POST /api/v1/auth/sessions/password`、`DELETE /api/v1/auth/sessions/current`、`DELETE /api/v1/auth/sessions/others`、`PUT /api/v1/auth/password`、`GET/PUT /api/v1/users/me`、`PUT /api/v1/users/me/password`、`DELETE /api/v1/users/me`），补齐 Javadoc、关键安全步骤中文注释与脱敏日志，编写并跑通 PG17 集成测试覆盖注册、无密码态验证码登录、未设密拒密码登录、改密/他端下线令旧 JWT 失效、用户资料码点校验、共享账本 `owner` 注销拦截、以及注销后 `已注销用户#XXXX` 脱敏与邮箱释放重注册

## 3. 统一同步网关、LWW 合并与 WebSocket 唤醒（M2）

- [ ] 3.1 实现核心 7 类同步实体的 MyBatis-Flex Mapper 与 PostgreSQL 原生 LWW Upsert / 游标原子递增 SQL（含 `budgets` 按 `(account_book_id, budget_scope_key)` LWW 合并、软删除墓碑防复活、名称无硬唯一约束、`account_book_event_cursor` 严格单调 `next_seq`），编写单元测试与 PG17 Mapper 测试验证并发 LWW 与时钟偏移钳制（超过 `+5min` 钳制至服务端 UTC 且不篡改 `occurred_at`）
- [ ] 3.2 实现 `SyncService` 与 `SyncController` 的 `POST /api/v1/sync/push`：按 `(user_id, client_op_id)` 幂等去重、按 `accountBookId` 分桶独立事务、无权账本返回 `BOOK_ACCESS_REVOKED` 不阻塞同批其他账本、批内按依赖拓扑排序落库（`account_book -> category/payment_method/import_batch -> bill/budget -> bill_attachment`）、新账本自动创建 `owner` 成员与游标、以及 `IMPORT_BATCH_ROLLBACK` 原子软删关联账单与回写 `rolled_back_at`，编写 PG17 集成测试验证上述全部场景
- [ ] 3.3 实现 `GET /api/v1/sync/pull`（支持增量 `DELTA` 分页续拉、首次 `seq = 0` 或游标 `< min_available_seq` 自动降级 `SNAPSHOT` 并返回全量实体 + 关联 `media_assets` 元数据 + 含离场历史的 `members` 投影）及 `@Scheduled` 过期事件/幂等记录清理与 `min_available_seq` 推进任务，编写 PG17 集成测试验证增量续拉、低水位自动 Snapshot 降级与定时清理水位推进
- [ ] 3.4 实现 `WS /ws/v1/sync`（`SyncWakeupWebSocketHandler` + JWT 握手鉴权 + 内存连接管理）并在 `push` 事务 `afterCommit` 后向同账本其他在线活跃成员广播仅含 `{type, accountBookId, latestSeq}` 的极简唤醒消息，编写 WebSocket 集成测试验证非法令牌拒连与提交后在线成员收到唤醒帧

## 4. 媒体对象存储抽象与鉴权下载（M3）

- [ ] 4.1 实现 `ObjectStorage` 接口与 `LocalFileStorage` 本地安全存储（`Path.normalize()` 防路径穿越校验、临时文件原子移动落盘、按 `usage/YYYY-MM/<sha256>.<ext>` 分片），编写单元测试验证写入、读取、删除、存在判断与 `..`/绝对路径穿越拒绝
- [ ] 4.2 实现 `MediaService` 与 `MediaController`（`POST /api/v1/media/instant-uploads`、`POST /api/v1/media`、`GET /api/v1/media/{assetId}`）：校验账本活跃成员权限、MIME 白名单与大小上限、实测流 `sha256` 校验、按 `sha256` 复用物理存储并保留客户端 UUIDv7 `assetId`、流式鉴权下载与 `ETag` / `304 Not Modified` 协商，编写 PG17 集成测试覆盖真实上传、同哈希秒传、篡改哈希拒收、非成员 `403` 越权拦截及 `304` 命中

## 5. 多人共享账本成员权限与邀请流转（M4）

- [ ] 5.1 实现统一账本成员权限守卫与 `BookCollaborationService` + `BookMemberController`（`GET /api/v1/books/{bookId}/members`、`PUT /api/v1/books/{bookId}/members/{userId}`、`DELETE /api/v1/books/{bookId}/members/{userId}`、`DELETE /api/v1/books/{bookId}/members/me`、`PUT /api/v1/books/{bookId}/owner`），严格执行 `owner`/`admin`/`member` 权限矩阵（`member` 可协作记账读写业务实体，管理/删账本限 `admin`/`owner`），并将成员变更与同步网关权限守卫打通，编写 PG17 集成测试验证权限越权 `403`、移出保留历史归属、自定义 `memberNickname` 及所有者原子转移
- [ ] 5.2 实现 `BookInviteController`（`POST/GET /api/v1/books/{bookId}/invites`、`DELETE /api/v1/books/{bookId}/invites/{inviteId}`、`GET /api/v1/invites/{token}`、`POST /api/v1/invites/{token}/acceptance`）的高熵随机邀请凭证、TTL 自动过期、接受后原子升级账本 `type = 'shared'` 与恢复/激活成员记录及唤醒通知，编写 PG17 集成测试覆盖正常预览接受、曾移出成员重入、过期/撤销/已消费邀请拒绝

## 6. 容器化生产部署编排、文档基线同步与整体验收（M5）

- [ ] 6.1 在 `deploy/` 统一编写 `deploy/Dockerfile`（多阶段 Maven + `eclipse-temurin:25-jre-alpine` 非 root 用户镜像，内置 `-Xms128m -Xmx256m -XX:MaxMetaspaceSize=128m`）、`deploy/docker-compose.yml`（`server` `mem_limit: 512m` + `postgres:17-alpine` `mem_limit: 256m` + 本地媒体卷 + 健康检查）、`deploy/.env.example` 与可选参考配置 `deploy/nginx.conf.example`（含 HTTPS 与 `/ws/v1/sync` 转发），执行 `docker compose -f deploy/docker-compose.yml build` 验证镜像构建成功
- [ ] 6.2 同步更新 `openspec/config.yaml`（Java 版本更新为 Java 25）与 `docs/架构与数据模型设计.md`（补充 `users` 表纯邮箱字段微调说明），并运行 `mvn test` 确认全部单元与 PG17 集成测试通过、验证 `dev` 模式 `/swagger-ui.html` 可访问、以及在 `deploy/docker-compose.yml` 内存限制（`512m / 256m`）下实测健康启动与 2,000 条导入账单分批推送无 OOM

## Workflow follow-up

- 实现并验收完成后运行代码审查（`code-review`）修复发现的问题，随后通过 `openspec-archive-change` 同步 4 份后端能力规格至 `openspec/specs/` 并归档本变更，再开启 Change 2B（`integrate-flutter-cloud-sync`）进行 Flutter 客户端云同步接缝联调。
