# Spec Delta

## Purpose

定义两钱客户端现代轻磨砂（悬浮玻璃）视觉体系、多主题与浅深色自适应能力、渲染性能护栏、极简三项悬浮底栏导航架构以及无同步噪点的个人中心交互规范。

## ADDED Requirements

### Requirement: 现代轻磨砂主题矩阵与等宽数字排版
The client application SHALL implement the modern frosted glass design system with light, dark, and system-following appearance modes, 4 accent color themes defaulting to sea-salt celadon (`#0D9488` light / `#2DD4BF` dark), and MUST enforce tabular figures for all monetary amounts, dates, and statistical metrics.

#### Scenario: 切换强调色与浅深色模式
- **WHEN** 用户在「我的 -> 外观设置」中切换浅色/深色/跟随系统模式或选择海盐青瓷、清爽蓝、柔和琥珀、极简炭黑任一强调色
- **THEN** 画布微光背景、主按钮、选中胶囊、预算条与统计主色立即切换并持久化至本地偏好，重启应用后保持生效

#### Scenario: 等宽数字对齐
- **WHEN** 应用展示月度汇总金额、账单流水金额、交易时间与统计 KPI 数值
- **THEN** 所有数字文本启用等宽数字特性（tabular figures），确保同列金额小数点与位数竖向对齐

### Requirement: 悬浮毛玻璃渲染性能护栏
The client application SHALL restrict real backdrop blur (`BackdropFilter`) to static or floating chrome layers (such as the floating bottom navigation capsule, modal bottom sheets, and lightbox action bar) and MUST NOT apply `BackdropFilter` to individual items inside scrollable bill or analytics lists.

#### Scenario: 长流水列表滚动渲染
- **WHEN** 明细首页或搜索结果页渲染多日分组账单卡片列表
- **THEN** 列表卡片使用半透明实色表面与细描边呈现轻磨砂质感，不包含逐卡片 `BackdropFilter`，仅底部悬浮导航胶囊或弹出抽屉使用真实毛玻璃模糊

### Requirement: 极简三项悬浮底栏与顶栏导航壳
The client application SHALL provide a floating pill bottom navigation bar with exactly 3 symmetric items (`明细`, centered accent `+` quick-entry action, `统计`) and a minimalist top bar containing a left book-switcher capsule and right local-search and profile-avatar buttons, with zero sync-status badges or banners in daily views.

#### Scenario: 主导航一跳直达
- **WHEN** 用户在主界面分别点击底栏「明细」、「+」与「统计」，或点击顶栏账本胶囊、搜索图标与个人头像
- **THEN** 分别切换至明细首页、打开「记一笔」全屏记账页、切换至统计页、弹出账本快切抽屉、打开本地搜索页与进入「我的」个人中心

#### Scenario: 零同步状态噪点与移动端视口自适应
- **WHEN** 用户在不同尺寸与分辨率的现代手机竖屏（含窄屏、1.5K/2K 高分屏及高刷新率屏幕）下浏览日常页面
- **THEN** 顶栏、头像与「我的」页面不展示任何同步红点、云朵状态或同步横幅，且界面遵循安全区（edge-to-edge）并保持清晰不溢出

### Requirement: 「我的」个人中心本地模式闭环
The client application SHALL provide a personal center accessible from the top-right avatar containing local profile settings (nickname, bio, gender), entry points to book management, category/payment-method management, third-party bill import, appearance settings, and a restrained local-mode notice without broken cloud login or "coming soon" placeholders.

#### Scenario: 编辑本地个人资料并持久化
- **WHEN** 用户在「我的」页面修改本地昵称、个人简介或性别并保存
- **THEN** 修改立即保存到本地偏好并在头像与资料卡实时更新，不触发网络登录流程
