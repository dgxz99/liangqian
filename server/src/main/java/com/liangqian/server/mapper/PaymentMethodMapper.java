package com.liangqian.server.mapper;

import com.liangqian.server.pojo.entity.PaymentMethod;
import com.mybatisflex.core.BaseMapper;
import com.mybatisflex.core.query.QueryWrapper;
import org.apache.ibatis.annotations.Insert;
import org.apache.ibatis.annotations.Mapper;
import org.apache.ibatis.annotations.Param;

import java.util.List;
import java.util.UUID;

/**
 * 账本支付方式表 Mapper
 * <p>
 * 负责支付方式实体的原子 LWW 写入与按账本查询；名称列无硬唯一约束。
 */
@Mapper
public interface PaymentMethodMapper extends BaseMapper<PaymentMethod> {

    /**
     * 按主键执行支付方式 LWW Upsert
     * <p>
     * 冲突更新要求归属账本一致且云端未软删，防止跨账本覆盖劫持与墓碑误复活；
     * 同步更新不覆写 {@code created_by_user_id} 与 {@code created_at}。
     *
     * @param entity 待写入的支付方式实体
     * @return 1 表示插入或更新生效，0 表示被旧时间戳、墓碑或跨账本隔离规则忽略
     */
    @Insert("""
            INSERT INTO payment_methods (id, account_book_id, name, icon_key, sort_order, is_archived,
                                         created_by_user_id, created_at, updated_at, deleted_at)
            VALUES (
                #{entity.id},
                #{entity.accountBookId},
                #{entity.name},
                #{entity.iconKey},
                #{entity.sortOrder},
                #{entity.isArchived},
                #{entity.createdByUserId,jdbcType=OTHER},
                #{entity.createdAt},
                #{entity.updatedAt},
                #{entity.deletedAt,jdbcType=TIMESTAMP_WITH_TIMEZONE}
            )
            ON CONFLICT (id) DO UPDATE SET
                name = EXCLUDED.name,
                icon_key = EXCLUDED.icon_key,
                sort_order = EXCLUDED.sort_order,
                is_archived = EXCLUDED.is_archived,
                updated_at = EXCLUDED.updated_at,
                deleted_at = EXCLUDED.deleted_at
            WHERE payment_methods.account_book_id = EXCLUDED.account_book_id
              AND payment_methods.deleted_at IS NULL
              AND payment_methods.updated_at <= EXCLUDED.updated_at
            """)
    int upsertLww(@Param("entity") PaymentMethod entity);

    /**
     * 查询账本下的全部支付方式（包含软删墓碑，由调用方按需过滤）
     *
     * @param accountBookId 账本 ID
     * @return 支付方式列表
     */
    default List<PaymentMethod> listByAccountBookId(UUID accountBookId) {
        return selectListByQuery(QueryWrapper.create()
                .eq("account_book_id", accountBookId)
                .orderBy("sort_order", true));
    }
}
