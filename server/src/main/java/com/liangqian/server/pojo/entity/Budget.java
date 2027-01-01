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
 * 月度预算配置表实体（对应表 {@code budgets}）
 * <p>
 * 通过业务唯一键 {@code (account_book_id, budget_scope_key)} 支撑 LWW 合并，
 * 预算作用域键取 {@code DEFAULT} 或 {@code YYYY-MM}。
 */
@Data
@Builder
@NoArgsConstructor
@AllArgsConstructor
@Table("budgets")
public class Budget {

    /**
     * 预算全局 ID（UUIDv7，主键）
     */
    @Id(keyType = KeyType.None)
    private UUID id;

    /**
     * 所属账本 ID
     */
    private UUID accountBookId;

    /**
     * 生效作用域键：DEFAULT 或 YYYY-MM
     */
    private String budgetScopeKey;

    /**
     * 预算目标金额（整数分，1 <= amountCents <= 99_999_999_999）
     */
    private Long amountCents;

    /**
     * 最后设置人用户 ID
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
