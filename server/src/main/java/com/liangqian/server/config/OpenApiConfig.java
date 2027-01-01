package com.liangqian.server.config;

import io.swagger.v3.oas.models.Components;
import io.swagger.v3.oas.models.OpenAPI;
import io.swagger.v3.oas.models.info.Info;
import io.swagger.v3.oas.models.security.SecurityRequirement;
import io.swagger.v3.oas.models.security.SecurityScheme;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;

/**
 * OpenAPI 3 / Swagger 文档配置
 * <p>
 * 声明接口文档基础信息与 HTTP Bearer JWT 安全认证方案，Swagger UI 将自动展示
 * {@code Authorization: Bearer <token>} 鉴权入口。
 */
@Configuration
public class OpenApiConfig {

    /**
     * 安全认证方案名称
     */
    private static final String BEARER_AUTH_SCHEME = "bearerAuth";

    /**
     * 构建 OpenAPI 3 文档元数据与全局安全方案
     *
     * @return OpenAPI 定义
     */
    @Bean
    public OpenAPI liangqianOpenApi() {
        SecurityScheme bearerScheme = new SecurityScheme()
                .type(SecurityScheme.Type.HTTP)
                .scheme("bearer")
                .bearerFormat("JWT")
                .description("在 Authorization 请求头中携带 Bearer JWT：Authorization: Bearer <token>");
        return new OpenAPI()
                .info(new Info()
                        .title("两钱（LIANGQIAN）云端后端 API")
                        .version("v1")
                        .description("多端离线同步、纯邮箱无状态认证、图片秒传去重与多人共享账本协作接口"))
                .components(new Components().addSecuritySchemes(BEARER_AUTH_SCHEME, bearerScheme))
                .addSecurityItem(new SecurityRequirement().addList(BEARER_AUTH_SCHEME));
    }
}
