package com.liangqian.server.mapper;

import com.liangqian.server.pojo.entity.Bill;
import com.mybatisflex.core.BaseMapper;
import com.mybatisflex.core.query.QueryWrapper;
import org.apache.ibatis.annotations.Insert;
import org.apache.ibatis.annotations.Mapper;
import org.apache.ibatis.annotations.Param;
import org.apache.ibatis.annotations.Update;

import java.time.OffsetDateTime;
import java.util.List;
import java.util.UUID;

/**
 * 核心账单表 Mapper
 * <p>
 * 负责账单实体的原子 LWW 写入与导入批次整批软删除；金额精度由数据库 CHECK 约束兜底。
 */
@Mapper
public interface BillMapper extends BaseMapper<Bill> {

    /**
     * 按主键执行账单 LWW Upsert
     * <p>
     * 冲突更新要求归属账本一致且云端未软删，防止跨账本覆盖劫持与墓碑误复活；
     * 同步更新不覆写 {@code created_by_user_id} 与 {@code created_at}。
     *
     * @param entity 待写入的账单实体
     * @return 1 表示插入或更新生效，0 表示被旧时间戳、墓碑或跨账本隔离规则忽略
     */
    @Insert("""
            INSERT INTO bills (id, account_book_id, transaction_type, amount_cents, occurred_at, category_id, payment_method_id,
                               merchant, remark, source, external_ref, dedup_hash, import_batch_id,
                               created_by_user_id, updated_by_user_id, created_at, updated_at, deleted_at)
            VALUES (
                #{entity.id},
                #{entity.accountBookId},
                #{entity.transactionType},
                #{entity.amountCents},
                #{entity.occurredAt},
                #{entity.categoryId,jdbcType=OTHER},
                #{entity.paymentMethodId,jdbcType=OTHER},
                #{entity.merchant,jdbcType=VARCHAR},
                #{entity.remark,jdbcType=VARCHAR},
                #{entity.source},
                #{entity.externalRef,jdbcType=VARCHAR},
                #{entity.dedupHash,jdbcType=VARCHAR},
                #{entity.importBatchId,jdbcType=OTHER},
                #{entity.createdByUserId,jdbcType=OTHER},
                #{entity.updatedByUserId,jdbcType=OTHER},
                #{entity.createdAt},
                #{entity.updatedAt},
                #{entity.deletedAt,jdbcType=TIMESTAMP_WITH_TIMEZONE}
            )
            ON CONFLICT (id) DO UPDATE SET
                transaction_type = EXCLUDED.transaction_type,
                amount_cents = EXCLUDED.amount_cents,
                occurred_at = EXCLUDED.occurred_at,
                category_id = EXCLUDED.category_id,
                payment_method_id = EXCLUDED.payment_method_id,
                merchant = EXCLUDED.merchant,
                remark = EXCLUDED.remark,
                source = EXCLUDED.source,
                external_ref = EXCLUDED.external_ref,
                dedup_hash = EXCLUDED.dedup_hash,
                import_batch_id = EXCLUDED.import_batch_id,
                updated_by_user_id = EXCLUDED.updated_by_user_id,
                updated_at = EXCLUDED.updated_at,
                deleted_at = EXCLUDED.deleted_at
            WHERE bills.account_book_id = EXCLUDED.account_book_id
              AND bills.deleted_at IS NULL
              AND bills.updated_at <= EXCLUDED.updated_at
            """)
    int upsertLww(@Param("entity") Bill entity);

    /**
     * 按主键与账本归属执行账单 LWW 软删除写入墓碑
     *
     * @param id 账单 ID
     * @param accountBookId 所属账本 ID
     * @param deletedAt 软删除时间（UTC）
     * @param updatedAt 本次操作的更新时间（UTC）
     * @return 1 表示软删除生效，0 表示记录不存在、跨账本、已删除或旧时间戳被忽略
     */
    @Update("""
            UPDATE bills
            SET deleted_at = #{deletedAt},
                updated_at = GREATEST(updated_at, #{updatedAt})
            WHERE id = #{id}
              AND account_book_id = #{accountBookId}
              AND deleted_at IS NULL
              AND updated_at <= #{updatedAt}
            """)
    int softDeleteLww(@Param("id") UUID id,
                      @Param("accountBookId") UUID accountBookId,
                      @Param("deletedAt") OffsetDateTime deletedAt,
                      @Param("updatedAt") OffsetDateTime updatedAt);

    /**
     * 按导入批次原子软删除账本下尚未删除的关联账单
     *
     * @param accountBookId 目标账本 ID
     * @param importBatchId 导入批次 ID
     * @param operatorUserId 执行撤销操作用户 ID
     * @param deletedAt 软删除时间（UTC）
     * @param updatedAt 本次操作的更新时间（UTC），按 GREATEST 单调推进
     * @return 被本次撤销软删除的账单行数
     */
    @Update("""
            UPDATE bills
            SET deleted_at = #{deletedAt},
                updated_at = GREATEST(updated_at, #{updatedAt}),
                updated_by_user_id = #{operatorUserId}
            WHERE account_book_id = #{accountBookId}
              AND import_batch_id = #{importBatchId}
              AND deleted_at IS NULL
            """)
    int softDeleteByImportBatch(@Param("accountBookId") UUID accountBookId,
                                @Param("importBatchId") UUID importBatchId,
                                @Param("operatorUserId") UUID operatorUserId,
                                @Param("deletedAt") OffsetDateTime deletedAt,
                                @Param("updatedAt") OffsetDateTime updatedAt);

    /**
     * 查询账本下的全部账单（包含软删墓碑，由调用方按需过滤）
     *
     * @param accountBookId 账本 ID
     * @return 账单列表
     */
    default List<Bill> listByAccountBookId(UUID accountBookId) {
        return selectListByQuery(QueryWrapper.create()
                .eq("account_book_id", accountBookId)
                .orderBy("occurred_at", false));
    }
}
