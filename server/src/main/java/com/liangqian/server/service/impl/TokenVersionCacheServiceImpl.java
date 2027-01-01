package com.liangqian.server.service.impl;

import com.github.benmanes.caffeine.cache.Cache;
import com.github.benmanes.caffeine.cache.Caffeine;
import com.liangqian.server.mapper.UserMapper;
import com.liangqian.server.pojo.entity.User;
import com.liangqian.server.service.TokenVersionCacheService;
import org.springframework.stereotype.Service;

import java.time.Duration;
import java.util.UUID;

/**
 * 基于有界 Caffeine 的用户令牌版本热缓存实现
 * <p>
 * 缓存容量上限 10,000、写入后 60 秒过期，用户不存在时不写入缓存避免负缓存误伤刚注册用户；
 * 数据库更新令牌版本或账号状态后通过 {@link #evict(UUID)} 立即淘汰对应条目
 */
@Service
public class TokenVersionCacheServiceImpl implements TokenVersionCacheService {

    /**
     * 缓存最大容量，限制低配容器下的内存占用
     */
    private static final long CACHE_MAXIMUM_SIZE = 10_000L;

    /**
     * 缓存写入后过期时间（秒）
     */
    private static final long CACHE_TTL_SECONDS = 60L;

    /**
     * 用户表 Mapper，用于缓存未命中时回源查询
     */
    private final UserMapper userMapper;

    /**
     * 用户鉴权状态缓存，key 为用户 ID，value 为账号状态与令牌版本快照
     */
    private final Cache<UUID, UserAuthState> authStateCache;

    /**
     * 构造用户令牌版本热缓存服务
     *
     * @param userMapper 用户表 Mapper
     */
    public TokenVersionCacheServiceImpl(UserMapper userMapper) {
        this.userMapper = userMapper;
        this.authStateCache = Caffeine.newBuilder()
                .maximumSize(CACHE_MAXIMUM_SIZE)
                .expireAfterWrite(Duration.ofSeconds(CACHE_TTL_SECONDS))
                .build();
    }

    /**
     * 获取用户当前鉴权状态
     * <p>
     * 优先命中进程内 Caffeine 缓存；未命中时回源 {@code users} 表并回填缓存，
     * 数据库不存在该用户时返回 null 且不写入占位缓存
     *
     * @param userId 用户 ID
     * @return 用户鉴权状态，用户不存在或参数为空时返回 null
     */
    @Override
    public UserAuthState getAuthState(UUID userId) {
        if (userId == null) {
            return null;
        }
        return authStateCache.get(userId, key -> {
            User user = userMapper.selectOneById(key);
            if (user == null || user.getStatus() == null) {
                return null;
            }
            int tokenVersion = user.getTokenVersion() == null ? 0 : user.getTokenVersion();
            return new UserAuthState(user.getStatus(), tokenVersion);
        });
    }

    /**
     * 驱逐指定用户的鉴权状态缓存
     *
     * @param userId 用户 ID
     */
    @Override
    public void evict(UUID userId) {
        if (userId != null) {
            authStateCache.invalidate(userId);
        }
    }

    /**
     * 清空全部用户鉴权状态缓存
     */
    @Override
    public void evictAll() {
        authStateCache.invalidateAll();
    }
}
