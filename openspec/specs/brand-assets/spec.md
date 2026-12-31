# brand-assets Specification

## Purpose

规范两钱（LIANGQIAN）仓库品牌矢量 Logo 资产的唯一保留集合，以及跨平台客户端应用图标与品牌界面的 Logo 资源接入行为，避免多套候选视觉资产混用。

## Requirements

### Requirement: 仓库品牌矢量 Logo 唯一集合收口
The repository SHALL retain only the default sea-salt celadon brand logo set (`logo-light.svg`, `logo-dark.svg`, and `logo-mark.svg`) under `assets/logo/`, and MUST remove all unused candidate logo variants (`logo-pine-*` and `logo-teal-white-*`).

#### Scenario: 检查仓库品牌 Logo 目录
- **WHEN** 开发者或构建流程检查仓库根目录下的 `assets/logo/` 目录
- **THEN** 目录内仅存在 `logo-light.svg`、`logo-dark.svg` 与 `logo-mark.svg` 三个矢量文件，不存在 `logo-pine-*` 或 `logo-teal-white-*` 文件

#### Scenario: 仓库文档与资产引用一致性
- **WHEN** 阅读项目 `README.md` 与 `docs/UI与交互设计规范.md` 中的品牌 Logo 链接
- **THEN** 所有引用的矢量文件路径均指向保留的三件套且文件可正常访问

### Requirement: 客户端品牌 Logo 资产与自适应展示
The client application SHALL bundle the retained sea-salt celadon logo assets (`logo-light.svg`, `logo-dark.svg`, and `logo-mark.svg`) and MUST select the matching light or dark logo asset according to the active appearance mode while deriving platform launcher icons from the same brand set.

#### Scenario: 浅色与深色模式下的品牌标识展示
- **WHEN** 客户端在品牌展示位（如关于页或本地账户引导区）渲染应用 Logo
- **THEN** 浅色模式下展示 `logo-light.svg`（或透明标志 `logo-mark.svg`），深色模式下展示 `logo-dark.svg`（或透明标志 `logo-mark.svg`）

#### Scenario: 平台启动图标一致性
- **WHEN** 客户端构建 Android 或 iOS 移动端应用包
- **THEN** 应用启动图标基于保留的海盐青瓷双钱叠透 Logo 资产生成（含适配 1.5K/2K 等现代高分屏的 `xxxhdpi` 与 Android 自适应图标），与仓库视觉基线保持一致
