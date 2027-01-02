package com.liangqian.server.mapper;

import com.liangqian.server.pojo.entity.ImportBatch;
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
 * 第三方导入批次表 Mapper
 * <p>
 * 负责导入批次的 LWW 写入与整批撤销时间原子回写；已撤销批次的 {@code rolled_back_at} 不可被清空。
 */
@Mapper
public interface ImportBatchMapper extends BaseMapper<ImportBatch> {

    /**
     * 按主键执行导入批次 LWW Upsert
     * <p>
     * 冲突更新要求归属账本一致且更新时间不早于云端；{@code rolled_back_at} 采用 COALESCE 保留既有撤销时间，
     * 避免旧写入或后续普通写入清空已撤销标记。
     *
     * @param entity 待写入的导入批次实体
     * @return 1 表示插入或更新生效，0 表示被旧时间戳或跨账本隔离规则忽略
     */
    @Insert("""
            INSERT INTO import_batches (id, account_book_id, source, file_name, imported_count, skipped_count,
                                        created_by_user_id, created_at, updated_at, rolled_back_at)
            VALUES (
                #{entity.id},
                #{entity.accountBookId},
                #{entity.source},
                #{entity.fileName},
                #{entity.importedCount},
                #{entity.skippedCount},
                #{entity.createdByUserId,jdbcType=OTHER},
                #{entity.createdAt},
                #{entity.updatedAt},
                #{entity.rolledBackAt,jdbcType=TIMESTAMP_WITH_TIMEZONE}
            )
            ON CONFLICT (id) DO UPDATE SET
                source = EXCLUDED.source,
                file_name = EXCLUDED.file_name,
                imported_count = EXCLUDED.imported_count,
                skipped_count = EXCLUDED.skipped_count,
                updated_at = EXCLUDED.updated_at,
                rolled_back_at = COALESCE(import_batches.rolled_back_at, EXCLUDED.rolled_back_at)
            WHERE import_batches.account_book_id = EXCLUDED.account_book_id
              AND import_batches.updated_at <= EXCLUDED.updated_at
            """)
    int upsertLww(@Param("entity") ImportBatch entity);

    /**
     * 原子标记导入批次已撤销并推进更新时间
     *
     * @param accountBookId 目标账本 ID
     * @param batchId 导入批次 ID
     * @param rolledBackAt 撤销时间（UTC），仅在尚未撤销时写入
     * @param updatedAt 本次操作的更新时间（UTC），按 GREATEST 单调推进
     * @return 受影响的批次行数
     */
    @Update("""
            UPDATE import_batches
            SET rolled_back_at = COALESCE(rolled_back_at, #{rolledBackAt}),
                updated_at = GREATEST(updated_at, #{updatedAt})
            WHERE id = #{batchId} AND account_book_id = #{accountBookId}
            """)
    int markRolledBack(@Param("accountBookId") UUID accountBookId,
                       @Param("batchId") UUID batchId,
                       @Param("rolledBackAt") OffsetDateTime rolledBackAt,
                       @Param("updatedAt") OffsetDateTime updatedAt);

    /**
     * 查询账本下的全部导入批次
     *
     * @param accountBookId 账本 ID
     * @return 导入批次列表
     */
    default List<ImportBatch> listByAccountBookId(UUID accountBookId) {
        return selectListByQuery(QueryWrapper.create()
                .eq("account_book_id", accountBookId)
                .orderBy("created_at", true));
    }
}
