# Design

## Context

详见 [proposal.md](./proposal.md) 的背景与范围。本仓库已完成架构、数据模型、UI 交互规范、可点击原型（`docs/prototype/index.html`）以及 ADR-001~004 决策沉淀，`app/` 当前仅含 `.gitkeep`，`assets/logo/` 包含三套候选 SVG。本机开发环境已通过 FVM 预装 `stable` 通道 **Flutter 3.50.4 / Dart 3.14.4**，且已配置 Android SDK 36、KVM 硬件加速与 `pixel7_api35` 模拟器；本批专注移动端（`android,ios`），不启用桌面平台。

## Goals / Non-Goals

**Goals:**
- 收口品牌 Logo 至海盐青瓷三件套（`logo-light.svg`、`logo-dark.svg`、`logo-mark.svg`），并在 Flutter 工程内无路径兼容问题地接入应用图标与界面品牌资源。
- 构建高内聚、按功能分层的 `app/` Flutter Local-First 架构，以 Drift SQLite 作为唯一本地数据源，使统计、预算、搜索与导入全部在本地毫秒级闭环。
- 完整落地与 `docs/架构与数据模型设计.md` 同构的 11 张客户端表及可替换同步边界（`SyncEngine` / `AuthGateway` / `SyncOutboxWriter`），确保第二批接入 `server/` 云同步与多人共享时零表结构推翻。
- 高保真还原 `docs/DESIGN.md`（v13 定稿，33 屏 + 8 套 iOS Glassic / Liquid Glass 主题矩阵，含分类/支付方式顶栏作用域账本快切、可交互分类环形图，以及纯邮箱登录/注册/重置密码/账号安全与注销完整页面与离线会话预览接缝）与 `docs/UI与交互设计规范.md` 的现代液态玻璃体验，同时严格遵守 `BackdropFilter` 性能护栏、外部图标解耦规范与全链条等宽数字规范。
- 为核心领域逻辑（UUIDv7、算式求值、预算解析、LWW/软删除仓储、本地统计聚合、CSV 解析与 `dedup_hash` 去重/撤销）建立可重复执行的 Drift 内存库单元测试与关键页面 Widget 测试。

**Non-Goals:**
- 不创建或修改 `server/`（Spring Boot 4）与 `deploy/` 配置。
- 不实现云端注册/登录、JWT 鉴权、`POST /api/v1/sync/push`、`GET /api/v1/sync/pull`、WebSocket 唤醒与远端共享成员/邀请接口。
- 不实现 OCR/AI 识图记账、自动记账、资产账户余额与转账、多级子分类或多材质切换（遵循 ADR-003 与 ADR-004）。

## Decisions

### 1. 品牌 Logo 资产收口与 Flutter 资源接入策略
- **决策**：仓库根目录 `assets/logo/` 删除 `logo-pine-*` 与 `logo-teal-white-*` 6 个候选文件，仅保留 `logo-light.svg`、`logo-dark.svg`、`logo-mark.svg` 作为仓库权威源；同时在 `app/assets/logo/` 保留同源同步副本并在 `app/pubspec.yaml` 中声明，由 `flutter_svg` 渲染界面 Logo，并基于海盐青瓷 Logo 生成 Android（含 `xxxhdpi` 与自适应图标）与 iOS 启动图标。
- **理由**：Flutter `pubspec.yaml` 打包机制在跨平台构建中不支持稳定引用父目录（`../assets/logo/`）。保留仓库根目录 `assets/logo/` 供 `README.md` 与 `docs/` 引用，同时在 `app/assets/logo/` 内保持一份同源资源，兼顾文档链接与跨平台构建可靠性。
- **备选方案**：使用符号链接将 `app/assets/logo` 指向 `../assets/logo`（在部分构建工具链及跨 OS 环境下易触发打包或 Git 差异问题，故不采纳）。

### 2. 常规 Flutter 目录结构与状态管理选型（Standard Layered + Riverpod + Drift）
- **决策**：采用 `fvm use stable` 锁定 Flutter 3.50.4 / Dart 3.14.4，使用 `--platforms=android,ios` 初始化 `app/`。代码遵循常规直观的 Flutter 项目目录分层组织：
  - `lib/main.dart`、`lib/app.dart`：应用启动入口、`MaterialApp` 主题与路由装配。
  - `lib/theme/`：现代轻磨砂设计 Token、浅/深色主题、4 套强调色与 8 组分类语义色板。
  - `lib/models/`：领域模型、查询视图 DTO 与枚举。
  - `lib/data/`：
    - `database/`：Drift SQLite 数据库、11 张表定义、索引与 DAO。
    - `repositories/`：账本、账单、分类、支付方式、预算、统计搜索与导入仓储。
    - `sync/`：第二批云同步抽象接口（`SyncEngine`、`NoopLocalSyncEngine`、`SyncOutboxWriter`、`AuthGateway`）。
  - `lib/providers/`：Riverpod 状态与响应式数据流 Provider。
  - `lib/utils/`：纯无状态工具（UUIDv7 生成、时钟抽象、整数分格式化与解析、本地时区月/日边界换算、纯整数分算式求值器）。
  - `lib/services/`：有状态或跨 IO 业务服务（本地偏好存储、冷启动初始化、场景模板种子、移动端媒体选图与压缩存储、CSV 导入适配器）。
  - `lib/widgets/`：全局通用组件（轻磨砂表面卡片、悬浮毛玻璃胶囊、等宽数字文本、空态等）。
  - `lib/pages/`：按业务页面直观组织（`shell/`、`ledger/`、`entry/`、`analytics/`、`search/`、`books/`、`config/`、`import_bills/`、`profile/`）。
- **状态管理**：选用 `flutter_riverpod`（配合 `StreamProvider` 直接监听 Drift 响应式查询）。
- **理由**：目录结构贴合大多数 Flutter 开发者心智模型（`theme / models / data / providers / services / widgets / pages`），查找成本低且不嵌套过深；Drift 的 `watch()` 流与 Riverpod 组合可在任意本地增删改后自动刷新明细、预算条、统计图表与搜索结果，测试中可通过 `ProviderContainer` + 内存 SQLite 轻松注入覆盖。
- **备选方案**：按功能域深度拆分 `core/` + `features/*/data|domain|presentation`（对当前规模的本地单客户端过重且目录层级偏深）；BLoC（样板代码多，不利于直接复用 Drift 响应式 `Stream`）。

### 3. Drift SQLite 同构 Schema 与第二批同步接缝
- **决策**：在 Drift 中完整建齐 11 张客户端表（`account_books`、`categories`、`payment_methods`、`bills`、`budgets`、`import_batches`、`media_assets`、`bill_attachments`、`sync_outbox`、`sync_cursors`、`local_book_members`），字段命名与约束严格对齐 `docs/架构与数据模型设计.md`：
  - 全量主键 `TEXT`（36 字符 UUIDv7，由可注入的 `IdGenerator` 生成）。
  - 金额字段 `amount_cents` 使用 64 位 `IntColumn`（带 `> 0` 业务/约束校验）。
  - 时间字段统一存 UTC Epoch 毫秒 `IntColumn`（按设备本地时区计算自然日与 `YYYY-MM` 月份边界，转换为 `[startUtcMs, endUtcMs)` 区间查询索引）。
  - `budgets` 建立 `UNIQUE(account_book_id, budget_scope_key)`；`account_books.name`、`categories.name`、`payment_methods.name` **不建数据库唯一索引**，由 UI 表单校验防重。
  - 建立核心复合索引：`bills(account_book_id, deleted_at, occurred_at)`、`bills(account_book_id, import_batch_id)`、`bills(account_book_id, dedup_hash)`、`categories(account_book_id, transaction_type, deleted_at, sort_order)`、`payment_methods(account_book_id, deleted_at, sort_order)`。
- **同步接缝**：所有写操作经由 Repository 层执行，并注入 `SyncOutboxRecorder` 与 `SyncEngine` 接口。第一批中所有新建账本默认 `sync_scope = 'local_only'`，仅当 `sync_scope == 'cloud'` 时才写入 `sync_outbox`（第一批默认注入 `NoopSyncEngine`，零网络调用）；第二批上线云登录后，只需替换为 `HttpSyncEngine` 并在认领本地账本时将 `sync_scope` 切换为 `'cloud'` 并批量入队 `sync_outbox` 即可无缝衔接。
- **本地偏好**：活跃账本 `active_book_id`、外观主题（`theme_mode`、`accent_theme`）与本地用户资料（`nickname`、`bio`、`gender`）保存在 `shared_preferences`，不侵入业务同步表。

### 4. iOS Glassic 液态玻璃 UI 体系、性能护栏、图标解耦与高刷屏适配
- **决策**：
  - 定义自定义 `ThemeExtension<LiangqianThemeTokens>`，1:1 对齐 `docs/DESIGN.md` 的 **4 套强调色 × 浅/深色 = 8 套完整主题矩阵**（默认海盐青瓷 `#0D9488`/`#2DD4BF`，及清爽蓝、柔和琥珀、极简炭黑），完整覆盖画布渐变与氛围微光（Ambient Mesh Glows）、对角镜面半透明玻璃卡（Specular Card）、折光边与左上内高光（Specular Rim）、悬浮底栏液态透镜、中央 `+` 玻璃球以及 8 组分类语义色板。
  - **Brand Logo Invariant**：双钱叠透矢量 Logo（`app/assets/logo/logo-mark.svg`）在任意强调色与深浅模式下始终保留海盐青瓷 + 暖金原色，不随主题变色。
  - 统一封装 `TabularMoneyText` 组件，强制 `fontFeatures: [FontFeature.tabularFigures()]`。
  - **现代高分屏（1.5K / 2K）与高刷屏（90Hz / 120Hz）性能护栏**：
    1. `FrostedChromeContainer`（含 `ClipRRect + BackdropFilter`）：同屏严格收敛至 1~2 处静态/悬浮层——仅允许用于底部对称 3 项悬浮液态玻璃胶囊、顶部浮岛式现代 Toast、单层真毛玻璃底部抽屉（遵循 Anti-Stacking 规范：同屏最多 1 层底部抽屉，新建账本选封面、一体化日期时间抽屉切年月与 24 小时制时/分滚轮均采用单抽屉内 `AnimatedSize` 原地切页 + `< 返回`，彻底弃用 Material 12h 圆形表盘弹窗）、极简确认弹窗与全屏灯箱操作条（保障 120Hz 高刷下 `8.3ms` 帧预算余量）。
    2. `FrostedSurfaceCard`（无 `BackdropFilter`，仅对角半透明渐变表面 + 左上细高光折光边 + 轻主题色柔影）：用于一体化月度汇总卡（内嵌 `< YYYY年M月 ⌄ >`）、按日分组账单流水卡片、统计卡片、4 列分类网格与搜索结果列表。
    3. 缩略图与详情画廊 `Image.file` 传入按显示尺寸与 `devicePixelRatio` 动态计算的 `cacheWidth`；Android 端在 `MainActivity.kt` 通过原生 `Display.Mode` 启用高刷新率（不依赖过时第三方插件）并做好 Android 15 edge-to-edge 安全区适配。
  - **图标资产解耦（Icon Registry）**：系统通用控件图标使用 `forui` 线性图标；分类与支付方式图标统一经 `CategoryIconWidget(iconKey, colorKey, size)` 与 `PaymentIconWidget(iconKey, colorKey, size)` 渲染，优先加载 `app/assets/icons/categories/<iconKey>.svg` 与 `app/assets/icons/payments/<iconKey>.svg` 外部 SVG，缺失时优雅回退内置矢量图标，保障后续外部替换零布局改动。

### 5. 极速记一笔纯 Dart 算式计算器、单行融合条与媒体本地压缩管线
- **决策**：
  - **极速记一笔布局**：对齐 `docs/DESIGN.md` v6——4 列大圆角语义色玻璃分类网格（末尾虚线框「管理」入口）、方案 A **48px 单行极简融合输入条**（左：支付方式轻玻璃胶囊 `max-width: 112px`，2~5 字如 `微信`/`招商信用卡` 完整展示；右：通透玻璃框内嵌 `备注...`、大号等宽实时金额与 `📷` 按钮，严禁金额上方叠加小灰字算式；点击 `备注...` 唤起系统输入法时，在键盘上方平滑展开轻玻璃输入浮条，含默认聚焦的 `备注` 主行、可选的 `商户 / 交易方（选填）` 辅行及本地 SQLite 高频最近商户快选胶囊，收起键盘后回显摘要至单行条），以及经典高频单手 **4×4 键盘**（`今天`/非今日短日期、`+`、`-`、`⌫`、`完成`/未求值时临时变为 `=`，取消低频「再记一笔」）。
  - **算式求值器**：独立纯 Dart 模块 `AmountExpressionEvaluator`，支持连续 `+` / `-` 运算、小数点后最多 2 位限制、防重复运算符与安全退格；内部全部转为整数分运算（先按字符串解析为整数分再做加减），彻底消除二进制浮点误差（如 `0.1 + 0.2 = 0.30`）。
  - **本地图片管线**：抽象 `LocalMediaService`（位于 `lib/services/`）：
    - 选图：使用 `image_picker` 支持移动端相册与相机选图；账单 CSV 文件选择使用 `file_picker`。
    - 压缩与落盘：使用 `flutter_image_compress` 限制长边最大 `1600px` 压缩为 `image/webp`（回退 `image/jpeg`，质量 ~82%），流式计算 `sha256`（`crypto` 包）与像素宽高，写入应用沙盒 `media/bills/<yyyy-MM>/<sha256>.<ext>`，并落库 `media_assets(upload_status='pending', local_path=relativePath)` 与 `bill_attachments`。
    - 删除账单或移除图片关联时仅软删除 `bill_attachments`（保留本地缓存与墓碑），确保与 3 秒撤销及后续云同步一致。

### 6. 100% 本地统计图表与第三方账单两阶段导入管线
- **决策**：
  - **本地统计**：通过 Drift SQL 聚合查询当前账本指定月份/年份及收支方向的总额、笔数、按日/按月分桶汇总与按分类分组汇总；使用轻量自研 `CustomPainter` 绘制趋势柱状图（支持点击命中高亮与精确金额浮标）与分类占比环形图（使用 `categories.color_key` 语义色），避免引入笨重图表库造成的样式偏差与包体膨胀。
  - **第三方两阶段导入**：抽象 `BillImportAdapter` 接口，提供三个纯 Dart 适配器：
    - `XiaomiWalletCsvAdapter`（`import_xiaomi`）：适配小米钱包导出表头、收支方向、商户、交易单号与金额格式。
    - `SharkAccountingCsvAdapter`（`import_shark`）：适配鲨鱼记账导出字段（类型、分类、金额、日期、备注/账户）。
    - `GenericCsvAdapter`（`import_generic`）：支持常见中英文表头别名自动识别（日期/时间、类型/收支、金额、分类、支付方式/账户、商户、备注）。
  - **映射与去重**：阶段一解析出 `ImportPreviewDraft`，按名称精确匹配 + 内置常见别名表自动匹配目标账本有效分类与支付方式；未匹配项在预览页由用户手动指定映射或勾选“一键新建”。阶段二在单一 Drift 事务中按 `sha256("$bookId|$occurredAtMinute|$type|$amountCents|$merchant|$source")` 校验目标账本有效账单防重，原子写入新建分类/支付方式、`import_batches` 与有效 `bills`。整批撤销在单一事务中更新 `bills.deleted_at` 与 `import_batches.rolled_back_at`。

## Risks / Trade-offs

- **[Risk] 现代 1.5K/2K 高分屏与 90Hz/120Hz 高刷真机下 `BackdropFilter` 与多图解码可能拉高帧耗时（120Hz 仅 8.3ms 预算）** → **Mitigation**：严格禁止滚动列表卡片使用 `BackdropFilter`，画廊缩略图按 `devicePixelRatio` 设置 `cacheWidth` 限制解码尺寸，并在真机 `--profile` 下复核帧耗时；日常功能验证在开启硬件 GPU 加速的 `pixel7_api35` 模拟器中执行，同时在 Widget 测试覆盖 360dp 窄屏与系统大字号。
- **[Risk] 第三方 CSV 导出格式存在版本与编码差异（UTF-8 BOM / GBK / 前置说明行 / 符号前缀 `¥`）** → **Mitigation**：解析器内置 BOM 剥离、动态扫描首个有效表头行、金额字符清洗（去 `¥`、逗号、空格）与灵活列名别名表；对无法解析或非收支行（如“不计收支”）记录跳过计数并在预览页透明展示，同时通过单元测试覆盖典型样例 CSV。
- **[Risk] 本地时区与 UTC 毫秒存储导致跨零点按日/按月分组错位** → **Mitigation**：数据库严格存 UTC 毫秒，所有按月查询区间先由本地时区 `DateTime(year, month, 1)` 与 `DateTime(year, month + 1, 1)` 转为 UTC 毫秒边界，按日分组键在客户端将 UTC 毫秒转为 `toLocal()` 后格式化 `YYYY-MM-DD`，并用跨时区/临界零点单元测试验证。
- **[Risk] 仓库根目录 `assets/logo/` 与 `app/assets/logo/` 双份副本漂移** → **Mitigation**：明确根目录 `assets/logo/` 为唯一权威源，在实现任务与校验步骤中检查三件套 SHA-256 与 `app/assets/logo/` 完全一致。
- **[Risk] 本机运行 Drift 内存单元测试需加载宿主机 SQLite 动态库** → **Mitigation**：移动端打包依赖 `sqlite3_flutter_libs`，本地 `fvm flutter test` 使用 Drift `NativeDatabase.memory()` 并确认宿主机 `libsqlite3` 可正常加载。

## Migration Plan

1. 清理仓库根目录 `assets/logo/` 中 6 个多余候选 SVG，保留海盐青瓷三件套，核对 `README.md` 与 `docs/UI与交互设计规范.md` 引用完整有效。
2. 在 `app/` 下以 `--platforms=android,ios` 初始化 Flutter 工程（移除 `app/.gitkeep`），配置 `.fvmrc`（`stable`）与 `pubspec.yaml`，同步 `app/assets/logo/` 并生成移动端应用图标。
3. 依次落地 Drift 数据层（生成 `.g.dart` 代码与内存库单测）、主题与导航壳、账本与配置管理、明细与极速记一笔（含图片三层展示）、本地统计与搜索、第三方两阶段导入。
4. 全量运行 `fvm dart analyze`、`fvm flutter test`、`fvm flutter build apk --debug` 并在 `pixel7_api35` 模拟器完成安装启动冒烟验证，确认零告警、测试全绿。
