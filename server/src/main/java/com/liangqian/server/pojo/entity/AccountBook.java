package com.liangqian.server.pojo.entity;

import com.liangqian.server.pojo.enums.BookType;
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
 * 账本表实体（对应表 {@code account_books}）
 * <p>
 * 名称在数据库层不设唯一索引，避免离线创建同名账本同步冲突；支持软删除墓碑。
 */
@Data
@Builder
@NoArgsConstructor
@AllArgsConstructor
@Table("account_books")
public class AccountBook {

    /**
     * 账本全局 ID（UUIDv7，主键）
     */
    @Id(keyType = KeyType.None)
    private UUID id;

    /**
     * 账本名称（数据库层不设名称唯一索引）
     */
    private String name;

    /**
     * 账本简介
     */
    private String description;

    /**
     * 账本封面媒体 ID（外键指向 media_assets.id）
     */
    private UUID coverAssetId;

    /**
     * 账本类型：personal / shared
     */
    private BookType type;

    /**
     * 所有者用户 ID
     */
    private UUID ownerUserId;

    /**
     * 账本排序值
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
