package com.liangqian.server.service;

import com.liangqian.server.pojo.enums.UserStatus;

import java.util.UUID;

/**
 * 用户令牌版本与账号状态热缓存服务
 * <p>
 * 进程内 Caffeine 缓存承载鉴权热读，未命中时回源 {@code users} 表；
 * 改密、重置密码、退出其他设备与注销账号更新数据库后由业务侧主动驱逐，确保旧令牌毫秒级失效
 */
public interface TokenVersionCacheService {

    /**
     * 用户鉴权状态快照
     *
     * @param status 账号状态
     * @param tokenVersion 当前生效的令牌版本号
     */
    record UserAuthState(UserStatus status, int tokenVersion) {
    }

    /**
     * 获取用户当前鉴权状态
     *
     * @param userId 用户 ID
     * @return 用户鉴权状态，用户不存在时返回 null
     */
    UserAuthState getAuthState(UUID userId);

    /**
     * 驱逐单个用户的鉴权状态缓存
     *
     * @param userId 用户 ID
     */
    void evict(UUID userId);

    /**
     * 清空全部用户鉴权状态缓存
     */
    void evictAll();
}
