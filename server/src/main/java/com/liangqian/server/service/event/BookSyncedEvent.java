package com.liangqian.server.service.event;

import java.util.UUID;

/**
 * 账本同步写入提交事件
 * <p>
 * 在单账本事务内产生新同步事件并推进游标后发布，供 WebSocket 唤醒模块通过
 * {@code @TransactionalEventListener(phase = AFTER_COMMIT)} 在事务提交后广播极简唤醒帧。
 *
 * @param accountBookId 发生同步变更的账本 ID
 * @param operatorUserId 触发本次变更的操作用户 ID
 * @param latestSeq 账本本次分配后的最新事件序号
 */
public record BookSyncedEvent(UUID accountBookId, UUID operatorUserId, long latestSeq) {
}
