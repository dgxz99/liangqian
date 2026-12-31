# book-and-config-management Specification

## Purpose

定义多账本管理与快切、新建账本三选一初始化、默认与特定月份覆盖预算设置，以及按账本隔离的单层扁平分类与轻量支付方式配置管理行为。

## Requirements

### Requirement: 账本管理与快切及三选一初始化
The client application SHALL support creating, editing, switching, and soft-deleting local account books (`account_books`), persisting the active book selection in device-local preferences, and MUST offer three initialization modes when creating a new book: scene template, copy from an existing book, or blank book.

#### Scenario: 使用场景模板或复制已有账本新建账本
- **WHEN** 用户在账本管理页新建账本并选择「场景模板」（如日常/旅行/家庭/宠物等）或「复制已有账本」
- **THEN** 系统创建新账本并将对应模板或源账本的有效分类与支付方式克隆为新账本独立记录（分配全新 UUIDv7），随后自动切换或允许切换到该账本

#### Scenario: 使用空白账本模式新建账本
- **WHEN** 用户选择「空白账本」创建新账本
- **THEN** 系统仅创建账本本身且不预置默认分类，记账页提供快捷管理入口供用户按需添加分类

#### Scenario: 删除当前活跃账本保护
- **WHEN** 用户尝试删除最后一个剩余账本，或删除当前正在查看的非唯一账本
- **THEN** 系统禁止删除最后一个唯一账本；删除非唯一活跃账本时执行软删除并自动将活跃账本切换至剩余首个有效账本

### Requirement: 默认月预算与特定月份覆盖预算
The client application SHALL allow setting a book's monthly budget either as the repeating default (`budget_scope_key = 'DEFAULT'`) or as a specific-month override (`budget_scope_key = 'YYYY-MM'`), resolving effective budget with month override taking precedence over default, and MUST compute spent, remaining, and percentage locally in real time.

#### Scenario: 特定月覆盖优先于默认月预算
- **WHEN** 某账本设置了默认月预算 `¥4,000.00` 且单独为 `2026-12` 设置了覆盖预算 `¥5,000.00`
- **THEN** 查看 `2026-12` 时生效预算为 `¥5,000.00` 并标记为本月覆盖预算，切换到 `2026-11` 或 `2027-01` 时自动沿用默认预算 `¥4,000.00`

#### Scenario: 清除当月覆盖或清除预算
- **WHEN** 用户在预算抽屉中清除某月覆盖预算或删除默认预算
- **THEN** 对应预算记录写入软删除墓碑，明细首页预算进度条立即回退至默认预算或展示“未设置月度预算”引导

### Requirement: 按账本隔离的单层扁平分类、语义色板与解耦图标注册表
The client application SHALL manage flat single-level `expense` and `income` categories per book with a book-scoped header switcher, a half-screen frosted editor drawer (8 semantic colors, 5-column pure icon grid), compact row actions (`编辑` / `删除` / drag reorder), unified delete with automatic history-preserving archival (`is_archived = true`), and decoupled `CategoryIconWidget`/`PaymentIconWidget` icon registries.

#### Scenario: 前台删除已关联历史账单的分类时自动归档保护历史记录
- **WHEN** 用户在分类管理页点击某已有历史账单引用分类的红色删除图标并在二次确认弹窗中确认删除
- **THEN** 弹窗提示历史账单与统计仍保留原分类展示、新记账不再显示；确认后底层自动写入 `is_archived = true` 将该分类从管理页与「记一笔」网格隐藏，而明细列表与统计页面仍完整显示原分类名称、图标与语义色

#### Scenario: 分类语义色随深浅色主题自适应
- **WHEN** 用户在分类管理半屏抽屉中为分类指定 8 组语义色板中的任一 `color_key`（如 `orange`、`teal`、`violet`）
- **THEN** 客户端根据当前浅色或深色模式自动映射对应的微透玻璃底色与高对比前景图标色

### Requirement: 按账本隔离的轻量支付方式管理
The client application SHALL manage book-scoped lightweight payment methods (`payment_methods`) via a compact book-scoped header pill and a half-screen frosted editor drawer (name, 8-color palette, 5-column pure icon grid, and default payment method toggle), supporting custom ordering and unified delete semantics (auto-archiving `is_archived = true` when referenced by historical bills, soft-deleting otherwise), without introducing asset account balances or internal transfers.

#### Scenario: 自定义与删除支付方式
- **WHEN** 用户在当前账本新增支付方式（如“招行信用卡”）或删除已有支付方式（如“现金”）
- **THEN** 新增支付方式立即在记一笔支付方式抽屉与搜索筛选中可选；删除已有历史账单引用的支付方式时自动归档保护，新记账抽屉中隐藏但历史账单仍正常显示
