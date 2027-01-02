package com.liangqian.server.pojo.req;

import io.swagger.v3.oas.annotations.media.Schema;
import jakarta.validation.Valid;
import jakarta.validation.constraints.NotEmpty;
import jakarta.validation.constraints.Size;
import lombok.Data;

import java.util.List;

/**
 * 统一批量同步推送请求体
 */
@Data
@Schema(description = "统一批量同步推送请求体")
public class SyncPushReq {

    /**
     * 待处理的同步操作列表（保持客户端输入顺序）
     */
    @NotEmpty(message = "同步操作列表不能为空")
    @Size(max = 200, message = "单批同步操作不能超过 200 条")
    @Schema(description = "同步操作列表，单批最多 200 条，响应按输入顺序逐条返回结果")
    private List<@Valid SyncPushOpReq> operations;
}
