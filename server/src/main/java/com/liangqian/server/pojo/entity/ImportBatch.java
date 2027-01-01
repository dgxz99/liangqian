package com.liangqian.server.pojo.entity;

import com.liangqian.server.pojo.enums.BillSource;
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
 * 第三方导入批次表实体（对应表 {@code import_batches}）
 * <p>
 * 记录每次账单导入的来源、文件名、成功与跳过条数，以及整批撤销时间。
 */
@Data
@Builder
@NoArgsConstructor
@AllArgsConstructor
@Table("import_batches")
public class ImportBatch {

    /**
     * 导入批次 ID（UUIDv7，主键）
     */
    @Id(keyType = KeyType.None)
    private UUID id;

    /**
     * 目标账本 ID
     */
    private UUID accountBookId;

    /**
     * 导入源：import_xiaomi / import_shark / import_generic
     */
    private BillSource source;

    /**
     * 原始导入文件名
     */
    private String fileName;

    /**
     * 成功导入账单条数
     */
    private Integer importedCount;

    /**
     * 因重复指纹跳过的条数
     */
    private Integer skippedCount;

    /**
     * 执行导入的用户 ID
     */
    private UUID createdByUserId;

    /**
     * 导入时间（UTC）
     */
    private OffsetDateTime createdAt;

    /**
     * LWW 更新时间戳（UTC）
     */
    private OffsetDateTime updatedAt;

    /**
     * 整批撤销时间（非空表示关联账单已批量软删除）
     */
    private OffsetDateTime rolledBackAt;
}
