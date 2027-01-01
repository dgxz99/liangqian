# shared-book-collaboration Specification

## Purpose

定义两钱后端多人共享账本的成员角色权限矩阵、成员管理与历史离场追溯、所有者转移以及高熵邀请凭证全生命周期流转的外部行为规范。

## ADDED Requirements

### Requirement: 多人共享账本角色权限矩阵与成员列表追溯
The backend service SHALL enforce `owner`, `admin`, and `member` permissions on shared books: all `active` members MAY collaboratively read and write ledger entities; `admin` and `owner` MAY edit book info, manage `member` invites, and remove `member` users; only `owner` MAY manage `admin` roles, transfer ownership, or soft-delete the book. `GET /api/v1/books/{bookId}/members` SHALL return both `active` and `removed` members for historical bill attribution.

#### Scenario: 普通成员协作记账与管理越权隔离
- **WHEN** 共享账本的 `member` 推送账单/分类/支付方式/预算变更，或尝试移除其他成员、撤销邀请或删除账本
- **THEN** 其业务同步变更正常生效；其管理类请求被权限守卫拒绝并返回 HTTP `403`

#### Scenario: 移出成员保留历史记账人展示信息
- **WHEN** `owner` 或 `admin` 调用 `DELETE /api/v1/books/{bookId}/members/{userId}` 移出一名普通成员
- **THEN** 该成员状态更新为 `removed`（`remove_reason = 'kicked'`），不再能同步或访问该账本，但成员列表与历史账单仍保留其昵称归属信息

### Requirement: 成员角色调整、账本内称呼、主动退出与所有者转移
The backend service SHALL expose `PUT /api/v1/books/{bookId}/members/{userId}` (for `owner` to toggle `admin`/`member` or for an active member to update their own `memberNickname` within 64 code points), `DELETE /api/v1/books/{bookId}/members/me` (for non-owner departure with `remove_reason = 'left'`), and `PUT /api/v1/books/{bookId}/owner` (atomic ownership transfer demoting the former owner to `admin`).

#### Scenario: 共享账本所有者直接退出被拦截并支持原子转移所有权
- **WHEN** 共享账本 `owner` 在仍存在其他 `active` 成员时调用 `DELETE /api/v1/books/{bookId}/members/me`
- **THEN** 服务端拒绝退出并提示先转移所有者；调用 `PUT /api/v1/books/{bookId}/owner` 指定活跃成员后，账本 `owner_user_id` 与双方角色在同一事务中切换

#### Scenario: 成员自定义账本内称呼
- **WHEN** 有效成员调用 `PUT /api/v1/books/{bookId}/members/{selfUserId}` 更新 `memberNickname`
- **THEN** 仅更新该用户在本账本内的展示称呼，不影响全局 `users.nickname` 或其他账本称呼

### Requirement: 高熵邀请凭证创建、预览、接受与撤销
The backend service SHALL expose `POST/GET /api/v1/books/{bookId}/invites`, `DELETE /api/v1/books/{bookId}/invites/{inviteId}`, `GET /api/v1/invites/{token}`, and `POST /api/v1/invites/{token}/acceptance`. Invites MUST use cryptographically random high-entropy tokens with TTL expiration (default 72h). Accepting a valid `pending` invite MUST atomically mark it `accepted`, upgrade the book to `'shared'`, activate the invitee's membership, and trigger sync wake-up.

#### Scenario: 接受有效邀请自动升级为共享账本并激活成员
- **WHEN** 另一名已登录用户通过 `GET /api/v1/invites/{token}` 预览账本摘要并调用 `POST /api/v1/invites/{token}/acceptance` 接受有效 `pending` 邀请
- **THEN** 服务端在单一事务内标记邀请 `accepted`、确保账本 `type = 'shared'`、写入或恢复其 `active` 成员记录（支持曾移出成员重入），并使其下次 `GET /api/v1/sync/pull` 获取完整快照

#### Scenario: 过期、已撤销或已使用的邀请被拒绝
- **WHEN** 用户尝试接受已过期、已撤销或已被消费的邀请凭证
- **THEN** 服务端拒绝加入并返回明确的邀请失效错误码
