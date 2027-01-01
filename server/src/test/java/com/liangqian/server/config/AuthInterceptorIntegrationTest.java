package com.liangqian.server.config;

import com.liangqian.server.mapper.UserMapper;
import com.liangqian.server.pojo.entity.User;
import com.liangqian.server.pojo.enums.ErrorCode;
import com.liangqian.server.pojo.enums.UserStatus;
import com.liangqian.server.pojo.resp.ApiResponse;
import com.liangqian.server.service.AuthTokenService;
import com.liangqian.server.service.TokenVersionCacheService;
import com.liangqian.server.utils.AuthContextUtils;
import com.liangqian.server.utils.UuidV7Utils;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.test.context.TestConfiguration;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Import;
import org.springframework.http.HttpHeaders;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.RequestBuilder;
import org.springframework.test.web.servlet.setup.MockMvcBuilders;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RestController;
import org.springframework.web.context.WebApplicationContext;

import javax.sql.DataSource;
import java.sql.Connection;
import java.sql.PreparedStatement;
import java.sql.SQLException;
import java.time.OffsetDateTime;
import java.time.ZoneOffset;
import java.time.temporal.ChronoUnit;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import java.util.UUID;

import static org.hamcrest.Matchers.nullValue;
import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

/**
 * 全局鉴权拦截器与无状态 JWT 认证集成测试
 * <p>
 * 使用真实 PostgreSQL 17 写入 {@code users} 表，覆盖有效令牌放行、缺失/篡改/格式非法令牌拒绝、
 * 令牌版本递增立即失效、账号注销立即失效、缓存清空模拟重启不踢人以及公开白名单免鉴权
 */
@SpringBootTest
@ActiveProfiles("test")
@Import(AuthInterceptorIntegrationTest.TestEndpointConfig.class)
class AuthInterceptorIntegrationTest {

    /**
     * 受保护测试端点路径
     */
    private static final String PROTECTED_PATH = "/api/v1/_test/protected";

    /**
     * 白名单公开测试端点路径
     */
    private static final String PUBLIC_PATH = "/api/v1/auth/password";

    @Autowired
    private WebApplicationContext webApplicationContext;

    @Autowired
    private DataSource dataSource;

    @Autowired
    private UserMapper userMapper;

    @Autowired
    private AuthTokenService authTokenService;

    @Autowired
    private TokenVersionCacheService tokenVersionCacheService;

    private MockMvc mockMvc;

    /**
     * 本次测试创建的用户 ID，用于用例结束后清理
     */
    private final List<UUID> createdUserIds = new ArrayList<>();

    /**
     * 构建包含完整拦截器与全局异常处理器的 MockMvc 环境
     */
    @BeforeEach
    void setUp() {
        mockMvc = MockMvcBuilders.webAppContextSetup(webApplicationContext).build();
    }

    /**
     * 清理认证缓存、线程上下文与本次测试写入的用户数据
     */
    @AfterEach
    void cleanUp() {
        tokenVersionCacheService.evictAll();
        AuthContextUtils.clear();
        for (UUID userId : createdUserIds) {
            userMapper.deleteById(userId);
        }
        createdUserIds.clear();
    }

    /**
     * 验证携带有效 Bearer JWT 访问受保护端点返回 200 且上下文暴露正确用户 ID
     */
    @Test
    void shouldAuthenticateValidBearerTokenAndExposeCurrentUserId() throws Exception {
        UUID userId = createUser(1, UserStatus.ACTIVE);
        String token = authTokenService.issueToken(userId, 1);

        mockMvc.perform(get(PROTECTED_PATH).header(HttpHeaders.AUTHORIZATION, "Bearer " + token))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.code").value(ErrorCode.OK.getCode()))
                .andExpect(jsonPath("$.data.userId").value(userId.toString()));
    }

    /**
     * 验证忽略大小写的 Bearer 前缀与裸令牌两种传入形式均可通过鉴权
     */
    @Test
    void shouldAcceptCaseInsensitiveBearerPrefixAndRawToken() throws Exception {
        UUID userId = createUser(1, UserStatus.ACTIVE);
        String token = authTokenService.issueToken(userId, 1);

        mockMvc.perform(get(PROTECTED_PATH).header(HttpHeaders.AUTHORIZATION, "bearer " + token))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.data.userId").value(userId.toString()));

        mockMvc.perform(get(PROTECTED_PATH).header(HttpHeaders.AUTHORIZATION, token))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.data.userId").value(userId.toString()));
    }

    /**
     * 验证缺失、空 Bearer、格式非法与签名被篡改的令牌均返回 HTTP 401 统一响应信封
     */
    @Test
    void shouldRejectMissingEmptyMalformedAndTamperedTokens() throws Exception {
        UUID userId = createUser(1, UserStatus.ACTIVE);
        String validToken = authTokenService.issueToken(userId, 1);
        String tamperedToken = validToken.substring(0, validToken.length() - 1) + (validToken.endsWith("A") ? "B" : "A");

        expectAuthError(get(PROTECTED_PATH), ErrorCode.UNAUTHORIZED);
        expectAuthError(get(PROTECTED_PATH).header(HttpHeaders.AUTHORIZATION, "Bearer "), ErrorCode.UNAUTHORIZED);
        expectAuthError(get(PROTECTED_PATH).header(HttpHeaders.AUTHORIZATION, "not-a-jwt"), ErrorCode.TOKEN_INVALID);
        expectAuthError(get(PROTECTED_PATH).header(HttpHeaders.AUTHORIZATION, "Bearer " + tamperedToken), ErrorCode.TOKEN_INVALID);
    }

    /**
     * 验证数据库递增 token_version 并驱逐缓存后旧令牌立即返回 401，新版本令牌正常返回 200
     */
    @Test
    void shouldRejectOldTokenVersionImmediatelyAfterEvictAndAcceptNewVersion() throws Exception {
        UUID userId = createUser(1, UserStatus.ACTIVE);
        String oldToken = authTokenService.issueToken(userId, 1);
        mockMvc.perform(get(PROTECTED_PATH).header(HttpHeaders.AUTHORIZATION, "Bearer " + oldToken))
                .andExpect(status().isOk());

        updateUserAuthState(userId, 2, UserStatus.ACTIVE);
        tokenVersionCacheService.evict(userId);

        expectAuthError(get(PROTECTED_PATH).header(HttpHeaders.AUTHORIZATION, "Bearer " + oldToken), ErrorCode.TOKEN_INVALID);

        String newToken = authTokenService.issueToken(userId, 2);
        mockMvc.perform(get(PROTECTED_PATH).header(HttpHeaders.AUTHORIZATION, "Bearer " + newToken))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.data.userId").value(userId.toString()));
    }

    /**
     * 验证账号状态变更为 cancelled 并驱逐缓存后原令牌立即返回 401
     */
    @Test
    void shouldRejectTokenImmediatelyWhenUserCancelled() throws Exception {
        UUID userId = createUser(1, UserStatus.ACTIVE);
        String token = authTokenService.issueToken(userId, 1);
        mockMvc.perform(get(PROTECTED_PATH).header(HttpHeaders.AUTHORIZATION, "Bearer " + token))
                .andExpect(status().isOk());

        updateUserAuthState(userId, 1, UserStatus.CANCELLED);
        tokenVersionCacheService.evict(userId);

        expectAuthError(get(PROTECTED_PATH).header(HttpHeaders.AUTHORIZATION, "Bearer " + token), ErrorCode.TOKEN_INVALID);
    }

    /**
     * 验证清空进程内缓存模拟服务端重启后，未过期且版本一致的令牌自动回源数据库并返回 200
     */
    @Test
    void shouldPassAuthenticationAfterEvictAllSimulatingServerRestart() throws Exception {
        UUID userId = createUser(2, UserStatus.ACTIVE);
        String token = authTokenService.issueToken(userId, 2);
        mockMvc.perform(get(PROTECTED_PATH).header(HttpHeaders.AUTHORIZATION, "Bearer " + token))
                .andExpect(status().isOk());

        tokenVersionCacheService.evictAll();

        mockMvc.perform(get(PROTECTED_PATH).header(HttpHeaders.AUTHORIZATION, "Bearer " + token))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.data.userId").value(userId.toString()));
    }

    /**
     * 验证公开白名单路径无需携带令牌即可访问
     */
    @Test
    void shouldAllowPublicWhitelistPathWithoutToken() throws Exception {
        mockMvc.perform(post(PUBLIC_PATH))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.code").value(ErrorCode.OK.getCode()))
                .andExpect(jsonPath("$.data").value("public"));
    }

    /**
     * 断言请求返回未授权 HTTP 状态码与统一响应信封错误码
     *
     * @param requestBuilder 请求构造器
     * @param expectedErrorCode 期望错误码
     */
    private void expectAuthError(RequestBuilder requestBuilder, ErrorCode expectedErrorCode) throws Exception {
        mockMvc.perform(requestBuilder)
                .andExpect(status().isUnauthorized())
                .andExpect(jsonPath("$.code").value(expectedErrorCode.getCode()))
                .andExpect(jsonPath("$.message").isNotEmpty())
                .andExpect(jsonPath("$.data").value(nullValue()));
    }

    /**
     * 写入活跃或指定状态的测试用户
     *
     * @param tokenVersion 初始令牌版本号
     * @param status 账号状态
     * @return 新创建的用户 ID
     */
    private UUID createUser(int tokenVersion, UserStatus status) {
        UUID userId = UuidV7Utils.nextId();
        OffsetDateTime now = OffsetDateTime.now(ZoneOffset.UTC).truncatedTo(ChronoUnit.MICROS);
        User user = User.builder()
                .id(userId)
                .email("auth-" + userId + "@test.liangqian.local")
                .nickname("鉴权集成测试用户")
                .tokenVersion(tokenVersion)
                .status(status)
                .createdAt(now)
                .updatedAt(now)
                .build();
        assertEquals(1, userMapper.insert(user));
        createdUserIds.add(userId);
        return userId;
    }

    /**
     * 直接更新数据库中的用户令牌版本号与账号状态，模拟改密、退出其他设备或注销账号后的落库结果
     *
     * @param userId 用户 ID
     * @param tokenVersion 新令牌版本号
     * @param status 新账号状态
     */
    private void updateUserAuthState(UUID userId, int tokenVersion, UserStatus status) throws SQLException {
        try (Connection connection = dataSource.getConnection()) {
            connection.setAutoCommit(true);
            try (PreparedStatement ps = connection.prepareStatement("UPDATE users SET token_version = ?, status = ? WHERE id = ?")) {
                ps.setInt(1, tokenVersion);
                ps.setString(2, status.getDbValue());
                ps.setObject(3, userId);
                assertEquals(1, ps.executeUpdate());
            }
        }
    }

    /**
     * 注册集成测试专用控制器
     */
    @TestConfiguration
    static class TestEndpointConfig {

        /**
         * 注册暴露受保护端点与白名单公开端点的测试控制器
         *
         * @return 测试控制器
         */
        @Bean
        TestEndpointController testEndpointController() {
            return new TestEndpointController();
        }
    }

    /**
     * 测试专用控制器
     */
    @RestController
    static class TestEndpointController {

        /**
         * 受保护测试端点，返回当前鉴权用户 ID
         *
         * @return 当前用户 ID 信息
         */
        @GetMapping(PROTECTED_PATH)
        public ApiResponse<Map<String, String>> protectedEndpoint() {
            UUID currentUserId = AuthContextUtils.requireCurrentUserId();
            return ApiResponse.ok(Map.of("userId", currentUserId.toString()));
        }

        /**
         * 公开白名单测试端点
         *
         * @return 固定公开响应
         */
        @PostMapping(PUBLIC_PATH)
        public ApiResponse<String> publicEndpoint() {
            return ApiResponse.ok("public");
        }
    }
}
