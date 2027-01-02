package com.liangqian.server.mapper;

import com.liangqian.server.pojo.entity.Budget;
import com.mybatisflex.core.BaseMapper;
import com.mybatisflex.core.query.QueryWrapper;
import org.apache.ibatis.annotations.Mapper;
import org.apache.ibatis.annotations.Param;
import org.apache.ibatis.annotations.Select;

import java.time.OffsetDateTime;
import java.util.List;
import java.util.UUID;

/**
 * 月度预算配置表 Mapper
 * <p>
 * 预算按业务唯一键 {@code (account_book_id, budget_scope_key)} 执行 LWW 合并，
 * 双端离线用不同 UUIDv7 为同月创建预算时收敛为单行并保留既有主键。
 */
@Mapper
public interface BudgetMapper extends BaseMapper<Budget> {

    /**
     * 按账本与预算作用域键执行 LWW 合并并返回胜出的完整预算行
     * <p>
     * 发生插入或本次更新时间不早于云端时，更新金额、设置人与更新时间并返回保留原主键的胜出行；
     * 若因旧时间戳被忽略则返回 null。更高时间戳的写入允许重新启用曾被软删的同月预算，旧时间戳无法复活墓碑。
     *
     * @param entity 待写入的预算实体
     * @return 胜出的完整预算行；被旧时间戳忽略时返回 null
     */
    @Select("""
            INSERT INTO budgets (id, account_book_id, budget_scope_key, amount_cents, updated_by_user_id, created_at, updated_at, deleted_at)
            VALUES (
                #{entity.id},
                #{entity.accountBookId},
                #{entity.budgetScopeKey},
                #{entity.amountCents},
                #{entity.updatedByUserId,jdbcType=OTHER},
                #{entity.createdAt},
                #{entity.updatedAt},
                #{entity.deletedAt,jdbcType=TIMESTAMP_WITH_TIMEZONE}
            )
            ON CONFLICT (account_book_id, budget_scope_key) DO UPDATE SET
                amount_cents = EXCLUDED.amount_cents,
                updated_by_user_id = EXCLUDED.updated_by_user_id,
                updated_at = EXCLUDED.updated_at,
                deleted_at = EXCLUDED.deleted_at
            WHERE budgets.updated_at <= EXCLUDED.updated_at
            RETURNING *
            """)
    Budget upsertLwwReturning(@Param("entity") Budget entity);

    /**
     * 按主键与账本归属执行预算 LWW 软删除并返回胜出墓碑行
     *
     * @param accountBookId 所属账本 ID
     * @param id 预算 ID
     * @param deletedAt 软删除时间（UTC）
     * @param updatedAt 本次操作的更新时间（UTC）
     * @return 胜出的完整预算行，记录不存在、已删除或旧时间戳被忽略时返回 null
     */
    @Select("""
            UPDATE budgets
            SET deleted_at = #{deletedAt},
                updated_at = GREATEST(updated_at, #{updatedAt})
            WHERE account_book_id = #{accountBookId}
              AND id = #{id}
              AND deleted_at IS NULL
              AND updated_at <= #{updatedAt}
            RETURNING *
            """)
    Budget softDeleteLwwById(@Param("accountBookId") UUID accountBookId,
                             @Param("id") UUID id,
                             @Param("deletedAt") OffsetDateTime deletedAt,
                             @Param("updatedAt") OffsetDateTime updatedAt);

    /**
     * 按账本与预算作用域键执行预算 LWW 软删除并返回胜出墓碑行
     *
     * @param accountBookId 所属账本 ID
     * @param budgetScopeKey 预算作用域键（DEFAULT 或 YYYY-MM）
     * @param deletedAt 软删除时间（UTC）
     * @param updatedAt 本次操作的更新时间（UTC）
     * @return 胜出的完整预算行，记录不存在、已删除或旧时间戳被忽略时返回 null
     */
    @Select("""
            UPDATE budgets
            SET deleted_at = #{deletedAt},
                updated_at = GREATEST(updated_at, #{updatedAt})
            WHERE account_book_id = #{accountBookId}
              AND budget_scope_key = #{budgetScopeKey}
              AND deleted_at IS NULL
              AND updated_at <= #{updatedAt}
            RETURNING *
            """)
    Budget softDeleteLwwByScope(@Param("accountBookId") UUID accountBookId,
                                @Param("budgetScopeKey") String budgetScopeKey,
                                @Param("deletedAt") OffsetDateTime deletedAt,
                                @Param("updatedAt") OffsetDateTime updatedAt);

    /**
     * 按账本与预算作用域键查询预算
     *
     * @param accountBookId 账本 ID
     * @param budgetScopeKey 预算作用域键（DEFAULT 或 YYYY-MM）
     * @return 命中的预算记录，不存在时返回 null
     */
    default Budget findByBookAndScope(UUID accountBookId, String budgetScopeKey) {
        return selectOneByQuery(QueryWrapper.create()
                .eq("account_book_id", accountBookId)
                .eq("budget_scope_key", budgetScopeKey));
    }

    /**
     * 查询账本下的全部预算
     *
     * @param accountBookId 账本 ID
     * @return 预算列表
     */
    default List<Budget> listByAccountBookId(UUID accountBookId) {
        return selectListByQuery(QueryWrapper.create()
                .eq("account_book_id", accountBookId)
                .orderBy("budget_scope_key", true));
    }
}
