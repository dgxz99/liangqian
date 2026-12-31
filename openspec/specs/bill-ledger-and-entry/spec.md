# bill-ledger-and-entry Specification

## Purpose

定义明细首页的一体化月度汇总与按日分组流水浏览、极速记一笔（4 列玻璃分类、48px 方案 A 单行融合条、经典单手 4×4 键盘）以及账单通用图片附件的本地压缩与三层展示行为。

## Requirements

### Requirement: 明细首页一体化月度汇总、预算条与按日分组流水
The client application SHALL render the ledger home view for the active book and selected month (`YYYY-MM`), displaying an integrated monthly summary glass card with embedded `< YYYY年M月 ⌄ >` navigation and budget status badge, total expense, total income, net balance, clickable budget progress bar, and bills grouped descending by local calendar day with overflow-safe single-line subtitles.

#### Scenario: 切换月份实时重算汇总与流水
- **WHEN** 用户点击汇总卡顶部内嵌月份左/右箭头，或点击年月打开单层真毛玻璃双列滚轮抽屉切换到目标月份
- **THEN** 明细首页立即基于本地数据库查询该月账单，更新本月支出、本月收入、本月结余、有效预算进度条与按日分组流水列表

#### Scenario: 预算进度条预警与超支态
- **WHEN** 当月总支出达到有效预算的 80% 以上但未超过 100%，或超过 100%
- **THEN** 预算进度条与徽章分别以暖橘渐变预警色与珊瑚玫红（Soft Coral Rose）柔光超支色渲染（百分比超过 999% 时徽章封顶显示 `已超支 999%+` 防止撑爆胶囊），超支时明确展示超支金额，点击进度条可直接打开预算设置抽屉

### Requirement: 半屏账单详情抽屉与左滑露出删除按钮撤销
The client application SHALL open a half-screen detail bottom sheet when tapping any bill row (displaying category, merchant if present, amount, payment method, occurred date/time, remark, and image gallery, plus Edit and Delete actions), and MUST support swipe-left to reveal a persistent coral-rose delete button on bill rows (deleting only when the revealed button is tapped, followed by a 3-second undo toast).

#### Scenario: 左滑展开删除按钮、点击删除并在 3 秒内撤销
- **WHEN** 用户在明细列表左滑一笔账单展开并停留露出右侧「删除」按钮，点击该「删除」按钮后在随后出现的 3 秒轻提示中点击「撤销」
- **THEN** 仅左滑时不直接删除；点击「删除」按钮后账单执行软删除并刷新汇总；点击「撤销」后立即恢复该账单（清空 `deleted_at`），汇总金额与列表原位还原

#### Scenario: 点击账单编辑已有记录
- **WHEN** 用户在半屏详情抽屉点击「编辑」
- **THEN** 客户端以编辑态打开「记一笔」页并回填原账单的收支类型、分类、金额、时间、支付方式、备注、商户（若原账单包含 `merchant` 时展示）与已关联图片

### Requirement: 极速记一笔页、单行融合输入条与经典单手 4×4 算式键盘
The client application SHALL provide a fast bill-entry page featuring an `expense`/`income` toggle, temporary book switcher, a 4-column semantic glass category grid, a 48px single-line fusion input bar above the keypad (payment pill, remark, large tabular real-time amount without formula subtext, camera button), and a classic one-handed 4×4 keypad (`今天`/date, `+`, `-`, `⌫`, `完成`/`=`).

#### Scenario: 使用算式键盘连续计算并保存
- **WHEN** 用户在记一笔页输入算式 `18.5+24-2.5`，点击 `=` 求值或直接点击「完成」保存
- **THEN** 金额栏实时求值展示等宽结果 `¥40.00`（不叠加小灰字算式），点击「完成」后以整数分 `4000` 写入本地 `bills` 表并关闭记一笔页返回明细首页

#### Scenario: 点击日期键选择记账时间
- **WHEN** 用户点击 4×4 键盘右上角「今天」键打开一体化日期与时间单层毛玻璃抽屉
- **THEN** 抽屉采用对称极简顶栏（纯灰无框 `取消` | `选择时间` | 主题色 `确定`）、`今天/昨天/前天` 快捷胶囊、点击 `YYYY年M月 ⌄` 原地切页双列年月滚轮、7 列等宽月历，以及底部点击 `时刻（24小时制）` 原地切页的 24 小时制双列毛玻璃滚轮（零 Material 圆形表盘与嵌套抽屉）；选非今日日期时键盘按钮文案动态更新为简短月日（如 `12/28`），保存时以所选本地时刻转换为 UTC 毫秒落库

#### Scenario: 展开输入法填写备注与选填商户（含最近高频商户快选）
- **WHEN** 用户点击记一笔单行融合条中的「备注...」唤起系统输入法
- **THEN** 系统键盘上方平滑展开轻玻璃输入浮条，包含默认聚焦的「备注」主行、可选的「商户 / 交易方（选填）」辅行及本地高频最近商户快选胶囊；默认不展开时不占 2 秒速记空间，填写并收起后摘要回显至单行条，保存后首页第一行展示 `分类 · 商户`、第二行展示 `支付方式 · 备注`

### Requirement: 账单图片附件本地压缩与三层展示策略
The client application SHALL support attaching multiple general images (such as meal photos, lifestyle shots, or receipts) to a bill by compressing and caching them into app-local sandbox storage as `media_assets` (`usage_type = 'bill_attachment'`, `upload_status = 'pending'`) linked via `bill_attachments`, and MUST render them across three tiers without inflating list row height.

#### Scenario: 三层图片展示与灯箱预览
- **WHEN** 一笔账单关联了 1 张或多张本地图片
- **THEN** 明细列表副行仅展示极轻张数角标（如 `图2`）；记一笔页在有图时才浮现可删可添的圆角缩略图条（无图零占位）；半屏详情抽屉底部以 `1:1` 居中裁切横向画廊展示，点击任意缩略图可进入支持缩放与左右切换的原比例全屏灯箱预览

#### Scenario: 本地压缩并计算 SHA-256 摘要
- **WHEN** 用户从相册或本地文件为账单选择图片
- **THEN** 客户端在写入沙盒目录前压缩图片为 WebP/JPEG，计算文件内容 `sha256`、文件大小与像素宽高并落库 `media_assets`
