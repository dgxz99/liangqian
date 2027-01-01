package com.liangqian.server.service.impl;

import cn.dev33.satoken.jwt.SaJwtUtil;
import cn.dev33.satoken.stp.StpLogic;
import cn.hutool.json.JSONObject;
import com.liangqian.server.config.AuthProperties;
import com.liangqian.server.exception.BizException;
import com.liangqian.server.pojo.enums.ErrorCode;
import com.liangqian.server.pojo.enums.UserStatus;
import com.liangqian.server.service.AuthTokenService;
import com.liangqian.server.service.TokenVersionCacheService;
import com.liangqian.server.service.TokenVersionCacheService.UserAuthState;
import lombok.extern.slf4j.Slf4j;
import org.springframework.stereotype.Service;

import java.util.Map;
import java.util.UUID;

/**
 * 基于 Sa-Token 无状态 JWT 的令牌签发与校验实现
 * <p>
 * 签发时通过 {@link StpLogic}（{@code StpLogicJwtForStateless}）生成携带登录 ID 与扩展字段
 * {@code tv}（tokenVersion）的 JWT；校验时直接按传入令牌解析载荷，不读取当前请求上下文，
 * 因而可同时服务于 HTTP 拦截器、WebSocket 握手与纯单元测试
 */
@Slf4j
@Service
public class AuthTokenServiceImpl implements AuthTokenService {

    /**
     * Bearer 授权前缀（统一按小写匹配并忽略大小写）
     */
    private static final String BEARER_PREFIX = "bearer ";

    /**
     * JWT 扩展载荷中令牌版本号的字段名
     */
    private static final String CLAIM_TOKEN_VERSION = "tv";

    /**
     * 无状态 JWT 默认设备类型标识
     */
    private static final String DEFAULT_DEVICE_TYPE = "server";

    /**
     * 登录态无效统一提示
     */
    private static final String TOKEN_INVALID_MESSAGE = "登录态已失效，请重新登录";

    /**
     * Sa-Token 登录逻辑，实际为无状态 JWT 实现
     */
    private final StpLogic stpLogic;

    /**
     * 认证配置属性
     */
    private final AuthProperties authProperties;

    /**
     * 用户令牌版本热缓存服务
     */
    private final TokenVersionCacheService tokenVersionCacheService;

    /**
     * 构造无状态 JWT 认证服务
     *
     * @param stpLogic Sa-Token 登录逻辑
     * @param authProperties 认证配置属性
     * @param tokenVersionCacheService 用户令牌版本热缓存服务
     */
    public AuthTokenServiceImpl(StpLogic stpLogic, AuthProperties authProperties, TokenVersionCacheService tokenVersionCacheService) {
        this.stpLogic = stpLogic;
        this.authProperties = authProperties;
        this.tokenVersionCacheService = tokenVersionCacheService;
    }

    /**
     * 为指定用户签发携带令牌版本号的无状态 JWT
     *
     * @param userId 用户 ID
     * @param tokenVersion 当前生效的令牌版本号
     * @return 签名后的 JWT 字符串
     */
    @Override
    public String issueToken(UUID userId, int tokenVersion) {
        long timeoutSeconds = Math.max(1L, authProperties.getJwtTimeoutSeconds());
        Map<String, Object> extraData = Map.of(CLAIM_TOKEN_VERSION, tokenVersion);
        return stpLogic.createTokenValue(userId.toString(), DEFAULT_DEVICE_TYPE, timeoutSeconds, extraData);
    }

    /**
     * 校验令牌并提取当前用户 ID
     * <p>
     * 按步骤执行：剥离可选 Bearer 前缀、解析并验签验过期、校验载荷完整性、
     * 读取热缓存或回源数据库校验账号状态与令牌版本号；全程日志不打印明文令牌
     *
     * @param authorizationOrRawToken 授权头或裸令牌
     * @return 校验通过的用户 ID
     */
    @Override
    public UUID verifyAndExtractUserId(String authorizationOrRawToken) {
        // 步骤 1：校验令牌非空并剥离可选 Bearer 前缀（忽略大小写）
        if (authorizationOrRawToken == null || authorizationOrRawToken.isBlank()) {
            throw new BizException(ErrorCode.UNAUTHORIZED, "请先登录");
        }
        String token = authorizationOrRawToken.trim();
        if (token.isEmpty() || token.equalsIgnoreCase("bearer")) {
            throw new BizException(ErrorCode.UNAUTHORIZED, "请先登录");
        }
        if (token.length() > BEARER_PREFIX.length() && token.regionMatches(true, 0, BEARER_PREFIX, 0, BEARER_PREFIX.length())) {
            token = token.substring(BEARER_PREFIX.length()).trim();
        }
        if (token.isEmpty()) {
            throw new BizException(ErrorCode.UNAUTHORIZED, "请先登录");
        }

        // 步骤 2：直接按传入令牌解析载荷，校验签名、过期时间与登录类型，不依赖当前请求上下文
        JSONObject payloads;
        try {
            String secretKey = stpLogic.getConfigOrGlobal().getJwtSecretKey();
            payloads = SaJwtUtil.getPayloads(token, stpLogic.getLoginType(), secretKey);
        } catch (RuntimeException ex) {
            // SaJwtException 消息包含明文 token，仅记录异常类型避免泄漏令牌
            log.warn("JWT 解析、验签或过期校验失败，拒绝鉴权，errorType={}", ex.getClass().getSimpleName());
            throw new BizException(ErrorCode.TOKEN_INVALID, TOKEN_INVALID_MESSAGE);
        }

        // 步骤 3：校验登录 ID 与令牌版本扩展载荷完整且类型合法
        String loginId = payloads.getStr(SaJwtUtil.LOGIN_ID);
        Object tokenVersionValue = payloads.get(CLAIM_TOKEN_VERSION);
        if (loginId == null || loginId.isBlank() || !(tokenVersionValue instanceof Number tokenVersionNumber)) {
            log.warn("JWT 载荷缺损或字段类型非法，拒绝鉴权");
            throw new BizException(ErrorCode.TOKEN_INVALID, TOKEN_INVALID_MESSAGE);
        }
        UUID userId;
        try {
            userId = UUID.fromString(loginId);
        } catch (IllegalArgumentException ex) {
            log.warn("JWT 登录标识不是合法 UUID，拒绝鉴权");
            throw new BizException(ErrorCode.TOKEN_INVALID, TOKEN_INVALID_MESSAGE);
        }
        int jwtTokenVersion = tokenVersionNumber.intValue();

        // 步骤 4：读取热缓存（未命中回源数据库），账号必须为 active 且令牌版本号一致
        UserAuthState authState = tokenVersionCacheService.getAuthState(userId);
        if (authState == null || authState.status() != UserStatus.ACTIVE || authState.tokenVersion() != jwtTokenVersion) {
            log.warn("JWT 对应用户状态或令牌版本校验未通过，拒绝鉴权，userId={}，jwtTokenVersion={}，userStatus={}，currentTokenVersion={}",
                    userId, jwtTokenVersion, authState == null ? "NOT_FOUND" : authState.status(), authState == null ? null : authState.tokenVersion());
            throw new BizException(ErrorCode.TOKEN_INVALID, TOKEN_INVALID_MESSAGE);
        }
        return userId;
    }
}
