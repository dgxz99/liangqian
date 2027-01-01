package com.liangqian.server.pojo.entity;

import com.mybatisflex.annotation.Column;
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
 * 账本支付方式表实体（对应表 {@code payment_methods}）
 * <p>
 * 按账本可自定义；名称在数据库层不设唯一约束，由 UI 层防重。
 */
@Data
@Builder
@NoArgsConstructor
@AllArgsConstructor
@Table("payment_methods")
public class PaymentMethod {

    /**
     * 支付方式全局 ID（UUIDv7，主键）
     */
    @Id(keyType = KeyType.None)
    private UUID id;

    /**
     * 所属账本 ID
     */
    private UUID accountBookId;

    /**
     * 名称（如微信、支付宝、银行卡、花呗、现金）
     */
    private String name;

    /**
     * 图标与色标标识
     */
    private String iconKey;

    /**
     * 排序值
     */
    private Integer sortOrder;

    /**
     * 是否停用
     */
    @Column("is_archived")
    private Boolean isArchived;

    /**
     * 创建人用户 ID
     */
    private UUID createdByUserId;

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
