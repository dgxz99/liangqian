package com.liangqian.server.mapper;

import com.liangqian.server.pojo.entity.BillAttachment;
import com.mybatisflex.core.BaseMapper;
import com.mybatisflex.core.query.QueryWrapper;
import org.apache.ibatis.annotations.Insert;
import org.apache.ibatis.annotations.Mapper;
import org.apache.ibatis.annotations.Param;

import java.util.List;
import java.util.UUID;

/**
 * 账单图片关联表 Mapper
 * <p>
 * 负责账单与媒体资源关联记录的原子 LWW 写入与按账本查询。
 */
@Mapper
public interface BillAttachmentMapper extends BaseMapper<BillAttachment> {

    /**
     * 按主键执行账单附件关联 LWW Upsert
     * <p>
     * 冲突更新要求归属账本一致且云端未软删，防止跨账本覆盖劫持与墓碑误复活。
     *
     * @param entity 待写入的账单附件关联实体
     * @return 1 表示插入或更新生效，0 表示被旧时间戳、墓碑或跨账本隔离规则忽略
     */
    @Insert("""
            INSERT INTO bill_attachments (id, account_book_id, bill_id, asset_id, sort_order, created_at, updated_at, deleted_at)
            VALUES (
                #{entity.id},
                #{entity.accountBookId},
                #{entity.billId},
                #{entity.assetId},
                #{entity.sortOrder},
                #{entity.createdAt},
                #{entity.updatedAt},
                #{entity.deletedAt,jdbcType=TIMESTAMP_WITH_TIMEZONE}
            )
            ON CONFLICT (id) DO UPDATE SET
                bill_id = EXCLUDED.bill_id,
                asset_id = EXCLUDED.asset_id,
                sort_order = EXCLUDED.sort_order,
                updated_at = EXCLUDED.updated_at,
                deleted_at = EXCLUDED.deleted_at
            WHERE bill_attachments.account_book_id = EXCLUDED.account_book_id
              AND bill_attachments.deleted_at IS NULL
              AND bill_attachments.updated_at <= EXCLUDED.updated_at
            """)
    int upsertLww(@Param("entity") BillAttachment entity);

    /**
     * 查询账本下的全部账单附件关联
     *
     * @param accountBookId 账本 ID
     * @return 账单附件关联列表
     */
    default List<BillAttachment> listByAccountBookId(UUID accountBookId) {
        return selectListByQuery(QueryWrapper.create()
                .eq("account_book_id", accountBookId)
                .orderBy("sort_order", true));
    }
}
