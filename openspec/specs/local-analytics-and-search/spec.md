# local-analytics-and-search Specification

## Purpose

定义 100% 基于客户端本地数据库实时计算的统计分析（按月/按年、KPI、趋势柱图、分类环形图、分类排行与分类下钻）及多条件本地实时搜索与汇总能力。

## Requirements

### Requirement: 本地实时月度与年度统计聚合
The client application SHALL compute all analytics locally from non-deleted bills of the active book, supporting `按月`/`按年` period switching, arbitrary month/year navigation, and `支出`/`收入` type switching, rendering a 3-cell KPI card (total amount, daily or monthly average, bill count), a trend bar chart, a category donut chart, and a descending category leaderboard.

#### Scenario: 按月统计与点击柱体查看浮标
- **WHEN** 用户在统计页选择「按月」与「支出」并点击趋势柱状图中的某一日柱体
- **THEN** 页面基于本地数据库展示当月总支出、日均支出与总笔数，趋势图高亮所选日期柱体并浮标显示该日精确金额

#### Scenario: 按年统计切换
- **WHEN** 用户将统计维度从「按月」切换为「按年」
- **THEN** 趋势柱图切换为所选年份 1 月至 12 月共 12 根月度柱体，KPI 均值切换为月均金额，分类环形图与排行同步重算为全年汇总

### Requirement: 统计分类排行榜下钻明细
The client application SHALL allow users to tap any category item in the analytics leaderboard to drill down into all bills belonging to that category within the currently selected book, period, and transaction type.

#### Scenario: 下钻查看分类明细并编辑或删除
- **WHEN** 用户点击统计排行中的「餐饮」项进入分类明细页，并在该页修改或删除其中一笔账单后返回统计页
- **THEN** 分类明细页仅展示该周期内属于「餐饮」的账单列表与笔数汇总，返回统计页时 KPI、趋势柱图、环形图与排行自动实时刷新

### Requirement: 本地多条件实时搜索与结果汇总
The client application SHALL provide an offline full-book search page accessible from the top bar that matches bills in real time across remark, merchant, category name, and payment method name, supports filtering by transaction type (`全部`/`支出`/`收入`) and payment method, and displays live hit count and total expense/income summary.

#### Scenario: 关键词与筛选胶囊组合搜索
- **WHEN** 用户在搜索页输入关键词（如“咖啡”或“瑞幸”）并选择支付方式筛选胶囊（如“微信”）
- **THEN** 列表实时返回当前账本中匹配备注、商户、分类或支付方式且符合筛选条件的账单，顶部实时汇总命中笔数、支出合计与收入合计，点击结果项可打开半屏详情抽屉
