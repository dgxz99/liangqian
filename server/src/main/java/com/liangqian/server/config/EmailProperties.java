package com.liangqian.server.config;

import lombok.Getter;
import lombok.Setter;
import org.springframework.boot.context.properties.ConfigurationProperties;
import org.springframework.stereotype.Component;

/**
 * 邮件发信配置属性
 * <p>
 * 绑定 {@code liangqian.email} 前缀配置，控制发信模式（开发/测试 Stub 或生产 SMTP）与发件人地址。
 */
@Getter
@Setter
@Component
@ConfigurationProperties(prefix = "liangqian.email")
public class EmailProperties {

    /**
     * 发信模式：{@code stub}（开发/测试日志输出）或 {@code smtp}（生产真实发送），默认 {@code stub}
     */
    private String mode = "stub";

    /**
     * 邮件发件人地址，默认 {@code no-reply@liangqian.local}
     */
    private String from = "no-reply@liangqian.local";
}
