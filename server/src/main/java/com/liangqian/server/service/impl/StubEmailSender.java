package com.liangqian.server.service.impl;

import com.liangqian.server.pojo.enums.EmailCodePurpose;
import com.liangqian.server.service.EmailSender;
import lombok.extern.slf4j.Slf4j;
import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;
import org.springframework.stereotype.Component;

import java.util.Optional;
import java.util.concurrent.ConcurrentHashMap;
import java.util.concurrent.ConcurrentMap;

/**
 * 开发与测试环境用的邮箱验证码 Stub 发信实现
 * <p>
 * 在 {@code INFO} 日志中输出收件邮箱、场景与明文验证码方便本地联调，
 * 同时在线程安全内存中按（邮箱 + 场景）记录最近一次发送的验证码，供自动化测试断言使用。
 */
@Slf4j
@Component
@ConditionalOnProperty(prefix = "liangqian.email", name = "mode", havingValue = "stub", matchIfMissing = true)
public class StubEmailSender implements EmailSender {

    /**
     * 按（归一化邮箱 + 验证码场景）记录最近一次发送的明文验证码
     */
    private final ConcurrentMap<CodeKey, String> lastCodesByPurpose = new ConcurrentHashMap<>();

    /**
     * 按归一化邮箱记录最近一次发送的明文验证码，不区分场景，便于便捷测试
     */
    private final ConcurrentMap<String, String> lastCodesByEmail = new ConcurrentHashMap<>();

    /**
     * 打印场景与验证码日志并记录最近一次发送的明文验证码
     *
     * @param toEmail 归一化后的收件邮箱
     * @param purpose 验证码使用场景
     * @param code 6 位纯数字验证码
     * @param ttlSeconds 验证码有效期（秒）
     */
    @Override
    public void sendVerificationCode(String toEmail, EmailCodePurpose purpose, String code, long ttlSeconds) {
        lastCodesByPurpose.put(new CodeKey(toEmail, purpose), code);
        lastCodesByEmail.put(toEmail, code);
        log.info("【Stub 发信】邮箱验证码已发送（仅限开发/测试环境），收件邮箱={}，场景={}，验证码={}，有效期={}秒", toEmail, purpose.name(), code, ttlSeconds);
    }

    /**
     * 查询指定邮箱在指定场景下最近一次发送的验证码
     *
     * @param email 归一化邮箱
     * @param purpose 验证码使用场景
     * @return 最近一次发送的验证码，未发送过时返回空
     */
    public Optional<String> getLastCode(String email, EmailCodePurpose purpose) {
        return Optional.ofNullable(lastCodesByPurpose.get(new CodeKey(email, purpose)));
    }

    /**
     * 查询指定邮箱最近一次发送的任意场景验证码
     *
     * @param email 归一化邮箱
     * @return 最近一次发送的验证码，未发送过时返回空
     */
    public Optional<String> getLastCode(String email) {
        return Optional.ofNullable(lastCodesByEmail.get(email));
    }

    /**
     * 清空全部已记录的验证码
     */
    public void clear() {
        lastCodesByPurpose.clear();
        lastCodesByEmail.clear();
    }

    /**
     * 验证码记录键：由归一化邮箱与验证码场景唯一确定
     *
     * @param email 归一化邮箱
     * @param purpose 验证码使用场景
     */
    private record CodeKey(String email, EmailCodePurpose purpose) {
    }
}
