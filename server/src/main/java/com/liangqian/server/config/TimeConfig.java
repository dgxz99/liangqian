package com.liangqian.server.config;

import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;

import java.time.Clock;

/**
 * 可控时钟配置
 * <p>
 * 统一注册 UTC 系统时钟 Bean，便于业务组件与测试注入固定时钟。
 */
@Configuration
public class TimeConfig {

    /**
     * 注册系统 UTC 时钟
     *
     * @return UTC 系统时钟
     */
    @Bean
    public Clock clock() {
        return Clock.systemUTC();
    }
}
