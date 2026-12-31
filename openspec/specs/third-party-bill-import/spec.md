# third-party-bill-import Specification

## Purpose

定义小米钱包、鲨鱼记账与通用 CSV 账单文件的客户端两阶段本地导入管线，包括格式解析、分类与支付方式映射预览、基于指纹的去重落库以及导入批次一键整批撤销能力。

## Requirements

### Requirement: 多源表格账单文件解析与适配器识别
The client application SHALL provide format adapters for Xiaomi Wallet (`import_xiaomi`), Shark Accounting (`import_shark`), and generic table (`import_generic`) exports supporting both native `.xlsx` and `.csv`, parsing transaction type, positive amount in integer cents, occurred timestamp, raw category name, raw payment method name, merchant, remark, and optional `external_ref` locally on-device.

#### Scenario: 导入有效账单文件进入预览阶段
- **WHEN** 用户选择导入源类型并选取对应的本地 CSV 文件（支持 UTF-8 / UTF-8 BOM 等常见编码）
- **THEN** 解析器提取有效收支记录并忽略非记账表头或空行，产出待映射的标准化记录清单与跳过异常行摘要，而不直接写入 `bills` 表

#### Scenario: 格式错误或空文件保护
- **WHEN** 用户选取不包含有效金额或时间列的文件
- **THEN** 应用向用户展示清晰的格式不匹配提示，不创建 `import_batches` 记录且不修改任何账本数据

### Requirement: 两阶段分类与支付方式映射预览
The client application SHALL display an interactive mapping preview step before committing an import, auto-matching raw category and payment method names against the target book's existing entries, allowing users to reassign any unmapped item to an existing entry or create a new book category/payment method on the spot.

#### Scenario: 映射未知分类与一键新建
- **WHEN** 导入文件中出现目标账本尚未存在的外部源分类名（如“零食烟酒”）或支付方式名（如“中信信用卡”）
- **THEN** 预览界面高亮未匹配项，用户可选择映射到已有分类/支付方式，或勾选一键新建并在确认导入时自动归属到当前目标账本

### Requirement: 基于 dedup_hash 的重复检测与事务落库
The client application SHALL compute `dedup_hash` (`sha256(bookId + occurredAtMinute + type + amountCents + merchant + source)`) for each parsed record, skip records whose `dedup_hash` already exists among active bills in the target book, and commit the `import_batches` summary together with all non-duplicate bills atomically in a local database transaction.

#### Scenario: 重复导入同一份账单文件防重
- **WHEN** 用户将已导入过的同一份小米钱包 CSV 文件再次导入到同一账本
- **THEN** 系统检测到所有记录的 `dedup_hash` 已命中，跳过重复账单并将批次 `imported_count` 记为 `0`、`skipped_count` 记为跳过条数，避免产生重复流水

### Requirement: 导入批次记录、账单导出与一键整批撤销
The client application SHALL list historical import batches (`import_batches`) grouped monthly across books showing source, book name, import time, imported/skipped counts, and rollback state (displaying file name in rollback confirmation), support local `.xlsx`/`.csv` export with date-range and type filters, and MUST allow one-tap rollback of any unrolled batch by atomically soft-deleting all bills associated with `import_batch_id` and setting `rolled_back_at`.

#### Scenario: 一键整批撤销导入批次
- **WHEN** 用户在导入历史中对某未撤销批次点击「撤销本次导入」并二次确认
- **THEN** 该批次关联的所有 `bills` 在同一事务中写入 `deleted_at` 软删除墓碑，该批次写入 `rolled_back_at` 标记为已撤销，明细列表与统计汇总立即回退
