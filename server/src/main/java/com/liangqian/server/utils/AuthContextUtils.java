package com.liangqian.server.utils;

import com.liangqian.server.exception.BizException;
import com.liangqian.server.pojo.enums.ErrorCode;

import java.util.UUID;

/**
 * 当前登录用户上下文工具
 * <p>
 * 使用 {@link ThreadLocal} 保存已鉴权用户 ID，由全局鉴权拦截器在请求进入时写入、
 * 请求完成时清理，供后续 Controller 与 Service 一行获取当前登录用户
 */
public final class AuthContextUtils {

    /**
     * 当前线程绑定的已鉴权用户 ID
     */
    private static final ThreadLocal<UUID> CURRENT_USER_ID = new ThreadLocal<>();

    /**
     * 禁止实例化工具类
     */
    private AuthContextUtils() {
    }

    /**
     * 写入当前线程的已鉴权用户 ID
     *
     * @param userId 用户 ID
     */
    public static void setCurrentUserId(UUID userId) {
        CURRENT_USER_ID.set(userId);
    }

    /**
     * 获取当前线程的已鉴权用户 ID，未登录时抛出业务异常
     *
     * @return 当前登录用户 ID
     */
    public static UUID requireCurrentUserId() {
        UUID userId = CURRENT_USER_ID.get();
        if (userId == null) {
            throw new BizException(ErrorCode.UNAUTHORIZED, "请先登录");
        }
        return userId;
    }

    /**
     * 清理当前线程绑定的用户上下文，防止线程池复用导致上下文串号或内存泄漏
     */
    public static void clear() {
        CURRENT_USER_ID.remove();
    }
}
