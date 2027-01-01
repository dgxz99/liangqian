package com.liangqian.server.config;

import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.security.crypto.bcrypt.BCryptPasswordEncoder;
import org.springframework.security.crypto.password.PasswordEncoder;

/**
 * 密码编码器配置
 * <p>
 * 使用 Spring Security 官方维护的 {@code spring-security-crypto} 模块提供 BCrypt 密码哈希实现，
 * 避免依赖 Sa-Token 中已标记弃用的内置 {@code BCrypt} 工具类，同时便于后续平滑升级摘要算法或代价因子。
 */
@Configuration
public class PasswordEncoderConfig {

    /**
     * BCrypt 哈希计算代价因子
     */
    private static final int BCRYPT_STRENGTH = 10;

    /**
     * 注册全局密码编码器 Bean
     *
     * @return BCrypt 密码编码器
     */
    @Bean
    public PasswordEncoder passwordEncoder() {
        return new BCryptPasswordEncoder(BCRYPT_STRENGTH);
    }
}
