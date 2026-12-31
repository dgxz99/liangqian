# app-shell-and-theme Specification

## Purpose

定义两钱客户端现代轻磨砂（悬浮玻璃）视觉体系、多主题与浅深色自适应能力、渲染性能护栏、极简三项悬浮底栏导航架构以及无同步噪点的个人中心交互规范。

## Requirements

### Requirement: 现代液态玻璃主题矩阵、品牌色不变性与等宽数字排版
The client application SHALL implement the finalized `docs/DESIGN.md` iOS Glassic / Liquid Glass design system with light, dark, and system-following appearance modes across 4 accent color themes (8 complete visual variants defaulting to sea-salt celadon `#0D9488` light / `#2DD4BF` dark), preserve the sea-salt celadon + warm gold dual-coin brand logo invariant across all themes, and MUST enforce tabular figures for all monetary amounts, dates, and statistical metrics.

#### Scenario: 通过外观与主题真毛玻璃抽屉切换强调色与浅深色模式
- **WHEN** 用户在「我的 -> 外观与主题」打开真毛玻璃抽屉并切换浅色/深色/跟随系统模式，或单行四列选择海盐青瓷、清爽蓝、柔和琥珀、极简炭黑任一强调色
- **THEN** 氛围微光画布、镜面玻璃卡、预算条、悬浮底栏液态透镜与中央 `+` 玻璃球立即切换并持久化至本地偏好（双钱品牌 Logo 保持原色），重启应用后保持生效

#### Scenario: 等宽数字对齐
- **WHEN** 应用展示月度汇总金额、账单流水金额、交易时间与统计 KPI 数值
- **THEN** 所有数字文本启用等宽数字特性（tabular figures），确保同列金额小数点与位数竖向对齐

### Requirement: 悬浮毛玻璃渲染性能护栏与现代浮层反馈
The client application SHALL restrict real backdrop blur (`BackdropFilter`) to at most 1–2 static or floating chrome layers per screen (such as the floating bottom navigation capsule, top floating island toast, single-layer modal bottom sheets, crisp confirmation dialogs, and lightbox action bar) and MUST NOT apply `BackdropFilter` to individual items inside scrollable bill, category grid, or analytics lists.

#### Scenario: 长流水列表滚动渲染与现代浮层提示
- **WHEN** 明细首页或搜索结果页渲染多日分组账单卡片列表，或弹出操作反馈与确认提示
- **THEN** 列表卡片使用对角半透明渐变表面与左上折光高光边呈现统一玻璃质感且不包含 `BackdropFilter`；反馈提示以顶部浮岛式现代 Toast 呈现，选择器与设置抽屉采用单层真毛玻璃无盒套盒结构

### Requirement: 极简三项悬浮底栏与顶栏导航壳
The client application SHALL provide a floating pill bottom navigation bar with exactly 3 symmetric items (`明细`, centered accent `+` quick-entry action, `统计`) and a minimalist top bar containing a left book-switcher capsule and right local-search and profile-avatar buttons, with zero sync-status badges or banners in daily views.

#### Scenario: 主导航一跳直达
- **WHEN** 用户在主界面分别点击底栏「明细」、「+」与「统计」，或点击顶栏账本胶囊、搜索图标与个人头像
- **THEN** 分别切换至明细首页、打开「记一笔」全屏记账页、切换至统计页、弹出账本快切抽屉、打开本地搜索页与进入「我的」个人中心

#### Scenario: 零同步状态噪点与移动端视口自适应
- **WHEN** 用户在不同尺寸与分辨率的现代手机竖屏（含窄屏、1.5K/2K 高分屏及高刷新率屏幕）下浏览日常页面
- **THEN** 顶栏、头像与「我的」页面不展示任何同步红点、云朵状态或同步横幅，且界面遵循安全区（edge-to-edge）并保持清晰不溢出

### Requirement: 「我的」个人中心、资料编辑与纯邮箱账号安全体系
The client application SHALL provide a crisp personal center (`账本与共享`、`分类管理`、`支付方式`、`导入/导出`、`外观与主题`、`关于两钱`, plus signed-in `退出登录` and guest `登录 / 注册` entry), a profile edit page with `账号与安全`, and full email-based auth and security screens (login/register with guest entry, reset password, account security with single-layer change-password sheet, and irreversible account deletion) backed by a pluggable local preview session seam.

#### Scenario: 编辑本地个人资料并持久化
- **WHEN** 用户在「我的」点击顶部资料卡进入个人资料编辑页，修改本地昵称、个人简介或性别并点击右上角「保存」
- **THEN** 修改立即保存到本地偏好并在头像与资料卡实时更新，不触发网络登录流程

#### Scenario: 邮箱注册登录、单层抽屉改密与注销账号全链路
- **WHEN** 游客从「我的」进入登录/注册页完成邮箱验证码注册或登录，再经由「个人资料 -> 账号与安全」使用单层抽屉修改密码、退出其他设备、退出登录或完成邮箱验证与勾选确认后永久注销账号
- **THEN** 已登录态下「我的」展示底部「退出登录」、「个人资料」展示脱敏邮箱，改密/重置密码/退出其他设备递增 `tokenVersion`，退出或注销后平滑切回游客态且本地账单数据完好保留
