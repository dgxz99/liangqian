package com.liangqian.server.pojo.enums;

/**
 * 单条同步推送操作的处理结果状态
 * <p>
 * 用于区分写入生效、幂等重复、旧时间戳或墓碑忽略与业务校验拒绝四类处理结局，
 * 客户端可据此决定是否清理本地 outbox 或提示用户修正数据。
 */
public enum SyncOpResultStatus {

    /**
     * 写入生效并生成对应账本同步事件
     */
    APPLIED,

    /**
     * (user_id, client_op_id) 幂等重复命中，不重发事件且不递增 seq
     */
    DUPLICATE_ACCEPTED,

    /**
     * 旧时间戳或删除墓碑防复活规则忽略，不生成事件且不递增 seq
     */
    IGNORED_STALE,

    /**
     * 无权账本、权限不足或字段业务校验失败被拒绝
     */
    REJECTED
}
