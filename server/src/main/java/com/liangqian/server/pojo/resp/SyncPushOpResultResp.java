package com.liangqian.server.pojo.resp;

import com.liangqian.server.pojo.enums.SyncEntityType;
import com.liangqian.server.pojo.enums.SyncOpResultStatus;
import io.swagger.v3.oas.annotations.media.Schema;
import lombok.AllArgsConstructor;
import lombok.Builder;
import lombok.Data;
import lombok.NoArgsConstructor;

import java.util.UUID;

/**
 * 单条同步推送操作处理结果响应体
 */
@Data
@Builder
@NoArgsConstructor
@AllArgsConstructor
@Schema(description = "单条同步推送操作处理结果响应体")
public class SyncPushOpResultResp {

    /**
     * 客户端幂等操作 ID
     */
    @Schema(description = "客户端幂等操作 ID")
    private String clientOpId;

    /**
     * 目标账本 ID
     */
    @Schema(description = "目标账本 ID")
    private UUID accountBookId;

    /**
     * 同步实体类型
     */
    @Schema(description = "同步实体类型")
    private SyncEntityType entityType;

    /**
     * 请求中的同步实体 ID
     */
    @Schema(description = "请求中的同步实体 ID")
    private UUID entityId;

    /**
     * 服务端胜出实体主键（预算按业务键合并时可能不同于请求 entityId）
     */
    @Schema(description = "服务端胜出实体主键，预算按业务键合并时返回既有胜出主键")
    private UUID resolvedEntityId;

    /**
     * 处理结果状态
     */
    @Schema(description = "处理结果状态：APPLIED / DUPLICATE_ACCEPTED / IGNORED_STALE / REJECTED")
    private SyncOpResultStatus status;

    /**
     * 成功写入后分配的账本事件序号
     */
    @Schema(description = "成功写入后分配的账本事件序号，未生成事件时为 null")
    private Long seq;

    /**
     * 拒绝时的语义错误码
     */
    @Schema(description = "拒绝时的语义错误码，例如 BOOK_ACCESS_REVOKED / FORBIDDEN / VALIDATION_ERROR / NOT_FOUND")
    private String errorCode;

    /**
     * 拒绝或说明性提示信息
     */
    @Schema(description = "拒绝或说明性提示信息")
    private String message;
}
