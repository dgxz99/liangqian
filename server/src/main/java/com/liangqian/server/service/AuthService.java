package com.liangqian.server.service;

import com.liangqian.server.pojo.req.EmailCodeLoginReq;
import com.liangqian.server.pojo.req.PasswordLoginReq;
import com.liangqian.server.pojo.req.RegisterReq;
import com.liangqian.server.pojo.req.ResetPasswordReq;
import com.liangqian.server.pojo.req.SendEmailCodeReq;
import com.liangqian.server.pojo.resp.AuthSessionResp;

/**
 * 邮箱账号认证服务
 * <p>
 * 覆盖验证码签发、邮箱注册、验证码登录、密码登录、忘记密码重置、退出当前端与其他设备。
 */
public interface AuthService {

    /**
     * 发送指定场景的 6 位数字邮箱验证码
     *
     * @param req 发送验证码请求体
     */
    void sendEmailCode(SendEmailCodeReq req);

    /**
     * 邮箱验证码注册并签发登录令牌
     *
     * @param req 注册请求体
     * @return 认证会话响应
     */
    AuthSessionResp register(RegisterReq req);

    /**
     * 邮箱验证码登录，未注册邮箱自动建号并签发登录令牌
     *
     * @param req 验证码登录请求体
     * @return 认证会话响应
     */
    AuthSessionResp loginWithEmailCode(EmailCodeLoginReq req);

    /**
     * 邮箱密码登录并签发登录令牌
     *
     * @param req 密码登录请求体
     * @return 认证会话响应
     */
    AuthSessionResp loginWithPassword(PasswordLoginReq req);

    /**
     * 忘记密码：校验邮箱验证码后重置密码、递增令牌版本并签发新令牌
     *
     * @param req 重置密码请求体
     * @return 认证会话响应
     */
    AuthSessionResp resetPassword(ResetPasswordReq req);

    /**
     * 退出当前端登录态（无状态 JWT 由客户端丢弃，不递增令牌版本）
     */
    void logoutCurrent();

    /**
     * 退出其他设备：递增令牌版本使旧令牌全部失效，并为当前端换发新令牌
     *
     * @return 认证会话响应
     */
    AuthSessionResp logoutOtherDevices();
}
