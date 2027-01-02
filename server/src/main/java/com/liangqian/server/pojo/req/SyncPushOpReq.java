package com.liangqian.server.pojo.req;

import com.liangqian.server.pojo.enums.SyncEntityType;
import com.liangqian.server.pojo.enums.SyncOpType;
import io.swagger.v3.oas.annotations.media.Schema;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;
import lombok.Data;
import tools.jackson.databind.JsonNode;

import java.time.OffsetDateTime;
import java.util.UUID;

/**
 * 单条同步推送操作请求项
 */
@Data
@Schema(description = "单条同步推送操作请求项")
public class SyncPushOpReq {

    /**
     * 客户端生成的幂等操作 ID
     */
    @NotBlank(message = "客户端操作 ID 不能为空")
    @Size(max = 128, message = "客户端操作 ID 长度不能超过 128 个字符")
    @Schema(description = "客户端生成的幂等操作 ID，按 (user_id, client_op_id) 去重", example = "op-0190f5d2")
    private String clientOpId;

    /**
     * 目标账本 ID
     */
    @NotNull(message = "目标账本 ID 不能为空")
    @Schema(description = "目标账本 ID（UUIDv7）")
    private UUID accountBookId;

    /**
     * 被同步实体类型
     */
    @NotNull(message = "同步实体类型不能为空")
    @Schema(description = "同步实体类型：account_book / category / payment_method / bill / budget / import_batch / bill_attachment", example = "bill")
    private SyncEntityType entityType;

    /**
     * 被同步实体 ID
     */
    @NotNull(message = "同步实体 ID 不能为空")
    @Schema(description = "被同步实体 ID（UUIDv7）")
    private UUID entityId;

    /**
     * 同步操作类型
     */
    @NotNull(message = "同步操作类型不能为空")
    @Schema(description = "同步操作类型：UPSERT / DELETE / IMPORT_BATCH_ROLLBACK", example = "UPSERT")
    private SyncOpType opType;

    /**
     * 客户端记录的实体最后更新时间
     */
    @NotNull(message = "客户端更新时间不能为空")
    @Schema(description = "客户端记录的实体最后更新时间（ISO-8601，超前服务端 5 分钟以上将被钳制）", example = "2026-12-01T10:00:00Z")
    private OffsetDateTime clientUpdatedAt;

    /**
     * 完整实体快照或撤销参数载荷
     */
    @Schema(description = "完整实体快照或撤销参数载荷 JSON（UPSERT 必填，DELETE 可空）")
    private JsonNode payload;
}
