package com.liangqian.server.pojo.entity;

import com.liangqian.server.pojo.enums.MediaUsageType;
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
 * 统一媒体资源表实体（对应表 {@code media_assets}）
 * <p>
 * 覆盖头像、账本封面与账单图片附件；{@code sha256} 用于服务端物理去重与秒传。
 */
@Data
@Builder
@NoArgsConstructor
@AllArgsConstructor
@Table("media_assets")
public class MediaAsset {

    /**
     * 媒体全局 ID（UUIDv7，主键）
     */
    @Id(keyType = KeyType.None)
    private UUID id;

    /**
     * 上传者用户 ID
     */
    private UUID ownerUserId;

    /**
     * 所属账本 ID（用于下载鉴权；用户头像时为 null）
     */
    private UUID accountBookId;

    /**
     * 用途：avatar / book_cover / bill_attachment
     */
    private MediaUsageType usageType;

    /**
     * 文件内容 SHA-256 哈希，用于物理去重与秒传
     */
    private String sha256;

    /**
     * 逻辑存储键（由 ObjectStorage 解析）
     */
    private String storageKey;

    /**
     * MIME 类型（image/webp 或 image/jpeg 等）
     */
    private String mimeType;

    /**
     * 文件字节大小
     */
    private Long sizeBytes;

    /**
     * 图片像素宽度
     */
    private Integer width;

    /**
     * 图片像素高度
     */
    private Integer height;

    /**
     * 创建时间（UTC）
     */
    private OffsetDateTime createdAt;

    /**
     * 软删除墓碑时间戳（UTC）
     */
    private OffsetDateTime deletedAt;
}
