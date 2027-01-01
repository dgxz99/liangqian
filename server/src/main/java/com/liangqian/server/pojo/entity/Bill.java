package com.liangqian.server.pojo.entity;

import com.liangqian.server.pojo.enums.BillSource;
import com.liangqian.server.pojo.enums.TransactionType;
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
 * 核心账单表实体（对应表 {@code bills}）
 * <p>
 * 金额使用整数分并受数据库 CHECK 约束；支持全实体 LWW 与软删除墓碑。
 */
@Data
@Builder
@NoArgsConstructor
@AllArgsConstructor
@Table("bills")
public class Bill {

    /**
     * 账单全局 ID（UUIDv7，主键）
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
     * 金额（整数分，1 <= amountCents <= 99_999_999_999）
     */
    private Long amountCents;

    /**
     * 业务发生时间（原始保留，不参与时钟钳制）
     */
    private OffsetDateTime occurredAt;

    /**
     * 关联分类 ID（可空，兜底展示“未分类”）
     */
    private UUID categoryId;

    /**
     * 关联支付方式 ID（可空）
     */
    private UUID paymentMethodId;

    /**
     * 商户 / 交易对方
     */
    private String merchant;

    /**
     * 个人备注
     */
    private String remark;

    /**
     * 来源：manual / import_xiaomi / import_shark / import_generic / auto_capture / ocr
     */
    private BillSource source;

    /**
     * 外部来源唯一单号 / 引用
     */
    private String externalRef;

    /**
     * 防重指纹（sha256(bookId + occurredAtMinute + type + amountCents + merchant + source)）
     */
    private String dedupHash;

    /**
     * 所属导入批次 ID
     */
    private UUID importBatchId;

    /**
     * 记账人用户 ID
     */
    private UUID createdByUserId;

    /**
     * 最后修改人用户 ID
     */
    private UUID updatedByUserId;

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
