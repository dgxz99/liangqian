-- ============================================================================
-- 两钱（LIANGQIAN）服务端核心表基线 V1
-- 共 14 张表：账号权限 3 张 + 核心同步业务 6 张 + 媒体附件 2 张 + 同步基础设施 3 张
-- 通用约定：业务主键为 PostgreSQL 原生 UUID；时间字段统一 TIMESTAMPTZ（UTC）；
-- 金额字段统一 BIGINT 整数分。
-- ============================================================================

-- ----------------------------------------------------------------------------
-- A. 账号与共享权限（3 张）
-- ----------------------------------------------------------------------------

-- 1. 用户表：纯邮箱认证基线，username / password_hash 允许为空。
--    邮箱唯一性仅约束 active 账号（部分唯一索引），账号注销释放原邮箱后仍保留历史 user_id 外键引用。
CREATE TABLE users
(
    id              UUID         PRIMARY KEY,
    username        VARCHAR(64)  NULL,
    email           VARCHAR(254) NOT NULL,
    password_hash   VARCHAR(255) NULL,
    nickname        VARCHAR(64)  NULL,
    bio             VARCHAR(200) NULL,
    gender          VARCHAR(16)  NULL,
    avatar_asset_id UUID         NULL,
    token_version   INT          NOT NULL DEFAULT 1,
    status          VARCHAR(32)  NOT NULL DEFAULT 'active',
    created_at      TIMESTAMPTZ  NOT NULL,
    updated_at      TIMESTAMPTZ  NOT NULL
);

-- 仅活跃账号占用邮箱，注销账号的占位邮箱不阻塞同邮箱重新注册
CREATE UNIQUE INDEX uk_users_email_active ON users (email) WHERE status = 'active';

-- 4. 账本表：名称不设数据库唯一索引，避免离线创建同名账本同步冲突
CREATE TABLE account_books
(
    id             UUID         PRIMARY KEY,
    name           VARCHAR(128) NOT NULL,
    description    VARCHAR(512) NULL,
    cover_asset_id UUID         NULL,
    type           VARCHAR(16)  NOT NULL DEFAULT 'personal',
    owner_user_id  UUID         NOT NULL,
    sort_order     INT          NOT NULL DEFAULT 0,
    created_at     TIMESTAMPTZ  NOT NULL,
    updated_at     TIMESTAMPTZ  NOT NULL,
    deleted_at     TIMESTAMPTZ  NULL
);

-- 2. 账本成员关系表：同一用户在同一账本仅保留一条成员记录（移出后置 removed 保留历史归属）
CREATE TABLE account_book_members
(
    id              UUID        PRIMARY KEY,
    account_book_id UUID        NOT NULL REFERENCES account_books (id),
    user_id         UUID        NOT NULL REFERENCES users (id),
    role            VARCHAR(32) NOT NULL DEFAULT 'member',
    member_nickname VARCHAR(64) NULL,
    status          VARCHAR(32) NOT NULL DEFAULT 'active',
    joined_at       TIMESTAMPTZ NOT NULL,
    remove_reason   VARCHAR(32) NULL,
    updated_at      TIMESTAMPTZ NOT NULL,
    CONSTRAINT uk_account_book_members_book_user UNIQUE (account_book_id, user_id)
);

CREATE INDEX idx_account_book_members_user ON account_book_members (user_id, status);

-- 3. 账本邀请记录表：随机高熵邀请凭证全局唯一
CREATE TABLE account_book_invites
(
    id              UUID         PRIMARY KEY,
    account_book_id UUID         NOT NULL REFERENCES account_books (id),
    role            VARCHAR(32)  NOT NULL DEFAULT 'member',
    invite_token    VARCHAR(128) NOT NULL,
    inviter_user_id UUID         NULL REFERENCES users (id),
    invitee_user_id UUID         NULL REFERENCES users (id),
    status          VARCHAR(32)  NOT NULL DEFAULT 'pending',
    expired_at      TIMESTAMPTZ  NOT NULL,
    accepted_at     TIMESTAMPTZ  NULL,
    created_at      TIMESTAMPTZ  NOT NULL,
    updated_at      TIMESTAMPTZ  NOT NULL,
    CONSTRAINT uk_account_book_invites_token UNIQUE (invite_token)
);

CREATE INDEX idx_account_book_invites_book_status ON account_book_invites (account_book_id, status);

-- ----------------------------------------------------------------------------
-- B. 核心同步业务实体（6 张）
-- ----------------------------------------------------------------------------

-- 5. 账本分类表（单层扁平）：名称不设数据库唯一索引，由 UI 层防重
CREATE TABLE categories
(
    id                 UUID        PRIMARY KEY,
    account_book_id    UUID        NOT NULL REFERENCES account_books (id),
    transaction_type   VARCHAR(16) NOT NULL,
    name               VARCHAR(64) NOT NULL,
    icon_key           VARCHAR(64) NOT NULL,
    color_key          VARCHAR(32) NULL,
    sort_order         INT         NOT NULL DEFAULT 0,
    is_archived        BOOLEAN     NOT NULL DEFAULT FALSE,
    created_by_user_id UUID        NULL,
    created_at         TIMESTAMPTZ NOT NULL,
    updated_at         TIMESTAMPTZ NOT NULL,
    deleted_at         TIMESTAMPTZ NULL
);

-- 加速记账页按收支方向查询分类网格
CREATE INDEX idx_categories_book_type_deleted_sort
    ON categories (account_book_id, transaction_type, deleted_at, sort_order);

-- 6. 账本支付方式表：名称不设数据库唯一索引
CREATE TABLE payment_methods
(
    id                 UUID        PRIMARY KEY,
    account_book_id    UUID        NOT NULL REFERENCES account_books (id),
    name               VARCHAR(64) NOT NULL,
    icon_key           VARCHAR(64) NOT NULL,
    sort_order         INT         NOT NULL DEFAULT 0,
    is_archived        BOOLEAN     NOT NULL DEFAULT FALSE,
    created_by_user_id UUID        NULL,
    created_at         TIMESTAMPTZ NOT NULL,
    updated_at         TIMESTAMPTZ NOT NULL,
    deleted_at         TIMESTAMPTZ NULL
);

-- 加速账本内支付方式列表查询
CREATE INDEX idx_payment_methods_book_deleted_sort
    ON payment_methods (account_book_id, deleted_at, sort_order);

-- 9. 第三方导入批次表（先于 bills 建表，供 bills.import_batch_id 外键引用）
CREATE TABLE import_batches
(
    id                 UUID         PRIMARY KEY,
    account_book_id    UUID         NOT NULL REFERENCES account_books (id),
    source             VARCHAR(32)  NOT NULL,
    file_name          VARCHAR(255) NOT NULL,
    imported_count     INT          NOT NULL DEFAULT 0,
    skipped_count      INT          NOT NULL DEFAULT 0,
    created_by_user_id UUID         NULL,
    created_at         TIMESTAMPTZ  NOT NULL,
    updated_at         TIMESTAMPTZ  NOT NULL,
    rolled_back_at     TIMESTAMPTZ  NULL
);

CREATE INDEX idx_import_batches_book_created
    ON import_batches (account_book_id, created_at DESC);

-- 7. 核心账单表：金额整数分，硬约束 1 <= amount_cents <= 99_999_999_999
CREATE TABLE bills
(
    id                 UUID         PRIMARY KEY,
    account_book_id    UUID         NOT NULL REFERENCES account_books (id),
    transaction_type   VARCHAR(16)  NOT NULL,
    amount_cents       BIGINT       NOT NULL,
    occurred_at        TIMESTAMPTZ  NOT NULL,
    category_id        UUID         NULL REFERENCES categories (id),
    payment_method_id  UUID         NULL REFERENCES payment_methods (id),
    merchant           VARCHAR(128) NULL,
    remark             VARCHAR(512) NULL,
    source             VARCHAR(32)  NOT NULL DEFAULT 'manual',
    external_ref       VARCHAR(128) NULL,
    dedup_hash         VARCHAR(64)  NULL,
    import_batch_id    UUID         NULL REFERENCES import_batches (id),
    created_by_user_id UUID         NULL,
    updated_by_user_id UUID         NULL,
    created_at         TIMESTAMPTZ  NOT NULL,
    updated_at         TIMESTAMPTZ  NOT NULL,
    deleted_at         TIMESTAMPTZ  NULL,
    CONSTRAINT ck_bills_amount_cents CHECK (amount_cents > 0 AND amount_cents <= 99999999999)
);

-- 月明细 / 本地统计
CREATE INDEX idx_bills_book_deleted_occurred
    ON bills (account_book_id, deleted_at, occurred_at DESC);
-- 导入批次撤销
CREATE INDEX idx_bills_book_import_batch
    ON bills (account_book_id, import_batch_id);
-- 导入防重查询
CREATE INDEX idx_bills_book_dedup_hash
    ON bills (account_book_id, dedup_hash);

-- 8. 月度预算配置表：按业务唯一键 (account_book_id, budget_scope_key) 收敛 LWW
CREATE TABLE budgets
(
    id                 UUID        PRIMARY KEY,
    account_book_id    UUID        NOT NULL REFERENCES account_books (id),
    budget_scope_key   VARCHAR(16) NOT NULL,
    amount_cents       BIGINT      NOT NULL,
    updated_by_user_id UUID        NULL,
    created_at         TIMESTAMPTZ NOT NULL,
    updated_at         TIMESTAMPTZ NOT NULL,
    deleted_at         TIMESTAMPTZ NULL,
    CONSTRAINT uk_budgets_book_scope UNIQUE (account_book_id, budget_scope_key),
    CONSTRAINT ck_budgets_amount_cents CHECK (amount_cents > 0 AND amount_cents <= 99999999999)
);

-- ----------------------------------------------------------------------------
-- C. 媒体与图片附件（2 张）
-- ----------------------------------------------------------------------------

-- 10. 统一媒体资源表：sha256 用于物理去重与秒传
CREATE TABLE media_assets
(
    id              UUID         PRIMARY KEY,
    owner_user_id   UUID         NOT NULL,
    account_book_id UUID         NULL REFERENCES account_books (id),
    usage_type      VARCHAR(32)  NOT NULL,
    sha256          VARCHAR(64)  NOT NULL,
    storage_key     VARCHAR(255) NOT NULL,
    mime_type       VARCHAR(64)  NOT NULL,
    size_bytes      BIGINT       NOT NULL,
    width           INT          NULL,
    height          INT          NULL,
    created_at      TIMESTAMPTZ  NOT NULL,
    deleted_at      TIMESTAMPTZ  NULL
);

-- 秒传按内容哈希复用物理文件
CREATE INDEX idx_media_assets_sha256 ON media_assets (sha256);
-- 下载鉴权按账本维度过滤
CREATE INDEX idx_media_assets_book ON media_assets (account_book_id);

-- 11. 账单图片关联表：账单文字先上云，关联记录待媒体上传就绪后入队
CREATE TABLE bill_attachments
(
    id              UUID        PRIMARY KEY,
    account_book_id UUID        NOT NULL REFERENCES account_books (id),
    bill_id         UUID        NOT NULL REFERENCES bills (id),
    asset_id        UUID        NOT NULL REFERENCES media_assets (id),
    sort_order      INT         NOT NULL DEFAULT 0,
    created_at      TIMESTAMPTZ NOT NULL,
    updated_at      TIMESTAMPTZ NOT NULL,
    deleted_at      TIMESTAMPTZ NULL
);

CREATE INDEX idx_bill_attachments_bill_deleted_sort
    ON bill_attachments (bill_id, deleted_at, sort_order);
CREATE INDEX idx_bill_attachments_book
    ON bill_attachments (account_book_id, deleted_at);

-- ----------------------------------------------------------------------------
-- D. 同步与幂等基础设施（3 张）
-- ----------------------------------------------------------------------------

-- 12. 账本事件游标表：每账本一行，行级锁递增 next_seq；min_available_seq 用于 Snapshot 降级判断
CREATE TABLE account_book_event_cursor
(
    account_book_id   UUID        PRIMARY KEY REFERENCES account_books (id),
    next_seq          BIGINT      NOT NULL DEFAULT 0,
    min_available_seq BIGINT      NOT NULL DEFAULT 0,
    updated_at        TIMESTAMPTZ NOT NULL
);

-- 13. 账本同步事件表：按账本严格单调递增 seq 形成增量事件流
CREATE TABLE account_book_events
(
    id               BIGINT GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY,
    account_book_id  UUID         NOT NULL REFERENCES account_books (id),
    seq              BIGINT       NOT NULL,
    entity_type      VARCHAR(32)  NOT NULL,
    entity_id        UUID         NOT NULL,
    op_type          VARCHAR(32)  NOT NULL,
    payload_json     TEXT         NOT NULL,
    client_op_id     VARCHAR(128) NOT NULL,
    operator_user_id UUID         NOT NULL,
    created_at       TIMESTAMPTZ  NOT NULL,
    CONSTRAINT uk_account_book_events_book_seq UNIQUE (account_book_id, seq)
);

-- 清理超过保留期的旧事件
CREATE INDEX idx_account_book_events_created_at ON account_book_events (created_at);

-- 14. 客户端操作幂等表：联合主键防止弱网重试重复生成事件
CREATE TABLE sync_client_operations
(
    user_id         UUID         NOT NULL,
    client_op_id    VARCHAR(128) NOT NULL,
    account_book_id UUID         NOT NULL,
    status          VARCHAR(32)  NOT NULL DEFAULT 'accepted',
    created_at      TIMESTAMPTZ  NOT NULL,
    PRIMARY KEY (user_id, client_op_id)
);

CREATE INDEX idx_sync_client_operations_created_at ON sync_client_operations (created_at);

-- ----------------------------------------------------------------------------
-- 循环外键：待所有表建表完成后补充（users -> media_assets、account_books -> media_assets）
-- ----------------------------------------------------------------------------
ALTER TABLE users
    ADD CONSTRAINT fk_users_avatar_asset FOREIGN KEY (avatar_asset_id) REFERENCES media_assets (id);

ALTER TABLE account_books
    ADD CONSTRAINT fk_account_books_cover_asset FOREIGN KEY (cover_asset_id) REFERENCES media_assets (id);
