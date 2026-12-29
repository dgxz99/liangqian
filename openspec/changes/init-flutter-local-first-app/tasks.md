# Tasks

## 1. 品牌 Logo 收口与 Flutter 工程基线初始化

- [x] 1.1 删除仓库根目录 `assets/logo/` 下 6 个多余候选文件（`logo-pine-{light,dark,mark}.svg` 与 `logo-teal-white-{light,dark,mark}.svg`），仅保留海盐青瓷三件套（`logo-light.svg`、`logo-dark.svg`、`logo-mark.svg`），并通过 `ls assets/logo/` 与校验 `README.md`、`docs/UI与交互设计规范.md` 中所有 Logo 链接存在且有效来验证
- [x] 1.2 移除 `app/.gitkeep`，在 `app/` 下基于本机 FVM `stable`（Flutter 3.50.4 / Dart 3.14.4）执行 `fvm flutter create --platforms=android,ios` 初始化移动端工程并写入 `.fvmrc` 固定 `stable`，建立常规 Flutter 分层目录（`lib/theme/`、`lib/models/`、`lib/data/{database,repositories,sync}/`、`lib/providers/`、`lib/utils/`、`lib/services/`、`lib/widgets/`、`lib/pages/`），验证仅生成 `android/` 与 `ios/` 平台目录且 `fvm flutter --version` 指向 3.50.4
- [x] 1.3 配置 `app/pubspec.yaml` 核心依赖（`drift`、`sqlite3_flutter_libs`、`path_provider`、`path`、`flutter_riverpod`、`shared_preferences`、`flutter_svg`、`uuid`、`crypto`、`csv`、`image_picker`、`flutter_image_compress`、`file_picker`、`flutter_displaymode` 及 `build_runner`、`drift_dev`、`flutter_lints`），复制海盐青瓷三件套至 `app/assets/logo/` 并生成 Android（含 `xxxhdpi` 与自适应图标）与 iOS 启动图标，验证 `fvm flutter pub get` 成功且 `app/assets/logo/` 与根目录 `assets/logo/` 三文件 SHA-256 一致

## 2. Local-First Drift 数据层、种子数据与同步接口边界

- [x] 2.1 在 `app/lib/utils/` 与 `app/lib/models/` 实现可注入的 `IdGenerator`（基于 RFC 9562 UUIDv7）、`Clock`（UTC Epoch 毫秒）、金额分格式化工具与本地时区月/日边界换算工具，并编写单元测试验证 UUIDv7 时间单调性、整数分格式化与跨零点本地月/日区间计算全部通过
- [x] 2.2 在 `app/lib/data/database/` 定义完整 11 张 Drift SQLite 表（`account_books`、`categories`、`payment_methods`、`bills`、`budgets`、`import_batches`、`media_assets`、`bill_attachments`、`sync_outbox`、`sync_cursors`、`local_book_members`）、核心复合索引与 `budgets(account_book_id, budget_scope_key)` 唯一约束（名称列不建硬唯一索引），运行 `fvm dart run build_runner build --delete-conflicting-outputs` 验证代码生成成功且零告警
- [x] 2.3 在 `app/lib/data/sync/` 与 `app/lib/services/` 定义第二批云同步抽象接口（`SyncEngine`、`NoopLocalSyncEngine`、`SyncOutboxWriter`、`AuthGateway`）以及设备本地偏好服务（`active_book_id`、外观主题与本地个人资料），并实现首次冷启动自动初始化默认 `local_only` 账本及默认分类/支付方式种子逻辑，使用内存 SQLite 单元测试验证断网首次初始化幂等性与 `local_only` 写入不产生无用网络调用

## 3. 现代轻磨砂主题系统、导航壳与「我的」个人中心

- [ ] 3.1 在 `app/lib/theme/` 实现 `LiangqianThemeTokens` 主题扩展与 4 套强调色矩阵（默认海盐青瓷 `#0D9488`/`#2DD4BF`、清爽蓝、柔和琥珀、极简炭黑）、浅/深色及跟随系统模式、8 组分类语义色板映射与强制等宽数字（`FontFeature.tabularFigures()`）文本组件，编写单元测试验证 4 套强调色 × 浅/深色及 8 组 `color_key` Token 映射正确
- [ ] 3.2 在 `app/lib/widgets/` 实现面向现代高分高刷手机（1.5K/2K、90Hz/120Hz）性能护栏的轻磨砂组件：`FrostedChromeContainer`（含 `BackdropFilter`，仅限底栏/抽屉/灯箱操作条）、`FrostedSurfaceCard`（半透明表面 + 1px 高光描边，无 `BackdropFilter`）与 `TabularMoneyText`，并在 `app/lib/app.dart` 中启用 Android 高刷支持与 edge-to-edge 安全区适配，编写 Widget 测试验证列表卡片组件不包含 `BackdropFilter`、悬浮底栏包含 `BackdropFilter` 且 360dp 窄屏视口无溢出
- [ ] 3.3 在 `app/lib/pages/shell/`、`app/lib/pages/profile/` 与 `app/lib/providers/` 实现主导航壳（顶栏左账本胶囊、右搜索与头像按钮，对称 3 项悬浮底栏 `明细 | + | 统计`，日常零同步状态噪点）与「我的」个人中心（本地昵称/简介/性别编辑持久化、品牌 Logo 浅深自适应展示、外观主题实时切换及各管理/导入入口，无无效云登录或敬请期待占位），编写 Widget 测试验证底栏切换、主题切换持久化与零同步噪点

## 4. 账本管理、默认/覆盖预算与分类/支付方式配置

- [ ] 4.1 在 `app/lib/data/repositories/` 实现 `BookRepository`、`CategoryRepository`、`PaymentMethodRepository` 与 `BudgetRepository`（含 LWW `updated_at` 维护、`deleted_at` 软删除、`is_archived` 停用、`budgets` 按 `(account_book_id, budget_scope_key)` Upsert 合并及新建账本三选一初始化：场景模板 / 复制已有账本 / 空白账本），编写内存 Drift 单元测试验证三选一初始化、唯一账本删除保护、归档与软删除过滤、以及月度覆盖预算优先于默认预算的解析逻辑
- [ ] 4.2 在 `app/lib/pages/books/` 实现顶栏账本快切抽屉、账本管理页与新建/编辑账本流（支持场景模板、复制已有账本、空白账本三选一及删除保护提示），编写 Widget 测试验证新建账本、切换活跃账本与删除非唯一账本自动回退
- [ ] 4.3 在 `app/lib/pages/config/` 实现按账本隔离的分类管理页（支出/收入分组、增改、图标与 8 组 `color_key` 选择、排序、停用/重新启用、UI 层重名提醒）、支付方式管理页（品牌色标、增改、排序、停用/启用）与预算设置抽屉（设为默认每月预算 / 仅覆盖本月 / 清除预算），编写 Widget 测试验证停用与预算更新在界面实时生效

## 5. 明细首页、极速记一笔与账单图片三层展示

- [ ] 5.1 在 `app/lib/utils/amount_expression_evaluator.dart` 实现纯整数分加减算式求值器（支持连续 `+`/`-`、小数点后最多 2 位、退格与非法/零值拦截），并编写单元测试覆盖小数精度（如 `0.1+0.2`）、连续运算、尾随运算符与边界异常
- [ ] 5.2 在 `app/lib/services/local_media_service.dart` 与 `app/lib/data/repositories/bill_repository.dart` 实现移动端本地选图与压缩落盘服务（`image_picker` + `flutter_image_compress` 限长边 1600px、计算 `sha256`/尺寸/宽高写入沙盒并落库 `media_assets` & `bill_attachments`）以及 `BillRepository`（新增/编辑/软删除/撤销恢复/按月流式查询），编写内存库单元测试验证账单 CRUD、软删除撤销还原与多图关联持久化
- [ ] 5.3 在 `app/lib/pages/ledger/` 实现明细首页（任意切月、月度汇总卡含总支出/总收入/月结余与内嵌预算进度条 80% 预警/超支警示、按本地自然日降序分组及当日小计、副行极轻 `图N` 角标、半屏账单详情抽屉含 `1:1` 居中裁切且带 `cacheWidth` 解码优化的横向图片画廊与原比例全屏缩放灯箱、左滑快捷删除与 3 秒撤销轻提示），编写 Widget 测试验证月汇总重算、左滑删除撤销与详情抽屉展示
- [ ] 5.4 在 `app/lib/pages/entry/` 实现「记一笔」全屏页（`支出/收入` 切换、顶栏临时换账本、5 列扁平分类网格含末尾管理快捷入口、无图零占位图片缩略图条、实时算式金额栏、日期+月历时间抽屉、带色标支付方式抽屉、备注框与编辑态有值才展示的商户框、4×4 计算器键盘与 `再记一笔`/`完成` 双提交键），编写 Widget 测试验证算式录入保存与「再记一笔」连记重置行为

## 6. 本地实时统计图表与多条件搜索

- [ ] 6.1 在 `app/lib/data/repositories/analytics_search_repository.dart` 实现 100% 本地 Drift SQL 实时聚合查询（按月/按年 × 支出/收入的 KPI 总计/均值/笔数、按日/按月趋势分桶、分类汇总排行、分类明细下钻查询）与多条件全文检索（匹配备注、商户、分类名、支付方式名并叠加收支/支付方式筛选及实时汇总），编写内存库单元测试验证月/年聚合、跨年边界、已停用分类在历史统计中的保留及多条件搜索汇总准确性
- [ ] 6.2 在 `app/lib/pages/analytics/` 实现统计页（`按月/按年`、月/年切换、`支出/收入` 切换、KPI 三格卡、自研可点击高亮浮标趋势柱状图、语义色分类环形图、降序排行榜与点击分类下钻明细页），编写 Widget 测试验证周期切换、柱体点击浮标与下钻页删除后返回实时刷新
- [ ] 6.3 在 `app/lib/pages/search/` 实现本地搜索页（实时关键词检索、收支与支付方式筛选胶囊、顶部命中笔数与收支总额汇总、点击结果打开半屏详情抽屉），编写 Widget 测试验证关键词与筛选胶囊组合命中及汇总更新

## 7. 第三方账单两阶段导入与批次撤销

- [ ] 7.1 在 `app/lib/services/import_adapters/` 实现纯 Dart 三源账单适配器（`XiaomiWalletCsvAdapter`、`SharkAccountingCsvAdapter`、`GenericCsvAdapter`），支持 UTF-8/BOM 剥离、动态表头识别、金额清洗转整数分、`dedup_hash` 指纹计算与异常/非收支行跳过统计，并编写单元测试覆盖三类样例 CSV、异常格式与重复指纹计算
- [ ] 7.2 在 `app/lib/data/repositories/import_repository.dart` 实现两阶段导入映射引擎与事务落库/整批撤销（自动名称与别名匹配目标账本分类/支付方式、确认导入时原子新建用户勾选的缺失分类/支付方式并基于 `dedup_hash` 去重写入 `import_batches` 与 `bills`；一键撤销时原子软删除关联账单并写入 `rolled_back_at`），编写内存 Drift 单元测试验证防重跳过计数与整批撤销彻底回退统计与流水
- [ ] 7.3 在 `app/lib/pages/import_bills/` 实现第三方导入向导界面（选择来源与本地 CSV 文件 -> 分类与支付方式映射预览、支持改选映射或一键新建 -> 确认导入结果摘要 -> 导入批次历史列表与二次确认一键整批撤销），编写 Widget 测试验证两阶段映射预览、提交与批次撤销交互

## 8. 端到端集成验证与构建检查

- [ ] 8.1 在 `app/` 目录运行 `fvm dart analyze` 与全量 `fvm flutter test`，修复所有静态分析告警与测试失败，确保全量单测与 Widget 测试 100% 通过
- [ ] 8.2 执行 `fvm flutter build apk --debug` 构建校验，在 `pixel7_api35` Android 模拟器中安装运行并验证核心记账/统计/搜索/导入主链路冒烟，同时复核 `git status` 确认未改动 `server/` 与 `deploy/`、根目录 `assets/logo/` 仅余海盐青瓷三件套
