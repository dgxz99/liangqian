package com.liangqian.server.config;

import com.liangqian.server.service.AuthTokenService;
import com.liangqian.server.utils.AuthContextUtils;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import org.springframework.http.HttpHeaders;
import org.springframework.http.HttpMethod;
import org.springframework.stereotype.Component;
import org.springframework.web.servlet.HandlerInterceptor;

import java.util.UUID;

/**
 * 全局鉴权拦截器
 * <p>
 * 放行 OPTIONS 预检请求，其余受保护请求校验 {@code Authorization} 请求头中的 Bearer JWT；
 * 校验通过后将用户 ID 写入 {@link AuthContextUtils}，并在请求完成后清理线程上下文
 */
@Component
public class AuthInterceptor implements HandlerInterceptor {

    /**
     * 无状态 JWT 认证服务
     */
    private final AuthTokenService authTokenService;

    /**
     * 构造全局鉴权拦截器
     *
     * @param authTokenService 无状态 JWT 认证服务
     */
    public AuthInterceptor(AuthTokenService authTokenService) {
        this.authTokenService = authTokenService;
    }

    /**
     * 请求进入控制器前执行令牌校验并绑定当前用户上下文
     *
     * @param request 当前 HTTP 请求
     * @param response 当前 HTTP 响应
     * @param handler 目标处理器
     * @return 校验通过或预检请求返回 true，校验失败抛出业务异常由全局异常处理器映射 401
     */
    @Override
    public boolean preHandle(HttpServletRequest request, HttpServletResponse response, Object handler) {
        if (HttpMethod.OPTIONS.matches(request.getMethod())) {
            return true;
        }
        String authorization = request.getHeader(HttpHeaders.AUTHORIZATION);
        UUID userId = authTokenService.verifyAndExtractUserId(authorization);
        AuthContextUtils.setCurrentUserId(userId);
        return true;
    }

    /**
     * 请求完成后清理当前线程绑定的用户上下文
     *
     * @param request 当前 HTTP 请求
     * @param response 当前 HTTP 响应
     * @param handler 目标处理器
     * @param ex 请求处理过程中抛出的异常，无异常时为 null
     */
    @Override
    public void afterCompletion(HttpServletRequest request, HttpServletResponse response, Object handler, Exception ex) {
        AuthContextUtils.clear();
    }
}
