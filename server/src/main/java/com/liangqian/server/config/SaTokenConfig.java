package com.liangqian.server.config;

import cn.dev33.satoken.jwt.StpLogicJwtForStateless;
import cn.dev33.satoken.stp.StpLogic;
import org.springframework.beans.factory.ObjectProvider;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.web.servlet.config.annotation.InterceptorRegistry;
import org.springframework.web.servlet.config.annotation.WebMvcConfigurer;

/**
 * Sa-Token 无状态 JWT 与全局鉴权拦截器配置
 * <p>
 * 注册 {@link StpLogicJwtForStateless} 作为 Sa-Token 登录逻辑实现，并将 {@link AuthInterceptor}
 * 挂载到全部 {@code /api/v1/**} 受保护路由，仅放行注册、登录、发送验证码与重置密码白名单接口
 */
@Configuration
public class SaTokenConfig implements WebMvcConfigurer {

    /**
     * 无需鉴权的公开接口白名单
     */
    private static final String[] PUBLIC_AUTH_PATHS = {
            "/api/v1/auth/email-codes",
            "/api/v1/auth/users",
            "/api/v1/auth/sessions/email-code",
            "/api/v1/auth/sessions/password",
            "/api/v1/auth/password"
    };

    /**
     * 全局鉴权拦截器提供者，延迟解析以打断与 {@code StpLogic} Bean 的循环依赖
     */
    private final ObjectProvider<AuthInterceptor> authInterceptorProvider;

    /**
     * 构造 Sa-Token 配置
     *
     * @param authInterceptorProvider 全局鉴权拦截器提供者
     */
    public SaTokenConfig(ObjectProvider<AuthInterceptor> authInterceptorProvider) {
        this.authInterceptorProvider = authInterceptorProvider;
    }

    /**
     * 注册无状态 JWT 登录逻辑 Bean
     *
     * @return 无状态 JWT 登录逻辑
     */
    @Bean
    public StpLogic stpLogicJwt() {
        return new StpLogicJwtForStateless();
    }

    /**
     * 注册全局鉴权拦截器并配置受保护路由与公开白名单
     *
     * @param registry 拦截器注册表
     */
    @Override
    public void addInterceptors(InterceptorRegistry registry) {
        registry.addInterceptor(authInterceptorProvider.getObject())
                .addPathPatterns("/api/v1/**")
                .excludePathPatterns(PUBLIC_AUTH_PATHS);
    }
}
