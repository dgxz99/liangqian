package com.liangqian.server.pojo.entity;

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
 * 账单图片关联表实体（对应表 {@code bill_attachments}）
 * <p>
 * 图片二进制上传就绪后再同步关联记录，避免云端出现悬空图片引用。
 */
@Data
@Builder
@NoArgsConstructor
@AllArgsConstructor
@Table("bill_attachments")
public class BillAttachment {

    /**
     * 关联记录 ID（UUIDv7，主键）
     */
    @Id(keyType = KeyType.None)
    private UUID id;

    /**
     * 所属账本 ID
     */
    private UUID accountBookId;

    /**
     * 所属账单 ID
     */
    private UUID billId;

    /**
     * 关联媒体 ID
     */
    private UUID assetId;

    /**
     * 多图展示顺序
     */
    private Integer sortOrder;

    /**
     * 创建时间（UTC）
     */
    private OffsetDateTime createdAt;

    /**
     * LWW 更新时间戳（UTC）
     */
    private OffsetDateTime updatedAt;

    /**
     * 软删除墓碑时间戳（UTC）
     */
    private OffsetDateTime deletedAt;
}
