package com.liangqian.server.service;

import com.liangqian.server.pojo.req.SyncPushReq;
import com.liangqian.server.pojo.resp.SyncPushResp;

/**
 * 统一同步网关服务
 * <p>
 * 负责批量同步推送的幂等去重、账本分桶独立事务、新账本自动认领、批内依赖拓扑排序、
 * 全实体 LWW 合并、时钟偏移钳制、导入批次原子撤销与账本事件序号分配。
 */
public interface SyncService {

    /**
     * 处理批量同步推送请求
     *
     * @param req 批量同步推送请求体
     * @return 按客户端输入顺序逐条返回的处理结果与各账本最新游标水位
     */
    SyncPushResp push(SyncPushReq req);
}
