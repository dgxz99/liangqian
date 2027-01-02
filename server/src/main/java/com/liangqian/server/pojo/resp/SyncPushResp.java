package com.liangqian.server.pojo.resp;

import io.swagger.v3.oas.annotations.media.Schema;
import lombok.AllArgsConstructor;
import lombok.Builder;
import lombok.Data;
import lombok.NoArgsConstructor;

import java.util.List;
import java.util.Map;
import java.util.UUID;

/**
 * 统一批量同步推送响应体
 */
@Data
@Builder
@NoArgsConstructor
@AllArgsConstructor
@Schema(description = "统一批量同步推送响应体")
public class SyncPushResp {

    /**
     * 逐条处理结果（严格保持客户端输入顺序）
     */
    @Schema(description = "逐条处理结果，严格保持客户端输入顺序")
    private List<SyncPushOpResultResp> results;

    /**
     * 每个已处理账本的最新事件游标水位
     */
    @Schema(description = "每个已处理账本的最新事件游标水位（key 为账本 ID，value 为最新 nextSeq）")
    private Map<UUID, Long> bookLatestSeqs;
}
