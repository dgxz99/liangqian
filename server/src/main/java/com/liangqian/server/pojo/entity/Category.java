package com.liangqian.server.pojo.entity;

import com.liangqian.server.pojo.enums.TransactionType;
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
 * 账本分类表实体（对应表 {@code categories}）
 * <p>
 * 单层扁平分类，按账本独立隔离；名称在数据库层不设唯一约束，由 UI 层防重。
 */
@Data
@Builder
@NoArgsConstructor
@AllArgsConstructor
@Table("categories")
public class Category {

    /**
     * 分类全局 ID（UUIDv7，主键）
     */
    @Id(keyType = KeyType.None)
    private UUID id;

    /**
     * 所属账本 ID
     */
    private UUID accountBookId;

    /**
     * 收支方向：expense / income
     */
    private TransactionType transactionType;

    /**
     * 分类名称（数据库层不设硬唯一约束）
     */
    private String name;

    /**
     * 内置图标标识
     */
    private String iconKey;

    /**
     * 语义色板标识（如 amber / blue / emerald）
     */
    private String colorKey;

    /**
     * 分类网格排序值
     */
    private Integer sortOrder;

    /**
     * 是否停用（新记账隐藏，历史账单与统计照常显示）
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
