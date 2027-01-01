package com.liangqian.server.service;

import com.liangqian.server.pojo.enums.EmailCodePurpose;

/**
 * 邮箱验证码发信抽象
 * <p>
 * 屏蔽开发 / 测试环境（Stub）与生产环境（SMTP）的发信差异，
 * 便于业务层统一调用与单元测试替换。
 */
public interface EmailSender {

    /**
     * 发送指定场景的邮箱验证码
     *
     * @param toEmail 归一化后的收件邮箱
     * @param purpose 验证码使用场景
     * @param code 6 位纯数字验证码
     * @param ttlSeconds 验证码有效期（秒）
     */
    void sendVerificationCode(String toEmail, EmailCodePurpose purpose, String code, long ttlSeconds);
}
