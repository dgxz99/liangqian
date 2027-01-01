package com.liangqian.server.service;

import com.liangqian.server.pojo.enums.EmailCodePurpose;

/**
 * 邮箱验证码签发与校验服务
 */
public interface EmailCodeService {

    /**
     * 向指定邮箱发送 6 位数字验证码
     *
     * @param email 原始邮箱输入
     * @param purpose 验证码使用场景
     */
    void sendCode(String email, EmailCodePurpose purpose);

    /**
     * 校验并消费指定场景的邮箱验证码
     *
     * @param email 原始邮箱输入
     * @param purpose 验证码使用场景
     * @param code 6 位纯数字验证码
     */
    void verifyAndConsume(String email, EmailCodePurpose purpose, String code);
}
