package com.liangqian.server.mapper;

import com.liangqian.server.pojo.entity.AccountBookMember;
import com.mybatisflex.core.BaseMapper;
import org.apache.ibatis.annotations.Mapper;
import org.apache.ibatis.annotations.Param;
import org.apache.ibatis.annotations.Select;
import org.apache.ibatis.annotations.Update;

import java.time.OffsetDateTime;
import java.util.UUID;

/**
 * 账本成员关系表 Mapper
 */
@Mapper
public interface AccountBookMemberMapper extends BaseMapper<AccountBookMember> {

    /**
     * 统计用户作为所有者且仍存在其他活跃成员的未软删共享账本数量
     *
     * @param userId 用户 ID
     * @return 满足条件的账本数量
     */
    @Select("""
            SELECT COUNT(*)
            FROM account_book_members m
            JOIN account_books b ON b.id = m.account_book_id
            WHERE m.user_id = #{userId}
              AND m.role = 'owner'
              AND m.status = 'active'
              AND b.deleted_at IS NULL
              AND EXISTS (
                  SELECT 1
                  FROM account_book_members o
                  WHERE o.account_book_id = m.account_book_id
                    AND o.user_id <> #{userId}
                    AND o.status = 'active'
              )
            """)
    long countOwnedSharedBooksWithOtherActiveMembers(@Param("userId") UUID userId);

    /**
     * 将用户全部活跃成员记录批量置为 removed 并标记为账号注销原因
     *
     * @param userId 用户 ID
     * @param updatedAt 更新时间（UTC）
     * @return 受影响的成员记录行数
     */
    @Update("UPDATE account_book_members SET status = 'removed', remove_reason = 'user_cancelled', updated_at = #{updatedAt} WHERE user_id = #{userId} AND status = 'active'")
    int removeAllActiveMembershipsForUserCancellation(@Param("userId") UUID userId, @Param("updatedAt") OffsetDateTime updatedAt);
}
