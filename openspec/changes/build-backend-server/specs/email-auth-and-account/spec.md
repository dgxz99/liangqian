# email-auth-and-account Specification

## Purpose

定义两钱后端纯邮箱账号认证体系、邮箱验证码风控、无状态令牌版本控制、密码安全管理、用户资料读写以及账号永久注销与历史归属脱敏的外部可观测行为规范。

## ADDED Requirements

### Requirement: 邮箱验证码签发、冷却限频与单次消费风控
The backend service SHALL issue 6-digit numeric verification codes for normalized valid email addresses (trimmed and lowercased, max 254 characters, no whitespace), enforce a resend cooldown and 5-minute TTL, allow at most 5 failed attempts per code, and MUST invalidate each code immediately upon successful verification.

#### Scenario: 正常发送与校验消费验证码
- **WHEN** 客户端向 `POST /api/v1/auth/email-codes` 提交合法邮箱并在 5 分钟内使用收到的 6 位验证码完成认证
- **THEN** 服务端校验通过并立即作废该验证码；再次提交同一验证码时 MUST 被拒绝

#### Scenario: 发送冷却与试错超限保护
- **WHEN** 同一邮箱在 60 秒冷却期内重复请求发送，或同一验证码连续输错达到 5 次
- **THEN** 冷却期内重复发送被限频拒绝，连续输错 5 次后验证码立即作废并要求重新获取

### Requirement: 纯邮箱注册、验证码登录与密码登录
The backend service SHALL provide email registration (`POST /api/v1/auth/users`), email-code login (`POST /api/v1/auth/sessions/email-code`), and password login (`POST /api/v1/auth/sessions/password`), returning a signed stateless bearer token with `token_version` and session metadata (`userId`, `email`, `tokenVersion`, `hasPassword`). Passwords MUST be 8–32 visible ASCII characters (`0x21`–`0x7E`, no spaces) with letters and digits, without silent trimming.

#### Scenario: 邮箱验证码首次登录自动建号且支持无密码态
- **WHEN** 未注册邮箱使用有效 6 位验证码调用 `POST /api/v1/auth/sessions/email-code`
- **THEN** 服务端自动创建状态为 `active`、未设置密码（`hasPassword = false`）的用户账号并签发有效令牌

#### Scenario: 未设密码账号尝试密码登录被明确拒绝
- **WHEN** `hasPassword = false` 的账号调用 `POST /api/v1/auth/sessions/password`
- **THEN** 服务端拒绝登录并返回提示改用验证码登录或重置密码的业务错误，不签发令牌

#### Scenario: 邮箱与密码注册并登录
- **WHEN** 新邮箱提交有效验证码与合规密码调用 `POST /api/v1/auth/users`
- **THEN** 服务端持久化强哈希密码、创建 `active` 用户并返回 `hasPassword = true` 的令牌；已存在活跃账号时拒绝重复注册

### Requirement: 令牌版本号（token_version）失效控制与密码重置/修改
The backend service SHALL verify every authenticated request's bearer token signature, expiration, active status, and `token_version` without external session stores or kicking users on restart. Resetting password (`PUT /api/v1/auth/password`), changing password (`PUT /api/v1/users/me/password`), and revoking other sessions (`DELETE /api/v1/auth/sessions/others`) MUST atomically increment `token_version` and issue a fresh token.

#### Scenario: 修改密码或退出其他设备使旧设备令牌失效
- **WHEN** 已登录用户通过原密码或邮箱验证码调用 `PUT /api/v1/users/me/password`，或调用 `DELETE /api/v1/auth/sessions/others`
- **THEN** 服务端递增 `users.token_version` 并签发新版本令牌给当前请求端；旧版本令牌访问受保护接口时 MUST 返回 HTTP `401`

#### Scenario: 服务端重启不踢出合法已登录会话
- **WHEN** 后端进程重启后，客户端携带未过期且与数据库 `token_version` 一致的令牌发起请求
- **THEN** 服务端正常通过鉴权并返回业务数据，不要求用户重新登录

### Requirement: 当前用户资料读写与输入硬校验
The backend service SHALL expose `GET /api/v1/users/me` and `PUT /api/v1/users/me` for reading and updating `nickname`, `bio`, `gender` (`unspecified` / `male` / `female`), and `avatarAssetId`, enforcing Unicode code-point limits (`nickname <= 64` non-blank single-line, `bio <= 200` multiline) and asset ownership checks.

#### Scenario: 更新含 Emoji 的个人资料按码点计数校验
- **WHEN** 已登录用户提交包含 Emoji 的合法昵称（码点数 `<= 64`）与个人简介（码点数 `<= 200`）调用 `PUT /api/v1/users/me`
- **THEN** 服务端清洗控制字符并持久化更新，后续 `GET /api/v1/users/me` 返回最新资料；超限或引用他人 `avatarAssetId` 时返回校验或权限错误

### Requirement: 账号永久注销、共享账本归属检查与脱敏释放
The backend service SHALL require a valid email verification code on `DELETE /api/v1/users/me`. If the user owns any active shared book with other active members, cancellation MUST be rejected. Otherwise, the backend MUST mark the user `cancelled`, increment `token_version`, anonymize `nickname` to `已注销用户#<4位大写十六进制短码>`, mark memberships `removed` (`user_cancelled`), preserve historical ledger records, and release the email for fresh registration.

#### Scenario: 存在他人的共享账本所有者注销被拦截
- **WHEN** 用户仍是某多人共享账本的 `owner` 且该账本存在其他 `active` 成员，提交有效验证码调用 `DELETE /api/v1/users/me`
- **THEN** 服务端拒绝注销并返回明确业务错误，提示先转移账本所有者或移出其他成员

#### Scenario: 合法注销脱敏历史归属并释放原邮箱
- **WHEN** 满足归属条件的用户提交有效验证码调用 `DELETE /api/v1/users/me`
- **THEN** 账号状态变更为 `cancelled`、昵称脱敏为 `已注销用户#XXXX`、历史账单与成员记录完整保留、旧令牌立即返回 `401`，且原邮箱日后可用于注册全新 `UUIDv7` 账号
