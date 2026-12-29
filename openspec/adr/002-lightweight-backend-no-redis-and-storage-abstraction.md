# ADR-002：低配单机友好的极简后端栈（无 Redis、PostgreSQL + Flyway 与对象存储抽象）

- **状态**：已采纳（Accepted）
- **日期**：2026-12-28
- **关联文档**：[glossary.md](../glossary.md)、[架构与数据模型设计.md](../../docs/架构与数据模型设计.md)

## 背景（Context）

两钱定位为轻量、可低成本自托管的记账系统，核心部署目标之一是在 **2核 2GB 内存** 的轻量云服务器（可能同机运行其他个人服务）上长期稳定运行。因此服务端必须在“多人共享并发安全”与“极低内存/运维组件占用”之间找到最优平衡。

## 决策（Decision）

1. **数据库与迁移工具：选用 PostgreSQL + Flyway**
   - **明确否决服务端使用 SQLite3**：PostgreSQL 在轻配额下（`shared_buffers=64MB`, `max_connections=30`, `mem_limit=256m`）仅占 ~60-120MB 内存，却能为多人共享账本、批量同步事务、行锁和单调事件序号提供远高于 SQLite 单写锁的稳定性。
   - 数据库结构演进严格由 Flyway 增量 SQL 脚本（`V1__init_schema.sql` 起步）管理，否决 Liquibase 与手工维护表结构。

2. **不引入 Redis，采用 Caffeine 进程内缓存 + 无状态 JWT + `users.token_version`**
   - **邮箱验证码**：纯存进程内 Caffeine 有界 TTL 缓存（5 分钟过期 + 发送冷却 + 失败计数），**不落库**，重启后重发即可。
   - **登录态**：采用 Sa-Token 无状态签名 JWT（支持多端长期滑动续期在线），在 `users` 表维护 `token_version` 字段并由 Caffeine 做短时热缓存（改密/全端登出/注销时主动失效并自增）。
   - **收益**：免去 Redis 容器与连接池开销、不建独立 `auth_sessions` 表、热请求零查库、**后端容器发版/重启不踢用户下线**。

3. **图片存储抽象 `ObjectStorage`：默认本地目录，零成本预留 RustFS / S3**
   - 后端抽象统一的 `ObjectStorage` 接口（`put / get / delete / exists`），数据库 `media_assets` 表仅存逻辑 `storage_key`（如 `bills/2026-12/<sha256>.webp`），绝不写死物理路径或域名。
   - 默认实现为 `LocalFileStorage`（挂载宿主机目录卷，零额外内存）；后续有对象存储需求时仅需新增 `S3ObjectStorage` 实现并切换配置，即可无缝迁至 RustFS / MinIO / R2 / OSS。
   - 媒体同步遵循“本地压缩即显 -> 联网按 `sha256` 秒传去重上传 -> 他端按需懒加载缓存”，最大限度节省轻量服务器带宽与磁盘。

4. **服务边界精简：不提供服务端聚合统计接口**
   - 统计图表、月度预算消耗、多条件搜索 100% 由客户端本地 Drift SQLite 实时计算，服务端不维护统计聚合接口，大幅降低服务端查询负载与代码维护面。

5. **低配自托管运维护栏**
   - 推荐在 2GB 内存宿主机上配置 **2G Swap**（`vm.swappiness=10`）防止 GC 或批量导入峰值触发 OOM Killer。
   - Docker Compose 默认为容器设置内存上限：Spring Boot `mem_limit: 512m`（`-Xms128m -Xmx256m -XX:MaxMetaspaceSize=128m`），PostgreSQL `mem_limit: 256m`。

## 后果（Consequences）

- **正面**：服务端常驻内存整体可控在 **380~520 MB**，组件极简（仅 Spring Boot + PostgreSQL 两个容器），自托管门槛与运维故障点降至最低。
- **代价与约束**：进程内 Caffeine 决定了后端默认按单实例自托管设计（未来若需多实例水平扩展，再按需接入分布式缓存）；无状态 JWT 模式下改密/注销为全端失效，暂不提供“单设备精准踢下线”列表。
