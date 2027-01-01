package com.liangqian.server.pojo.entity;

import com.liangqian.server.pojo.enums.BookMemberRole;
import com.liangqian.server.pojo.enums.InviteStatus;
import com.mybatisflex.annotation.Id;
import com.mybatisflex.annotation.KeyType;
import com.mybatisflex.annotation.Table;
import lombok.AllArgsConstructor;
import lombok.Builder;
import lombok.Data;
import lombok.NoArgsConstructor;

import java.time.OffsetDateTime;
import java.util.UUID;

/**
 * 账本邀请记录表实体（对应表 {@code account_book_invites}）
 * <p>
 * 邀请凭证 {@code inviteToken} 需使用高熵随机串并全局唯一，支持口令、链接与二维码形态。
 */
@Data
@Builder
@NoArgsConstructor
@AllArgsConstructor
@Table("account_book_invites")
public class AccountBookInvite {

    /**
     * 邀请记录 ID（UUIDv7，主键）
     */
    @Id(keyType = KeyType.None)
    private UUID id;

    /**
     * 目标账本 ID
     */
    private UUID accountBookId;

    /**
     * 接受邀请后授予的角色：admin / member
     */
    private BookMemberRole role;

    /**
     * 随机高熵邀请凭证（全局唯一）
     */
    private String inviteToken;

    /**
     * 发起邀请的用户 ID
     */
    private UUID inviterUserId;

    /**
     * 接受邀请的用户 ID
     */
    private UUID inviteeUserId;

    /**
     * 状态：pending / accepted / revoked / expired
     */
    private InviteStatus status;

    /**
     * 过期时间（UTC）
     */
    private OffsetDateTime expiredAt;

    /**
     * 接受时间（UTC）
     */
    private OffsetDateTime acceptedAt;

    /**
     * 创建时间（UTC）
     */
    private OffsetDateTime createdAt;

    /**
     * 更新时间（UTC）
     */
    private OffsetDateTime updatedAt;
}
