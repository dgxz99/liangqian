package com.liangqian.server.service;

import com.liangqian.server.pojo.req.ChangePasswordReq;
import com.liangqian.server.pojo.req.DeleteAccountReq;
import com.liangqian.server.pojo.req.UpdateProfileReq;
import com.liangqian.server.pojo.resp.AuthSessionResp;
import com.liangqian.server.pojo.resp.UserProfileResp;

/**
 * 当前用户资料、登录态改密与账号注销服务
 */
public interface UserService {

    /**
     * 获取当前登录用户资料
     *
     * @return 当前用户资料响应体
     */
    UserProfileResp getCurrentProfile();

    /**
     * 更新当前登录用户资料
     *
     * @param req 更新资料请求体
     * @return 更新后的最新用户资料响应体
     */
    UserProfileResp updateCurrentProfile(UpdateProfileReq req);

    /**
     * 登录态修改密码：校验当前密码或邮箱验证码后更新密码、递增令牌版本并换发新令牌
     *
     * @param req 修改密码请求体
     * @return 认证会话响应
     */
    AuthSessionResp changePassword(ChangePasswordReq req);

    /**
     * 永久注销当前账号：校验共享账本所有权与邮箱验证码后脱敏资料、移出成员关系并释放邮箱
     *
     * @param req 注销账号请求体
     */
    void deleteCurrentAccount(DeleteAccountReq req);
}
