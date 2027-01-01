package com.liangqian.server.service;

import java.util.UUID;

/**
 * 无状态 JWT 签发与统一校验服务
 * <p>
 * 供 HTTP 全局鉴权拦截器与未来 WebSocket 同步握手共同复用，签发与校验均不依赖当前 HTTP 请求上下文
 */
public interface AuthTokenService {

    /**
     * 为指定用户签发携带令牌版本号的无状态 JWT
     *
     * @param userId 用户 ID
     * @param tokenVersion 当前生效的令牌版本号
     * @return 签名后的 JWT 字符串
     */
    String issueToken(UUID userId, int tokenVersion);

    /**
     * 校验令牌并提取当前用户 ID
     * <p>
     * 支持传入携带可选 {@code Bearer } 前缀的授权头或裸令牌；依次校验签名、过期时间、载荷完整性、
     * 账号状态与令牌版本号，任一环节不通过均抛出对应业务异常
     *
     * @param authorizationOrRawToken 授权头或裸令牌
     * @return 校验通过的用户 ID
     */
    UUID verifyAndExtractUserId(String authorizationOrRawToken);
}
