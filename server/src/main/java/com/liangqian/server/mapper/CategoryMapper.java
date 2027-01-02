package com.liangqian.server.mapper;

import com.liangqian.server.pojo.entity.Category;
import com.mybatisflex.core.BaseMapper;
import com.mybatisflex.core.query.QueryWrapper;
import org.apache.ibatis.annotations.Insert;
import org.apache.ibatis.annotations.Mapper;
import org.apache.ibatis.annotations.Param;

import java.util.List;
import java.util.UUID;

/**
 * 账本分类表 Mapper
 * <p>
 * 负责分类实体的原子 LWW 写入与按账本查询；名称列无硬唯一约束。
 */
@Mapper
public interface CategoryMapper extends BaseMapper<Category> {

    /**
     * 按主键执行分类 LWW Upsert
     * <p>
     * 冲突更新要求归属账本一致且云端未软删，防止跨账本覆盖劫持与墓碑误复活；
     * 同步更新不覆写 {@code created_by_user_id} 与 {@code created_at}。
     *
     * @param entity 待写入的分类实体
     * @return 1 表示插入或更新生效，0 表示被旧时间戳、墓碑或跨账本隔离规则忽略
     */
    @Insert("""
            INSERT INTO categories (id, account_book_id, transaction_type, name, icon_key, color_key, sort_order, is_archived,
                                    created_by_user_id, created_at, updated_at, deleted_at)
            VALUES (
                #{entity.id},
                #{entity.accountBookId},
                #{entity.transactionType},
                #{entity.name},
                #{entity.iconKey},
                #{entity.colorKey,jdbcType=VARCHAR},
                #{entity.sortOrder},
                #{entity.isArchived},
                #{entity.createdByUserId,jdbcType=OTHER},
                #{entity.createdAt},
                #{entity.updatedAt},
                #{entity.deletedAt,jdbcType=TIMESTAMP_WITH_TIMEZONE}
            )
            ON CONFLICT (id) DO UPDATE SET
                transaction_type = EXCLUDED.transaction_type,
                name = EXCLUDED.name,
                icon_key = EXCLUDED.icon_key,
                color_key = EXCLUDED.color_key,
                sort_order = EXCLUDED.sort_order,
                is_archived = EXCLUDED.is_archived,
                updated_at = EXCLUDED.updated_at,
                deleted_at = EXCLUDED.deleted_at
            WHERE categories.account_book_id = EXCLUDED.account_book_id
              AND categories.deleted_at IS NULL
              AND categories.updated_at <= EXCLUDED.updated_at
            """)
    int upsertLww(@Param("entity") Category entity);

    /**
     * 查询账本下的全部分类（包含软删墓碑，由调用方按需过滤）
     *
     * @param accountBookId 账本 ID
     * @return 分类列表
     */
    default List<Category> listByAccountBookId(UUID accountBookId) {
        return selectListByQuery(QueryWrapper.create()
                .eq("account_book_id", accountBookId)
                .orderBy("sort_order", true));
    }
}
