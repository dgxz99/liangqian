# Spec Delta

## Purpose

定义明细首页的月度流水浏览、汇总与预算进度交互、极速记一笔（5 列分类、算式键盘、双提交键）以及账单通用图片附件的本地压缩与三层展示行为。

## ADDED Requirements

### Requirement: 明细首页月度汇总、预算条与按日分组流水
The client application SHALL render the ledger home view for the active book and selected month (`YYYY-MM`), displaying month navigation arrows, a monthly summary card (total expense, total income, net balance, embedded clickable budget progress bar with 80% warning and >100% over-budget states), and bills grouped descending by local calendar day with per-day expense/income subtotals.

#### Scenario: 切换月份实时重算汇总与流水
- **WHEN** 用户点击月份栏左/右箭头切换到上一月或下一月
- **THEN** 明细首页立即基于本地数据库查询该月账单，更新本月支出、本月收入、本月结余、有效预算进度条与按日分组流水列表

#### Scenario: 预算进度条预警与超支态
- **WHEN** 当月总支出达到有效预算的 80% 以上但未超过 100%，或超过 100%
- **THEN** 预算进度条分别以预警色与警示色渲染，超支时明确展示超支金额，点击进度条可直接打开预算设置抽屉

### Requirement: 半屏账单详情抽屉与左滑快捷删除撤销
The client application SHALL open a half-screen detail bottom sheet when tapping any bill row (displaying category, merchant if present, amount, payment method, occurred date/time, remark, and image gallery, plus Edit and Delete actions), and MUST support swipe-to-delete on bill rows with a 3-second undo toast.

#### Scenario: 左滑删除并在 3 秒内撤销
- **WHEN** 用户在明细列表左滑删除一笔账单，并在随后出现的 3 秒轻提示中点击「撤销」
- **THEN** 账单先执行软删除并刷新汇总；点击「撤销」后立即恢复该账单（清空 `deleted_at`），汇总金额与列表原位还原

#### Scenario: 点击账单编辑已有记录
- **WHEN** 用户在半屏详情抽屉点击「编辑」
- **THEN** 客户端以编辑态打开「记一笔」页并回填原账单的收支类型、分类、金额、时间、支付方式、备注、商户（若原账单包含 `merchant` 时展示）与已关联图片

### Requirement: 极速记一笔页与实时加减算式计算器
The client application SHALL provide a fast bill-entry page featuring an `expense`/`income` toggle, temporary book switcher in the header, a 5-column flat category grid (with a trailing management shortcut), a real-time `+`/`-` expression calculator keypad, date/time and payment-method picker bottom sheets, a remark input, and dual submit buttons (`再记一笔` and `完成`).

#### Scenario: 使用算式键盘连续计算并保存
- **WHEN** 用户在记一笔页输入算式 `18.5+24-2.5`，选择分类与支付方式后点击「完成」
- **THEN** 金额栏实时展示算式与求值结果 `40.00`，点击「完成」后以整数分 `4000` 写入本地 `bills` 表并关闭记一笔页返回明细首页

#### Scenario: 使用「再记一笔」连续记账
- **WHEN** 用户填完一笔有效账单并点击「再记一笔」
- **THEN** 当前账单立即落库并给出轻提示，页面保持打开且金额、备注与已选图片清空重置，便于立即录入下一笔

#### Scenario: 手动记账默认隐藏商户输入框
- **WHEN** 用户新建一笔手动账单
- **THEN** 界面不展示强制填写的商户框以保持极简输入，仅当编辑包含 `merchant` 值的账单时展示可编辑的商户字段

### Requirement: 账单图片附件本地压缩与三层展示策略
The client application SHALL support attaching multiple general images (such as meal photos, lifestyle shots, or receipts) to a bill by compressing and caching them into app-local sandbox storage as `media_assets` (`usage_type = 'bill_attachment'`, `upload_status = 'pending'`) linked via `bill_attachments`, and MUST render them across three tiers without inflating list row height.

#### Scenario: 三层图片展示与灯箱预览
- **WHEN** 一笔账单关联了 1 张或多张本地图片
- **THEN** 明细列表副行仅展示极轻张数角标（如 `图2`）；记一笔页在有图时才浮现可删可添的圆角缩略图条（无图零占位）；半屏详情抽屉底部以 `1:1` 居中裁切横向画廊展示，点击任意缩略图可进入支持缩放与左右切换的原比例全屏灯箱预览

#### Scenario: 本地压缩并计算 SHA-256 摘要
- **WHEN** 用户从相册或本地文件为账单选择图片
- **THEN** 客户端在写入沙盒目录前压缩图片为 WebP/JPEG，计算文件内容 `sha256`、文件大小与像素宽高并落库 `media_assets`
