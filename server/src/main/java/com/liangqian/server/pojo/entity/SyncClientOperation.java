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
 * 客户端操作幂等表实体（对应表 {@code sync_client_operations}）
 * <p>
 * 采用 {@code (user_id, client_op_id)} 联合主键，防止弱网重试重复生成同步事件。
 */
@Data
@Builder
@NoArgsConstructor
@AllArgsConstructor
@Table("sync_client_operations")
public class SyncClientOperation {

    /**
     * 操作用户 ID（联合主键之一）
     */
    @Id(keyType = KeyType.None)
    private UUID userId;

    /**
     * 客户端幂等操作 ID（联合主键之一）
     */
    @Id(keyType = KeyType.None)
    private String clientOpId;

    /**
     * 目标账本 ID
     */
    private UUID accountBookId;

    /**
     * 操作受理状态
     */
    private String status;

    /**
     * 创建时间（UTC）
     */
    private OffsetDateTime createdAt;
}
