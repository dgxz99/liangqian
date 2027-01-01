package com.liangqian.server.api;

import com.liangqian.server.pojo.req.EmailCodeLoginReq;
import com.liangqian.server.pojo.req.PasswordLoginReq;
import com.liangqian.server.pojo.req.RegisterReq;
import com.liangqian.server.pojo.req.ResetPasswordReq;
import com.liangqian.server.pojo.req.SendEmailCodeReq;
import com.liangqian.server.pojo.resp.ApiResponse;
import com.liangqian.server.pojo.resp.AuthSessionResp;
import com.liangqian.server.service.AuthService;
import io.swagger.v3.oas.annotations.Operation;
import io.swagger.v3.oas.annotations.tags.Tag;
import jakarta.validation.Valid;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

/**
 * 账号认证控制器
 * <p>
 * 严格遵循经典 4 动词 RESTful 风格：验证码签发、注册、验证码登录、密码登录、重置密码、
 * 退出当前端与退出其他设备，所有响应统一包装为 {@link ApiResponse}。
 */
@RestController
@RequestMapping("/api/v1/auth")
@Tag(name = "账号认证", description = "邮箱验证码风控、纯邮箱注册登录、密码重置与令牌版本失效控制")
public class AuthController {

    /**
     * 邮箱账号认证服务
     */
    private final AuthService authService;

    /**
     * 构造账号认证控制器
     *
     * @param authService 邮箱账号认证服务
     */
    public AuthController(AuthService authService) {
        this.authService = authService;
    }

    /**
     * 向指定邮箱发送 6 位数字验证码
     *
     * @param req 发送验证码请求体
     * @return 成功响应信封
     */
    @PostMapping("/email-codes")
    @Operation(summary = "发送邮箱验证码", description = "按邮箱与场景签发 6 位数字验证码，5 分钟有效、60 秒冷却、最多 5 次试错")
    public ApiResponse<Void> sendEmailCode(@Valid @RequestBody SendEmailCodeReq req) {
        authService.sendEmailCode(req);
        return ApiResponse.ok();
    }

    /**
     * 邮箱验证码注册并签发登录令牌
     *
     * @param req 注册请求体
     * @return 认证会话响应信封
     */
    @PostMapping("/users")
    @Operation(summary = "邮箱注册账号", description = "校验并消费注册验证码、持久化 BCrypt 密码摘要并签发无状态 JWT")
    public ApiResponse<AuthSessionResp> register(@Valid @RequestBody RegisterReq req) {
        return ApiResponse.ok(authService.register(req));
    }

    /**
     * 邮箱验证码登录
     *
     * @param req 验证码登录请求体
     * @return 认证会话响应信封
     */
    @PostMapping("/sessions/email-code")
    @Operation(summary = "邮箱验证码登录", description = "未注册邮箱自动创建无密码态账号，已有账号直接签发当前令牌版本 JWT")
    public ApiResponse<AuthSessionResp> loginWithEmailCode(@Valid @RequestBody EmailCodeLoginReq req) {
        return ApiResponse.ok(authService.loginWithEmailCode(req));
    }

    /**
     * 邮箱密码登录
     *
     * @param req 密码登录请求体
     * @return 认证会话响应信封
     */
    @PostMapping("/sessions/password")
    @Operation(summary = "邮箱密码登录", description = "原样校验密码并通过 BCrypt 摘要比对，未设密账号返回 PASSWORD_NOT_SET")
    public ApiResponse<AuthSessionResp> loginWithPassword(@Valid @RequestBody PasswordLoginReq req) {
        return ApiResponse.ok(authService.loginWithPassword(req));
    }

    /**
     * 忘记密码：邮箱验证码重置密码
     *
     * @param req 重置密码请求体
     * @return 认证会话响应信封
     */
    @PutMapping("/password")
    @Operation(summary = "忘记密码重置密码", description = "校验并消费重置密码验证码，更新密码摘要、递增令牌版本并签发新令牌")
    public ApiResponse<AuthSessionResp> resetPassword(@Valid @RequestBody ResetPasswordReq req) {
        return ApiResponse.ok(authService.resetPassword(req));
    }

    /**
     * 退出当前端登录态
     *
     * @return 成功响应信封
     */
    @DeleteMapping("/sessions/current")
    @Operation(summary = "退出当前端", description = "无状态 JWT 退出当前端仅记录日志，由客户端丢弃本地令牌")
    public ApiResponse<Void> logoutCurrent() {
        authService.logoutCurrent();
        return ApiResponse.ok();
    }

    /**
     * 退出其他设备
     *
     * @return 认证会话响应信封
     */
    @DeleteMapping("/sessions/others")
    @Operation(summary = "退出其他设备", description = "递增令牌版本使其他设备旧令牌立即失效，并为当前端换发新版本 JWT")
    public ApiResponse<AuthSessionResp> logoutOtherDevices() {
        return ApiResponse.ok(authService.logoutOtherDevices());
    }
}
