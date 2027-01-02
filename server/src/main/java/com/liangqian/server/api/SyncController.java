package com.liangqian.server.api;

import com.liangqian.server.pojo.req.SyncPushReq;
import com.liangqian.server.pojo.resp.ApiResponse;
import com.liangqian.server.pojo.resp.SyncPushResp;
import com.liangqian.server.service.SyncService;
import io.swagger.v3.oas.annotations.Operation;
import io.swagger.v3.oas.annotations.tags.Tag;
import jakarta.validation.Valid;
import lombok.RequiredArgsConstructor;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

/**
 * 统一同步网关控制器
 * <p>
 * 提供批量离线变更推送接口，按账本分桶独立事务落库并返回严格按输入顺序排列的逐条处理结果。
 */
@RestController
@RequiredArgsConstructor
@RequestMapping("/api/v1/sync")
@Tag(name = "统一同步网关", description = "多端离线变更批量推送、幂等去重、LWW 合并与批次撤销")
public class SyncController {

    /**
     * 统一同步网关服务
     */
    private final SyncService syncService;

    /**
     * 批量推送离线同步操作
     * <p>
     * 单批最多 200 条操作，按账本分桶独立事务处理；无权账本返回 BOOK_ACCESS_REVOKED 且不阻塞同批其他合法账本。
     *
     * @param req 批量同步推送请求体
     * @return 按输入顺序返回的逐条处理结果与各账本最新游标水位响应信封
     */
    @PostMapping("/push")
    @Operation(summary = "批量同步推送", description = "按账本分桶独立事务处理离线变更，支持幂等去重、新账本自动认领、拓扑排序、LWW 合并与导入批次撤销")
    public ApiResponse<SyncPushResp> push(@Valid @RequestBody SyncPushReq req) {
        return ApiResponse.ok(syncService.push(req));
    }
}
