package com.liangqian.server.mapper;

import com.liangqian.server.pojo.entity.AccountBook;
import com.mybatisflex.core.BaseMapper;
import org.apache.ibatis.annotations.Insert;
import org.apache.ibatis.annotations.Mapper;
import org.apache.ibatis.annotations.Param;
import org.apache.ibatis.annotations.Update;

import java.time.OffsetDateTime;
import java.util.Collection;
import java.util.List;
import java.util.UUID;

/**
 * 账本表 Mapper
 * <p>
 * 负责账本实体的原子 LWW 写入与基础查询；同步更新不覆写所有者、类型与创建时间。
 */
@Mapper
public interface AccountBookMapper extends BaseMapper<AccountBook> {

    /**
     * 按主键执行账本 LWW Upsert
     * <p>
     * 仅当云端记录未软删且更新时间不晚于本次写入时更新；已软删墓碑不可通过普通同步复活。
     * 同步更新不覆写 {@code owner_user_id}、{@code type} 与 {@code created_at}。
     *
     * @param entity 待写入的账本实体
     * @return 1 表示插入或更新生效，0 表示被旧时间戳或墓碑规则忽略
     */
    @Insert("""
            INSERT INTO account_books (id, name, description, cover_asset_id, type, owner_user_id, sort_order, created_at, updated_at, deleted_at)
            VALUES (
                #{entity.id},
                #{entity.name},
                #{entity.description,jdbcType=VARCHAR},
                #{entity.coverAssetId,jdbcType=OTHER},
                #{entity.type},
                #{entity.ownerUserId},
                #{entity.sortOrder},
                #{entity.createdAt},
                #{entity.updatedAt},
                #{entity.deletedAt,jdbcType=TIMESTAMP_WITH_TIMEZONE}
            )
            ON CONFLICT (id) DO UPDATE SET
                name = EXCLUDED.name,
                description = EXCLUDED.description,
                cover_asset_id = EXCLUDED.cover_asset_id,
                sort_order = EXCLUDED.sort_order,
                updated_at = EXCLUDED.updated_at,
                deleted_at = EXCLUDED.deleted_at
            WHERE account_books.deleted_at IS NULL AND account_books.updated_at <= EXCLUDED.updated_at
            """)
    int upsertLww(@Param("entity") AccountBook entity);

    /**
     * 按主键执行账本 LWW 软删除写入墓碑
     *
     * @param id 账本 ID
     * @param deletedAt 软删除时间（UTC）
     * @param updatedAt 本次操作的更新时间（UTC）
     * @return 1 表示软删除生效，0 表示记录不存在、已删除或旧时间戳被忽略
     */
    @Update("""
            UPDATE account_books
            SET deleted_at = #{deletedAt},
                updated_at = GREATEST(updated_at, #{updatedAt})
            WHERE id = #{id}
              AND deleted_at IS NULL
              AND updated_at <= #{updatedAt}
            """)
    int softDeleteLww(@Param("id") UUID id,
                      @Param("deletedAt") OffsetDateTime deletedAt,
                      @Param("updatedAt") OffsetDateTime updatedAt);

    /**
     * 按账本 ID 集合批量查询账本
     *
     * @param bookIds 账本 ID 集合
     * @return 命中的账本列表，空集合返回空列表
     */
    default List<AccountBook> listByBookIds(Collection<UUID> bookIds) {
        if (bookIds == null || bookIds.isEmpty()) {
            return List.of();
        }
        return selectListByIds(bookIds);
    }
}
