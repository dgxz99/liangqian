package com.liangqian.server.pojo.entity;

import com.liangqian.server.pojo.enums.BookMemberRole;
import com.liangqian.server.pojo.enums.BookMemberStatus;
import com.liangqian.server.pojo.enums.MemberRemoveReason;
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
 * 账本成员关系表实体（对应表 {@code account_book_members}）
 * <p>
 * 同一用户在同一账本仅保留一条成员记录；移出后状态置为 removed 以保留历史记账归属。
 */
@Data
@Builder
@NoArgsConstructor
@AllArgsConstructor
@Table("account_book_members")
public class AccountBookMember {

    /**
     * 成员记录 ID（UUIDv7，主键）
     */
    @Id(keyType = KeyType.None)
    private UUID id;

    /**
     * 所属账本 ID
     */
    private UUID accountBookId;

    /**
     * 成员用户 ID
     */
    private UUID userId;

    /**
     * 权限角色：owner / admin / member
     */
    private BookMemberRole role;

    /**
     * 账本内展示称呼（为空时回退 users.nickname）
     */
    private String memberNickname;

    /**
     * 成员状态：active / removed
     */
    private BookMemberStatus status;

    /**
     * 加入时间（UTC）
     */
    private OffsetDateTime joinedAt;

    /**
     * 移出原因：kicked / left / user_cancelled
     */
    private MemberRemoveReason removeReason;

    /**
     * 最后更新时间（UTC）
     */
    private OffsetDateTime updatedAt;
}
