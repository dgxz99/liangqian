# Proposal

## Why

两钱（LIANGQIAN）已完成架构、数据模型、UI 交互规范与可点击原型基线，但 `app/` 客户端尚未初始化，且 `assets/logo/` 仍遗留三套候选 Logo 文件未做最终收口。按两阶段交付节奏，本变更先独立完成 **第一批：`app/` Flutter Local-First 跨平台客户端完整本地闭环** 与 **品牌 Logo 资产收口**，让用户无需等待后端即可在本地完成 100% 日常记账、预算、统计、搜索与第三方账单导入，同时提前固化同构数据表与同步接口边界，确保第二批接入 `server/` 云同步时零推翻。

## What Changes

- **品牌 Logo 资产收口**：仅保留 `assets/logo/` 下的海盐青瓷默认三件套（`logo-light.svg`、`logo-dark.svg`、`logo-mark.svg`），移除其余 6 个候选文件（`logo-pine-*` 与 `logo-teal-white-*`），并作为 `app/` 的品牌矢量资源与应用图标源接入。
- **初始化 `app/` Flutter 工程基线**：基于本机 FVM `stable`（Flutter 3.50.4 / Dart 3.14.4）创建移动端工程（`--platforms=android,ios`），以 Android 模拟器/真机为主要调试与验收目标，并保留标准 `ios/` 目录结构，采用常规直观的 Flutter 分层目录组织。
- **构建 Drift SQLite 本地优先数据层**：完整实现与服务端同构的本地业务与媒体表（`account_books`、`categories`、`payment_methods`、`bills`、`budgets`、`import_batches`、`media_assets`、`bill_attachments`）及客户端专属同步基础表（`sync_outbox`、`sync_cursors`、`local_book_members`），全量采用客户端本地生成的 UUIDv7 主键、`amount_cents` 整数分金额与 `deleted_at` 软删除墓碑，并预留可替换的同步引擎与仓储接口边界（本次不实现云端登录、HTTP Push/Pull、WS 推送与远端成员邀请）。
- **落地现代轻磨砂（悬浮玻璃）UI 体系与导航壳**：实现海盐青瓷默认主色 + 4 套强调色主题 + 浅/深色自适应、等宽数字排版、极简 3 项悬浮底栏（`明细 | + | 统计`）与顶栏导航（左账本胶囊、右本地搜索 + 个人头像进「我的」），严格执行 `BackdropFilter` 性能护栏与无同步状态噪点规范。
- **交付完整本地记账业务闭环**：
  - 明细首页：任意切月、月度汇总与内嵌预算进度条、按日分组流水、半屏详情抽屉（含 `1:1` 账单图片画廊与全屏灯箱）、左滑快捷删除与 3 秒撤销。
  - 记一笔页：5 列扁平分类网格、实时加减算式计算器、`再记一笔 / 完成` 双提交键、日历时间抽屉、带色标支付方式抽屉、本地选图压缩与无图零占位缩略图条。
  - 本地实时统计与搜索：100% SQLite 实时聚合的按月/按年统计（KPI、趋势柱图、分类环形图与排行、分类下钻）及多条件实时本地搜索。
  - 账本、预算、分类与支付方式管理：账本快切与新建三选一初始化（场景模板 / 复制已有 / 空白）、默认月预算与特定月覆盖、分类与支付方式增改排序及停用归档（`is_archived`）。
  - 第三方账单两阶段导入：支持小米钱包、鲨鱼记账与通用 CSV 解析、分类与支付方式映射预览（含一键新建）、`dedup_hash` 防重落库与导入批次一键整批撤销。

## Capabilities

### New Capabilities

- `brand-assets`: 品牌矢量 Logo 资产收口（仅保留海盐青瓷三件套）及 Flutter 客户端图标与品牌视觉接入。
- `local-ledger-storage`: Local-First 本地 Drift SQLite 核心数据模型、UUIDv7 主键、`amount_cents` 整数分、软删除墓碑、本地同步基础表与第二批云同步接口边界。
- `app-shell-and-theme`: 现代轻磨砂（悬浮玻璃）视觉主题矩阵、等宽数字规范、`BackdropFilter` 渲染性能护栏、极简三项悬浮底栏与顶栏导航壳，以及个人中心（本地模式）。
- `book-and-config-management`: 账本管理与快切、新建账本三选一初始化、默认+覆盖月度预算配置，以及按账本隔离的扁平分类与轻量支付方式管理。
- `bill-ledger-and-entry`: 账单明细首页（月度汇总、预算条、按日分组、详情抽屉、左滑删除撤销）、极速记一笔（5 列分类、算式键盘、双提交）与账单图片本地压缩及三层展示。
- `local-analytics-and-search`: 基于本地 SQLite 的按月/按年实时统计图表（KPI、趋势柱图、环形图、排行与分类下钻）与多条件实时本地搜索。
- `third-party-bill-import`: 第三方账单两阶段导入管线（小米钱包/鲨鱼记账/通用 CSV 适配、分类与支付方式映射预览、`dedup_hash` 去重落库与批次一键撤销）。

### Modified Capabilities

<!-- 无已有 OpenSpec 主规格需要变更 -->

## Impact

- **资产目录**：删除 `assets/logo/logo-pine-{light,dark,mark}.svg` 与 `assets/logo/logo-teal-white-{light,dark,mark}.svg`，保留 `assets/logo/logo-{light,dark,mark}.svg` 并在 `app/` 中引用。
- **客户端代码库**：全新创建 `app/` Flutter 工程（替换现有 `app/.gitkeep`），引入 Drift SQLite、Riverpod（或等效状态管理）、SVG 渲染、本地图片选择与压缩、CSV/文件解析与 UUIDv7 生成等依赖。
- **后端与部署边界**：`server/` 与 `deploy/` 本次不修改；客户端通过 `sync_outbox` / `sync_cursors` / `local_book_members` 表结构与 `SyncEngine` / `AuthGateway` 抽象接口为第二批云端同步做好无缝衔接。
- **依赖文档与决策对齐**：严格遵循 `docs/架构与数据模型设计.md`、`docs/UI与交互设计规范.md`、`docs/prototype/index.html`、`openspec/glossary.md` 与 `openspec/adr/001~004`。
