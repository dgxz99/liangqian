---
name: "两钱 LIANGQIAN — iOS Glassic / Liquid Glass Design System"
version: "v9 (Finalized)"
stitch_project: "https://stitch.google.com/projects/5530832812350196"
stitch_project_id: "5530832812350196"
description: "Modern iOS Glassic / Liquid Glass personal finance design system across 4 accent themes × Light/Dark modes (8 theme variants), anchored in Sea-Salt Celadon (#0D9488 / #2DD4BF) and Warm Gold (#D97706) with high-contrast tabular numerals and performance-first glass rendering."
---

# 两钱（LIANGQIAN）设计系统规范（`DESIGN.md`）

> **状态**：已定稿（24 屏高保真视觉与 8 套主题矩阵均已在 Google Stitch 验收通过）  
> **Stitch 在线画布**：https://stitch.google.com/projects/5530832812350196 （Project ID: `5530832812350196`）  
> **配套业务与交互基线**：[UI与交互设计规范.md](UI与交互设计规范.md)  
> **品牌矢量资产（唯一保留海盐青瓷双钱色）**：[logo-light.svg](../assets/logo/logo-light.svg) · [logo-dark.svg](../assets/logo/logo-dark.svg) · [logo-mark.svg](../assets/logo/logo-mark.svg)

---

## 1. Overview & Performance-First Glassic Philosophy

**两钱（LIANGQIAN）** 是一款克制、温润、高性能的本地优先（Local-First）移动端记账 App。整体视觉采用现代 **iOS Glassic / Liquid Glass（轻液态玻璃）** 体系：柔和氛围微光画布 + 对角镜面光泽半透明卡片 + 左上晶莹折光内高光（Specular Rim）+ 高对比等宽数字（`tabular-nums`）。

### 高性能渲染铁律（适配 1.5K/2K + 90Hz/120Hz，保障二期自动记账浮卡毫秒级秒开）
- **允许使用真高斯模糊（`BackdropFilter` / `backdrop-filter: blur(24px) saturate(180%)`）——同屏严格收敛至 1~2 处静态/悬浮层**：
  - 底部对称 3 项悬浮液态玻璃胶囊（`明细 | + | 统计`）
  - 顶部浮岛式现代 Toast（如「已删除账单 · 撤销」）
  - 底部半屏毛玻璃抽屉（双列年月滚轮、外观与主题、新建/编辑分类、新建/编辑支付方式、账单半屏详情）
  - 极简二次确认弹窗与二期自动记账快捷确认浮卡
- **禁止使用 `BackdropFilter`**：
  - `ListView` / `SliverList` 长滚动账单流水卡片、月度汇总卡、KPI 三格卡、图表卡片、4 列分类网格与设置分组，全部通过**对角微透实色渐变 + 左上细高光折光边 + 轻主题色柔影**呈现统一的 Glassic 玻璃质感，避免逐项模糊拖累帧率与发热。

---

## 2. Colors & 8-Variant Theme Matrix (4 Accent Themes × Light / Dark)

### 2.1 品牌色与不可变约束
- **Brand Logo Invariant**：无论用户切换哪一套强调色或深浅模式，双钱叠透矢量 Logo（`assets/logo/logo-mark.svg`）**始终保留海盐青瓷（`#0D9488`/`#2DD4BF`）+ 暖金（`#D97706`/`#FBBF24`）原色**；仅画布微光、玻璃阴影、主强调色、预算条、悬浮底栏液态透镜与中央 `+` 玻璃球随所选主题切换。

```yaml
colors:
  sea-salt-celadon: "#0D9488"
  celadon-glow: "#2DD4BF"
  warm-gold: "#D97706"
  warm-gold-soft: "#FBBF24"
  accent-blue: "#2563EB"
  accent-blue-dark: "#4F83FF"
  accent-amber: "#C7882B"
  accent-amber-dark: "#E2A84B"
  accent-charcoal: "#1F2937"
  accent-charcoal-dark: "#E5E7EB"
  wechat-green: "#07C160"
  alipay-blue: "#1677FF"
  bank-amber: "#D97706"
  cat-food: "#EA580C"
  cat-transport: "#2563EB"
  cat-fresh: "#059669"
  cat-shopping: "#DB2777"
  cat-housing: "#0D9488"
  cat-entertainment: "#7C3AED"
  cat-medical: "#DC2626"
  cat-fashion: "#8B5CF6"
  cat-social: "#E11D48"
  cat-income: "#0D9488"
  light:
    primary: "#00685F"
    on-primary: "#FFFFFF"
    primary-container: "#008378"
    on-primary-container: "#F4FFFC"
    error: "#BA1A1A"
    on-error: "#FFFFFF"
    background: "#F5FAF8"
    on-background: "#171D1C"
    surface: "#F5FAF8"
    on-surface: "#171D1C"
    on-surface-variant: "#3D4947"
    outline: "#6D7A77"
    outline-variant: "#BCC9C6"
  dark:
    primary: "#2DD4BF"
    on-primary: "#042F2E"
    primary-container: "#14B8A6"
    on-primary-container: "#F3F7F6"
    error: "#F87171"
    on-error: "#690005"
    background: "#0C0E14"
    on-background: "#F3F7F6"
    surface: "#0C0E14"
    on-surface: "#F3F7F6"
    on-surface-variant: "#94A3B8"
    outline: "#64748B"
    outline-variant: "#334155"
```

### 2.2 4 套强调色 × 浅/深色 = 8 套完整主题矩阵（1:1 映射 `ThemeExtension<LiangqianThemeTokens>`）

| 主题变体 (Theme Variant) | 主色 Accent | 画布基底 Canvas Base | 氛围微光 Ambient Mesh Glows | 镜面玻璃卡 Specular Card | 折光边与内高光 Rim & Border | 悬浮底栏选中透镜 Active Lens Pill | 中央 `+` 玻璃球 Orb Gradient |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| **1. 海盐青瓷 · Light（默认）** | `#0D9488` | `#DDF0EC → #EAF5F7 → #E4F0F5` | 青瓷 `rgba(94,234,212,0.28)` · 冰蓝 `rgba(147,197,253,0.20)` · 暖金 `rgba(253,230,138,0.20)` | `135deg rgba(255,255,255,0.82) → 0.46 → 0.70` | 边 `rgba(255,255,255,0.76)` · 内光 `rgba(255,255,255,0.96)` | `rgba(255,255,255,0.88) → rgba(212,245,239,0.70)` · 字 `#00685F` | `#2DD4BF → #0D9488 → #00685F` |
| **2. 海盐青瓷 · Dark** | `#2DD4BF` | `#0C0E14 → #0F141D → #111820` | 青瓷 `rgba(45,212,191,0.14)` · 冰蓝 `rgba(96,165,250,0.08)` · 暖金 `rgba(251,191,36,0.07)` | `135deg rgba(34,42,54,0.72) → rgba(20,25,34,0.58) → rgba(28,36,46,0.66)` | 边 `rgba(255,255,255,0.10)` · 内光 `rgba(255,255,255,0.18)` | `rgba(45,212,191,0.22) → rgba(20,184,166,0.12)` · 字 `#2DD4BF` | `#2DD4BF → #14B8A6 → #0D9488` |
| **3. 清爽蓝 · Light** | `#2563EB` | `#E2ECFA → #EDF4FC → #E8EFFA` | 柔蓝 `rgba(96,165,250,0.24)` · 靛青 `rgba(129,140,248,0.14)` · 冰蓝 `rgba(147,197,253,0.20)` | `135deg rgba(255,255,255,0.84) → 0.48 → 0.72` (蓝调柔影 `rgba(37,99,235,0.12)`) | 边 `rgba(255,255,255,0.78)` · 内光 `rgba(255,255,255,0.96)` | `rgba(255,255,255,0.90) → rgba(219,234,254,0.74)` · 字 `#2563EB` | `#60A5FA → #3B82F6 → #1D4ED8` |
| **4. 清爽蓝 · Dark** | `#4F83FF` | `#0C0E14 → #0F1420 → #111827` | 冰蓝 `rgba(79,131,255,0.15)` · 靛紫 `rgba(129,140,248,0.09)` · 浅天蓝 `rgba(56,189,248,0.07)` | `135deg rgba(32,40,56,0.72) → rgba(19,24,36,0.58) → rgba(26,34,48,0.66)` | 边 `rgba(255,255,255,0.10)` · 内光 `rgba(255,255,255,0.18)` | `rgba(79,131,255,0.22) → rgba(37,99,235,0.12)` · 字 `#60A5FA` | `#60A5FA → #4F83FF → #2563EB` |
| **5. 柔和琥珀 · Light** | `#C7882B` | `#F6EFE2 → #FBF7EF → #F4ECE0` | 琥珀 `rgba(245,158,11,0.18)` · 暖杏 `rgba(253,230,138,0.24)` · 蜜金 `rgba(251,191,36,0.16)` | `135deg rgba(255,255,255,0.84) → 0.48 → 0.72` (暖金柔影 `rgba(199,136,43,0.13)`) | 边 `rgba(255,255,255,0.80)` · 内光 `rgba(255,255,255,0.96)` | `rgba(255,255,255,0.92) → rgba(254,243,199,0.76)` · 字 `#A86D1C` | `#E5B054 → #D99B38 → #A86D1C` |
| **6. 柔和琥珀 · Dark** | `#E2A84B` | `#0E0D0B → #15130F → #181510` | 暖金 `rgba(226,168,75,0.14)` · 琥珀 `rgba(217,119,6,0.09)` · 浅香槟 `rgba(253,230,138,0.06)` | `135deg rgba(44,38,30,0.72) → rgba(26,23,18,0.58) → rgba(36,31,24,0.66)` | 边 `rgba(255,255,255,0.10)` · 内光 `rgba(255,248,235,0.18)` | `rgba(226,168,75,0.22) → rgba(199,136,43,0.12)` · 字 `#E2A84B` | `#F3C16E → #E2A84B → #B8761D` |
| **7. 极简炭黑 · Light** | `#1F2937` | `#E9EDF2 → #F3F5F8 → #ECEFF4` | 银灰蓝 `rgba(148,163,184,0.18)` · 白雾 `rgba(255,255,255,0.55)` · 冷霜 `rgba(203,213,225,0.20)` | `135deg rgba(255,255,255,0.86) → 0.50 → 0.74` (中性影 `rgba(15,23,42,0.10)`) | 边 `rgba(255,255,255,0.82)` · 内光 `rgba(255,255,255,0.98)` | `rgba(255,255,255,0.94) → rgba(226,232,240,0.76)` · 字 `#111827` | `#4B5563 → #26303D → #111827` |
| **8. 极简炭黑 · Dark** | `#E5E7EB` | `#0B0C0F → #111318 → #14171D` | 银雾 `rgba(226,232,240,0.09)` · 冷灰 `rgba(148,163,184,0.08)` · 极淡白光 `rgba(255,255,255,0.04)` | `135deg rgba(36,39,46,0.72) → rgba(21,23,28,0.60) → rgba(29,32,38,0.68)` | 边 `rgba(255,255,255,0.11)` · 内光 `rgba(255,255,255,0.18)` | `rgba(229,231,235,0.16) → rgba(148,163,184,0.10)` · 字 `#F3F4F6` | `#E5E7EB → #CBD5E1 → #94A3B8`（暗色 `+` 图标 `#111827`） |

### 2.3 深色模式文字对比度与 8 组分类语义色前景
- **主文字 / 金额**：`#F3F7F6`（`tabular-nums`，对比度 > 14:1）
- **次级文字**：`#94A3B8`（日期、支付渠道、副行备注）
- **弱辅助文字**：`#64748B`（时间戳、占位符、分割线）
- **深色模式分类前景（搭配 `14%–16%` 对应色微透玻璃底）**：
  - `orange (餐饮)` `#FB923C` · `blue (交通/通讯)` `#60A5FA` · `emerald (生鲜)` `#34D399` · `rose (购物/人情)` `#F472B6` / `#FB7185` · `teal (居家/收入)` `#2DD4BF` · `violet (娱乐/服饰)` `#A78BFA` / `#C084FC` · `amber (学习)` `#FBBF24` · `slate (其他)` `#94A3B8` · `medical` `#F87171`

### 2.4 跨 8 套主题预算状态色规范（正常 / 预警 / 超支 · 对齐 `24`）
禁止使用过暗或刺眼的死血红（如 `#B91C1C`），全站 4 套强调色 × 浅/深色统一采用以下通透玻璃状态色：

| 预算状态 | 浅色模式（4 套主题通用） | 深色模式（4 套主题通用） | 数值与展示保护 |
| :--- | :--- | :--- | :--- |
| **正常态（`< 80%`）** | 跟随当前主题强调色渐变 | 跟随当前主题深色强调色渐变 | 徽章展示 `预算已用 XX%` |
| **预警态（`80% ~ 100%`）** | 暖橘渐变 `#F59E0B → #EA580C`（**柔和琥珀**主题下偏暖橘红 `#EA580C`，避免与琥珀主色 `#C7882B` 撞色） | 柔亮暖橘 `#FBBF24 → #FB923C` | 徽章底 `rgba(234,88,12,0.10)` / 深色 `0.16` |
| **超支态（`> 100%`）** | **珊瑚玫红（Soft Coral Rose）**：进度条 `#FB7185 → #E11D48`；徽章底 `rgba(225,29,72,0.10)` + 细边 `rgba(225,29,72,0.20)` + 文字 `#BE123C` | **透亮珊瑚粉**：进度条 `#FDA4AF → #FB7185`；徽章底 `rgba(251,113,133,0.16)` + 细边 `rgba(251,113,133,0.28)` + 文字 `#FDA4AF` | 百分比超过 `999%` 时徽章封顶显示 **`已超支 999%+ >`**，防止撑爆胶囊 |

---

## 3. Typography, Spacing, Shapes & Motion

- **等宽数字强制要求**：所有金额、日期、统计指标、时间戳在 Flutter 中必须启用 `FontFeature.tabularFigures()`，确保纵向严格对齐。

```yaml
typography:
  display-lg:        { fontSize: 36px, fontWeight: 700, lineHeight: 42px, letterSpacing: -0.75px }
  display-lg-mobile: { fontSize: 30px, fontWeight: 700, lineHeight: 36px, letterSpacing: -0.5px }
  headline-lg:       { fontSize: 24px, fontWeight: 700, lineHeight: 30px, letterSpacing: -0.25px }
  headline-md:       { fontSize: 20px, fontWeight: 600, lineHeight: 26px, letterSpacing: -0.2px }
  title-md:          { fontSize: 16px, fontWeight: 600, lineHeight: 22px }
  body-md:           { fontSize: 14px, fontWeight: 400, lineHeight: 20px }
  body-sm:           { fontSize: 12px, fontWeight: 500, lineHeight: 16px }
  label-lg:          { fontSize: 14px, fontWeight: 600, lineHeight: 18px }
  label-sm:          { fontSize: 12px, fontWeight: 600, lineHeight: 14px, letterSpacing: 0.2px }
  mono-md:           { fontSize: 14px, fontWeight: 500, lineHeight: 18px }

spacing:
  gutter-xs: 4px
  gutter-sm: 8px
  gutter-md: 12px
  gutter-lg: 16px
  gutter-xl: 24px
  section: 20px
  page-margin: 16px
  dock-clearance: 90px

rounded:
  sm: 8px
  DEFAULT: 12px
  md: 16px
  lg: 20px
  xl: 26px
  drawer-top: 28px
  full: 9999px

motion:
  state-change:  { duration: 100ms, timingFunction: ease-out }
  surface-enter: { duration: 260ms, timingFunction: cubic-bezier(0.22, 1, 0.36, 1) }
  surface-exit:  { duration: 160ms, timingFunction: cubic-bezier(0.4, 0, 1, 1) }
```

---

## 4. Core Page & Interaction Specifications (Finalized v9)

### 4.1 明细首页（`01` / `15` / `18`–`20`）
- **顶栏**：左置账本胶囊（品牌双钱微标 + 账本名 + 下拉箭头），右置搜索圆钮与头像圆钮。
- **一体化月度汇总玻璃卡**：`< 2026年12月 ⌄ >` 内嵌于卡片顶部左侧（**不单独悬空成孤立白胶囊**），与右上角 `预算已用 65%` 徽章同基线对齐；下方大号等宽本月支出、并排收入/结余与底部预算进度条。
- **按日分组流水（备注方案 1 + 弹性防溢出）**：
  - **第一行主标题**：`分类名`（若有商户则 `分类 · 商户名`）+ 有图时紧跟极轻 `图N` 角标。
  - **第二行副标题（`Row` + `Expanded` / `ConstrainedBox` 单行省略，绝不撑高行高）**：
    - 全站支付方式简称统一为 **`微信`**、**`支付宝`**、**`银行卡`**、**`招商信用卡`** 等（禁止冗长的 `微信支付`）。
    - **有备注时**：`[支付图标 + 支付名]` 限宽 `max-width: 88px`（共享账本 `68px`）单行 `ellipsis` + `·` + 备注占剩余弹性空间单行 `ellipsis`。
    - **无备注时**：支付方式放开限宽占满剩余空间，长卡名完整展示且保持与有备注行完全一致的行高。
    - **右侧金额与时间列**：严格不收缩（`flex-shrink: 0`），绝不被左侧文本挤压。
- **底部悬浮液态透镜底栏**：对称 3 项（`明细 | + | 统计`），距视口底边 `16px`（叠加安全区 `SafeArea`）。

### 4.2 极速记一笔（`02` / `16`）
- **分类网格**：**4 列**大圆角语义色玻璃块，随用户自定义分类数量自适应滚动，末尾带虚线框 `管理` 入口。
- **方案 A 单行极简融合输入条（高度 `48px`，紧贴键盘上方）**：
  - 左侧：支付方式轻玻璃胶囊（`16px` 图标 + `12px` 字 + `max-width: 112px`，**2~5 字如 `微信`、`银行卡`、`招商信用卡` 完整展示不截断**，>5 字单行省略）。
  - 右侧：一体化通透玻璃框，左为 `备注...`，右为大号等宽实时金额 **`¥42.50`**（**严禁在金额上方叠加极小灰字算式**，算式实时求值出结果），最右为 `📷` 图片按钮。
  - **输入法展开态（备注 + 选填商户）**：点击 `备注...` 唤起系统输入法时，在系统键盘上方平滑展开轻玻璃输入浮条——包含默认聚焦的 **`备注`** 主行、可选的 **`商户 / 交易方（选填）`** 辅行，以及本地 SQLite 高频最近商户快选胶囊（点选即填，零占位干扰默认 2 秒速记）；收起键盘后自动回显摘要至单行条（如 `瑞幸咖啡 · 生椰拿铁少冰`），保存后首页第一行呈现 `分类 · 商户`、第二行呈现 `支付方式 · 备注`。
- **经典高频单手 4×4 键盘（取消低频「再记一笔」）**：
  ```
  7  |  8  |  9  |  📅 今天（选非今天时显示 12/28）
  4  |  5  |  6  |  +
  1  |  2  |  3  |  -
  .  |  0  |  ⌫  |  完成（含未求值算式时临时变为 =）
  ```

### 4.3 本地统计（`03` / `17`）与「我的」（`04` / `07`）
- **本地统计**：`按月/按年` + `YYYY年M月` + `支出/收入`；KPI 三格卡；圆角趋势柱状图（选中柱体上方浮标严格水平居中锚定柱顶）；语义色分类环形图与降序排行榜。
- **「我的」个人中心**：
  - 顶部极简资料卡（带 `>` 进入 `13 个人资料编辑`）；
  - 第一组拆分为清晰 4 行：**`账本与共享`**、**`分类管理`**、**`支付方式`**、**`导入/导出`**；
  - 第二组收敛为 2 行：**`外观与主题（浅色 · 海盐青瓷 >）`**（点击弹出 `07 外观与主题真毛玻璃抽屉`，仅包含 `外观模式（浅色/深色/跟随系统）` 与 `主题强调色` 四色圆点，切换时整屏与抽屉实时变色预览，**不附加冗余预算条**）、**`关于两钱`**；一期隐藏「预算提醒 / 自动记账」等二期入口。

### 4.4 共享账本与归属人展示（`09` / `10` / `11`）
- **个人账本零干扰**：完全隐藏记录人元素。
- **共享账本列表（`11` 背景）**：副行格式 `[成员名 max-w:52px ellipsis] · [支付图标+支付名 max-w:68px ellipsis] · 备注(flex-1 ellipsis)`。
- **账单半屏详情抽屉（`11` 共享 / `24` 个人）**：
  - **顶行**：双色分类图标 + 主标 `分类 · 商户名`（无商户时仅显示 `分类`）+ 副标 `支出/收入 · 账本名`；右侧等宽金额必须配合 `FittedBox` / 动态字号防超长金额（如 9 位数）挤压左侧；
  - **中段元信息卡**：必须包裹在**微透内嵌圆角分组卡**（`rounded-2xl` + 轻玻璃底 + `1px` 细边 + 行间 `0.5px` 极淡分割线）中，禁止裸排在抽屉底板上；共享账本首行展示只读 `记录人`（`max-width + ellipsis` 安全截断，历史退出/注销成员展示 `已注销用户#A3F2`），个人账本隐藏 `记录人` 行；有图时下方呈现 `1:1` 圆角图片画廊；
  - **底部操作双按钮**：左侧 `删除` 采用柔和淡玫红轻玻璃底（浅色 `rgba(225,29,72,0.09)` + 细边 `rgba(225,29,72,0.18)` + 文字 `#BE123C`；深色 `rgba(251,113,133,0.14)` + 文字 `#FDA4AF`，禁止使用刺眼纯白实心底），右侧 `编辑` 采用主题液态玻璃主色按钮。
- **编辑他人账单态**：进入 `02` 编辑他人账单时，顶部浮现极轻只读提示胶囊 `由 <成员名> 记录`（新建记一笔时不展示）。
- **成员与邀请页（`10`）**：角色徽章（`所有者 / 管理员 / 普通成员`）、超长昵称省略保护、历史归档折叠行、二维码 + 高熵等宽邀请口令。

### 4.5 登录与个人资料（`12` / `13`）
- **纯邮箱账号体系**：全站仅使用邮箱登录/注册（邮箱 + 6 位验证码 / 密码登录切换），移除所有手机号输入与展示；`13 个人资料编辑` 中「账号与安全」同步展示脱敏邮箱（`lin***@example.com >`）。
- **登录页极简游客入口**：`12 登录与注册` 不设左上角 `×` 关闭按钮，顶部双钱 Logo 与标语自然居中，登录卡片下方放置克制的 **`游客进入 >`** 轻入口（无冗长解释句）。

### 4.6 自定义分类与支付方式抽屉（`08` / `14`）
- **不做独立图标库页面**：新建/编辑分类（`08`）与新建/编辑支付方式（`14`）均通过真毛玻璃半屏抽屉承载，内嵌实时预览块 + 名称输入 + 8 组语义色圆点板 + **5 列纯图标网格（严禁在图标下方堆砌文字标签）**；支付方式抽屉额外附带 `设为默认支付方式` 开关。

### 4.7 新建账本玻璃抽屉（`21`）与账本封面规则（`09` / `21`）
- 从 `09 账本管理` 点 `+ 新建账本` 拉起真毛玻璃半屏抽屉（与 `08` / `14` 同心智，无需跳转整页）：
  - **封面预览、选图标与上传图片（单抽屉内切页，对齐 `account_books.cover_asset_id`）**：
    - 名称行左侧 `48×48` 圆角封面预览块右下角带海盐青瓷小编辑（画笔）圆标，下方直接衔接单行 8 组封面色圆点（**不在主抽屉外露多余按钮**）；
    - 点击封面预览块后**不弹出第 2 层抽屉**，而是在**同一个毛玻璃底部抽屉内平滑原地切页**（Flutter 使用 `AnimatedSize` 过渡抽屉高度 + `AnimatedSwitcher` / 横滑切换至带 `< 返回` 的「选择封面」子视图）；
    - 「选择封面」子视图上方为 5 列纯图标网格，底部直接平铺 **`相册选择`** | **`拍照`** 两枚轻玻璃按钮（已传自定义图时支持恢复默认图标），点击直调系统原生相册 / 相机，选图后 `1:1` 圆角裁切上传并绑定 `cover_asset_id`；
    - 展示回退：`09 账本管理` 卡片左侧（`44×44`）与首页顶栏账本胶囊（`20×20`）优先渲染自定义封面图，未上传时回退为「封面色 + 图标」（默认账本展示双钱微标）；
  - **表单校验克制**：初次打开抽屉时名称输入框保持清爽默认态，仅在用户点击「创建账本」为空或输入后主动清空时才触发红框与提示文字；
  - **账本类型（显式二选一）**：轻玻璃分段胶囊 **`个人账本`** / **`共享账本`**（创建时即可自由直选，建后亦可在账本管理互转）；
  - **初始化方式（三选一）**：轻玻璃三段胶囊 **`场景模板`** / **`复制已有`** / **`空白账本`**；选「场景模板」时展开 2×2 玻璃卡片（对齐 `book_templates.dart` 内置的 `日常 / 家庭 / 旅行 / 宠物` 4 套模板），选「复制已有」时展示已有账本单选列表，选「空白账本」时收起零占位；
  - **底部主按钮**：全宽海盐青瓷液态玻璃 **`创建账本`**。

### 4.8 移动端三层浮层与弹窗分级规范
严格遵循现代 iOS Liquid Glass 交互层次，按打断权重与单手可达性区分三类浮层，禁止混用：
1. **底部毛玻璃抽屉（Bottom Sheet，主力 ~75%）**：贴底滑出、`28px` 顶圆角 + 抓手条、支持下拉关闭，承载所有**选择、编辑、表单与详情**（年月滚轮 `05`、外观主题 `07`、新建分类 `08`、账单详情 `11` / `24`、新建支付方式 `14`、新建账本 `21`、一体化日期时间 `22` / `23`）。
   - **严禁多层抽屉嵌套（Anti-Stacking Rule）**：同屏最多只允许存在 **1 层** 底部毛玻璃抽屉，禁止出现“抽屉叠抽屉再叠相册/拍照抽屉”或“日期抽屉上再叠 Material 圆形时钟弹窗”的多层暗遮罩发灰与多抓手条堆叠；若抽屉内存在二级选择（如新建账本选封面、日期抽屉切年月或选时刻），统一采用**单抽屉内原地切页（Sheet-in-Sheet，`AnimatedSize` + `< 返回`）**，且相册/拍照直接平铺为子视图底部双按钮直调系统能力。
2. **独立悬浮确认弹窗（Alert Dialog，~10%）**：四周/底边留间距的独立圆角玻璃卡（居中或像 `06` 那样偏下悬浮兼顾大屏单手操作），**仅用于高危不可逆二次确认**（删除账本、撤销导入、移出成员、退出共享），绝不承载复杂表单。
3. **顶部浮岛（Floating Island Toast / Action Card，~15%）**：悬于顶部安全区下方，不遮挡底部操作栏与键盘，用于轻反馈与快捷确认（如 `05` 的 `已删除账单 · 撤销` 3 秒自动消失浮岛、`06` 二期自动记账识别浮卡）。

### 4.9 一体化日期与时间选择抽屉（`22` / `23`）
- **彻底弃用 Android Material 12 小时制圆形模拟时钟弹窗**，在唯一 1 层真毛玻璃底部抽屉内完成全部日期与时刻选择：
  - **对称极简顶栏**：左纯灰文字 `取消`（禁止给 `取消` 套突兀的白底方块）| 中 `选择时间` | 右主题色加粗 `确定`；
  - **快捷日期三胶囊**：`今天` | `昨天` | `前天`，满足高频补记 1 秒直达；
  - **年月快选**：月历左侧可点击轻玻璃胶囊 **`YYYY年M月 ⌄`**，点击后在**同一抽屉内原地切换为双列年月滚轮**（选完即回月历），右侧保留 `<` `>` 快速翻月；
  - **24 小时制时/分双列滚轮（`23`）**：抽屉底部一行 `时刻（24小时制）` + 可点时间胶囊（如 `🕒 15:20 >`），点击后在**同一抽屉内原地切出 `< 返回月历` + 24 小时制双列毛玻璃滚轮**（`00~23 时 | 00~59 分`，Flutter 使用 `CupertinoPicker` 实现，无上午/下午切换）。

---

## 5. 图标资产解耦与外部扩展规范（Icon Registry）

考虑到分类与支付方式图标**后续可由外部独立设计或替换**，Flutter 工程必须保持**图标资产与页面布局完全解耦**：

1. **系统通用控件图标**：统一使用 `forui`（`FIcons`）线性图标（顶栏、底栏、设置项、关闭、箭头、删除、复制等），轻量稳定。
2. **分类与支付方式图标（`iconKey` 注册表抽象）**：
   - 数据库仅存储字符串 `iconKey`（如 `food_coffee`、`pet_paw`、`pay_wechat`、`pay_credit_card`）与 `colorKey`，**不耦合具体图标实现方式**。
   - 客户端封装统一解析组件 `CategoryIconWidget(iconKey, colorKey, size)` 与 `PaymentIconWidget(iconKey, colorKey, size)`，通过注册表优先加载外部静态 SVG，缺失时优雅回退至内置默认双色/矢量图标集（如 `phosphor_flutter` Duotone 或内置轻量 SVG）。
3. **预留标准外部图标资产路径**：
   - 分类图标目录：`app/assets/icons/categories/<iconKey>.svg`
   - 支付方式图标目录：`app/assets/icons/payments/<iconKey>.svg`
   - 规范尺寸：统一 `24×24` viewBox、内留 `2px` 视觉安全边距，支持单色/双色 `currentColor` 染色（品牌色支付图标如微信/支付宝保留原色）。
   - **替换零成本**：后续外部提供成套精美图标后，仅需放入对应目录并更新注册表映射，**零布局变动、零数据库迁移、零交互重写**。

---

## 6. Stitch 24 屏完整索引（Project `5530832812350196`）

| 编号 | 页面名称 | Stitch 文件路径 | 核心验证点 |
| :--- | :--- | :--- | :--- |
| `01` | 明细首页（海盐青瓷默认） | `screens/ledger-home/LedgerHome.html` | 内嵌年月汇总卡、预算条、副行简称与备注截断、悬浮液态底栏 |
| `02` | 极速记一笔 | `screens/quick-entry/QuickEntry.html` | 4×3 双色分类、方案 A 单行融合（实测 5 字 `招商信用卡`）、`今天/⌫` 键盘 |
| `03` | 本地统计 | `screens/statistics/Statistics.html` | KPI 三格卡、居中浮标趋势柱图、分类环形图与排行榜 |
| `04` | 我的个人中心 | `screens/profile/Profile.html` | 拆分 `分类管理`/`支付方式`、`导入/导出`、一期收敛 |
| `05` | 年月滚轮抽屉 & 浮岛 Toast | `screens/overlay-picker-toast/OverlayPickerToast.html` | 顶部撤销浮岛 Toast + 单层真毛玻璃双列滚轮 |
| `06` | 自动记账浮卡 & 确认弹窗 | `screens/overlay-auto-confirm/OverlayAutoConfirm.html` | 二期秒开浮卡预留语言 + 危险操作确认弹窗 |
| `07` | 外观与主题玻璃抽屉 | `screens/overlay-appearance/OverlayAppearance.html` | 深浅切换 + 4 套强调色单行四列（实时整屏预览，无冗余预算条） |
| `08` | 分类管理 & 新建自定义分类 | `screens/category-custom/CategoryCustom.html` | 半屏毛玻璃抽屉 + 8 色板 + 分组 5 列纯图标网格 |
| `09` | 账本管理 | `screens/book-management/BookManagement.html` | 个人/共享账本玻璃卡片（演示图标封面 + 自定义上传封面图）、加入与新建 |
| `10` | 共享成员管理与邀请 | `screens/member-invite/MemberInvite.html` | 角色徽章、超长昵称省略保护、历史注销成员、二维码与口令 |
| `11` | 共享账本详情与归属展示 | `screens/shared-detail-edit/SharedDetailEdit.html` | 共享流水三段截断 + 详情抽屉只读记录人 + `1:1` 图片画廊 |
| `12` | 登录 / 注册 | `screens/auth-login/AuthLogin.html` | 纯邮箱登录/注册、无 `×` 关闭钮、底部克制 `游客进入 >` |
| `13` | 个人资料编辑 | `screens/profile-edit/ProfileEdit.html` | 头像更换、昵称、性别胶囊、个人简介、脱敏邮箱账号安全 |
| `14` | 支付方式管理 & 新建抽屉 | `screens/payment-custom/PaymentCustom.html` | 半屏毛玻璃抽屉 + 8 色板 + 5×3 纯图标网格 + 设为默认开关 |
| `15` | 深色模式 · 明细首页 | `screens/theme-dark-home/ThemeDarkHome.html` | `#0C0E14` + `#2DD4BF` 暗夜液态玻璃首页 |
| `16` | 深色模式 · 极速记一笔 | `screens/theme-dark-entry/ThemeDarkEntry.html` | 暗夜语义色分类与单行融合输入键盘 |
| `17` | 深色模式 · 本地统计 | `screens/theme-dark-stats/ThemeDarkStats.html` | 暗夜高对比 KPI、青瓷高亮柱图与环形图 |
| `18` | 清爽蓝主题 · 明细首页 | `screens/theme-blue-home/ThemeBlueHome.html` | `#2563EB` 冰川蓝雾画布（品牌双钱 Logo 保留原色） |
| `19` | 柔和琥珀主题 · 明细首页 | `screens/theme-amber-home/ThemeAmberHome.html` | `#C7882B` 香槟暖杏画布（品牌双钱 Logo 保留原色） |
| `20` | 极简炭黑主题 · 明细首页 | `screens/theme-charcoal-home/ThemeCharcoalHome.html` | `#1F2937` 霜白冷灰画布（品牌双钱 Logo 保留原色） |
| `21` | 新建账本玻璃抽屉 | `screens/book-create/BookCreate.html` | 单抽屉内原地切页选封面（纯图标网格 + 底部相册/拍照）+ 8 色板 + `个人/共享` + `模板/复制/空白` |
| `22` | 一体化日期与时间抽屉 | `screens/overlay-datetime-picker/OverlayDatetimePicker.html` | 纯灰取消 + `今天/昨天/前天` + `YYYY年M月 ⌄` 年月快选 + 7 列月历 + `24h` 时刻入口 |
| `23` | 24小时制时分滚轮切页 | `screens/overlay-time-wheel/OverlayTimeWheel.html` | 单抽屉原地切页 `< 返回月历` + 24h 双列毛玻璃滚轮（零 Material 圆形表盘） |
| `24` | 预算超支态与个人详情抽屉 | `screens/overlay-budget-overrun/OverlayBudgetOverrun.html` | 珊瑚玫红柔光超支条 + `999%+` 封顶 + 个人账本内嵌分组卡与淡玫红删除按钮 |
