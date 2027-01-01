package com.liangqian.server.service.impl;

import com.liangqian.server.mapper.UserMapper;
import com.liangqian.server.pojo.entity.User;
import com.liangqian.server.pojo.enums.UserStatus;
import com.liangqian.server.service.TokenVersionCacheService.UserAuthState;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;

import java.util.UUID;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.times;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

/**
 * {@link TokenVersionCacheServiceImpl} 单元测试
 * <p>
 * 通过 Mockito 模拟 {@link UserMapper} 验证 Caffeine 热缓存命中避免重复查库、
 * 单用户驱逐与整体清空后自动回源数据库，以及用户不存在时返回 null 且不缓存占位
 */
class TokenVersionCacheServiceImplTest {

    /**
     * 模拟的用户表 Mapper
     */
    private UserMapper userMapper;

    /**
     * 被测令牌版本热缓存服务
     */
    private TokenVersionCacheServiceImpl tokenVersionCacheService;

    /**
     * 初始化模拟 Mapper 与被测服务
     */
    @BeforeEach
    void setUp() {
        userMapper = mock(UserMapper.class);
        tokenVersionCacheService = new TokenVersionCacheServiceImpl(userMapper);
    }

    /**
     * 验证同一用户二次读取命中热缓存，仅首次回源数据库
     */
    @Test
    void shouldHitCacheAndAvoidRepeatedDatabaseQueries() {
        UUID userId = UUID.randomUUID();
        when(userMapper.selectOneById(userId)).thenReturn(buildUser(userId, UserStatus.ACTIVE, 3));

        UserAuthState first = tokenVersionCacheService.getAuthState(userId);
        UserAuthState second = tokenVersionCacheService.getAuthState(userId);

        assertEquals(UserStatus.ACTIVE, first.status());
        assertEquals(3, first.tokenVersion());
        assertEquals(first, second);
        verify(userMapper, times(1)).selectOneById(userId);
    }

    /**
     * 验证单用户驱逐后再次读取会重新回源数据库获取最新令牌版本
     */
    @Test
    void shouldReloadFromDatabaseAfterEvictUser() {
        UUID userId = UUID.randomUUID();
        when(userMapper.selectOneById(userId))
                .thenReturn(buildUser(userId, UserStatus.ACTIVE, 1))
                .thenReturn(buildUser(userId, UserStatus.ACTIVE, 2));

        UserAuthState cached = tokenVersionCacheService.getAuthState(userId);
        tokenVersionCacheService.evict(userId);
        UserAuthState reloaded = tokenVersionCacheService.getAuthState(userId);

        assertEquals(1, cached.tokenVersion());
        assertEquals(2, reloaded.tokenVersion());
        verify(userMapper, times(2)).selectOneById(userId);
    }

    /**
     * 验证清空全部缓存后多用户再次读取均重新回源数据库，模拟服务端重启不踢人
     */
    @Test
    void shouldReloadFromDatabaseAfterEvictAll() {
        UUID firstUserId = UUID.randomUUID();
        UUID secondUserId = UUID.randomUUID();
        when(userMapper.selectOneById(firstUserId)).thenReturn(buildUser(firstUserId, UserStatus.ACTIVE, 1));
        when(userMapper.selectOneById(secondUserId)).thenReturn(buildUser(secondUserId, UserStatus.ACTIVE, 2));

        tokenVersionCacheService.getAuthState(firstUserId);
        tokenVersionCacheService.getAuthState(secondUserId);
        tokenVersionCacheService.evictAll();

        assertEquals(1, tokenVersionCacheService.getAuthState(firstUserId).tokenVersion());
        assertEquals(2, tokenVersionCacheService.getAuthState(secondUserId).tokenVersion());
        verify(userMapper, times(2)).selectOneById(firstUserId);
        verify(userMapper, times(2)).selectOneById(secondUserId);
    }

    /**
     * 验证用户不存在时返回 null 且不写入负缓存，后续写入数据库后可立即读到
     */
    @Test
    void shouldReturnNullAndNotCacheWhenUserDoesNotExist() {
        UUID userId = UUID.randomUUID();
        when(userMapper.selectOneById(userId))
                .thenReturn(null)
                .thenReturn(buildUser(userId, UserStatus.ACTIVE, 1));

        assertNull(tokenVersionCacheService.getAuthState(userId));
        UserAuthState loaded = tokenVersionCacheService.getAuthState(userId);

        assertEquals(UserStatus.ACTIVE, loaded.status());
        assertEquals(1, loaded.tokenVersion());
        verify(userMapper, times(2)).selectOneById(userId);
    }

    /**
     * 构造测试用用户实体
     *
     * @param userId 用户 ID
     * @param status 账号状态
     * @param tokenVersion 令牌版本号
     * @return 用户实体
     */
    private User buildUser(UUID userId, UserStatus status, int tokenVersion) {
        return User.builder()
                .id(userId)
                .status(status)
                .tokenVersion(tokenVersion)
                .build();
    }
}
