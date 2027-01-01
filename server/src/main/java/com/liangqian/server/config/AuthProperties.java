package com.liangqian.server.config;

import lombok.Getter;
import lombok.Setter;
import org.springframework.boot.context.properties.ConfigurationProperties;
import org.springframework.stereotype.Component;

/**
 * 认证与令牌安全配置属性
 * <p>
 * 绑定 {@code liangqian.auth} 前缀配置，集中管理登录令牌有效期与邮箱验证码风控参数。
 */
@Getter
@Setter
@Component
@ConfigurationProperties(prefix = "liangqian.auth")
public class AuthProperties {

    /**
     * 登录令牌默认有效期（秒），默认 30 天
     */
    private long jwtTimeoutSeconds = 2592000L;

    /**
     * 邮箱验证码风控配置
     */
    private EmailCode emailCode = new EmailCode();

    /**
     * 邮箱验证码风控参数
     */
    @Getter
    @Setter
    public static class EmailCode {

        /**
         * 验证码有效期（秒），默认 5 分钟
         */
        private long ttlSeconds = 300L;

        /**
         * 同一邮箱重发冷却期（秒），默认 60 秒
         */
        private long cooldownSeconds = 60L;

        /**
         * 单个验证码允许的最大失败次数，默认 5 次
         */
        private int maxAttempts = 5;
    }
}
