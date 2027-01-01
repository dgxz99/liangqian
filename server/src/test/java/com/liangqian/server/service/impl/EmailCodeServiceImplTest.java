package com.liangqian.server.service.impl;

import com.liangqian.server.config.AuthProperties;
import com.liangqian.server.exception.BizException;
import com.liangqian.server.pojo.enums.EmailCodePurpose;
import com.liangqian.server.pojo.enums.ErrorCode;
import com.liangqian.server.service.EmailSender;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;

import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.time.ZoneId;
import java.time.ZoneOffset;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;

/**
 * {@link EmailCodeServiceImpl} 单元测试
 * <p>
 * 使用可拨动时间的测试时钟与 {@link StubEmailSender} 精准验证验证码签发、单次消费、
 * 邮箱归一化、60 秒冷却限频、跨场景隔离、同邮箱共享冷却、5 分钟 TTL、
 * 5 次试错作废以及发信失败双缓存回滚行为。
 */
class EmailCodeServiceImplTest {

    /**
     * 测试邮箱
     */
    private static final String EMAIL = "user@example.com";

    /**
     * 默认测试场景
     */
    private static final EmailCodePurpose DEFAULT_PURPOSE = EmailCodePurpose.LOGIN;

    /**
     * 测试基准时间
     */
    private static final Instant BASE_TIME = Instant.parse("2026-01-01T00:00:00Z");

    /**
     * 可拨动时间的测试时钟
     */
    private MutableClock clock;

    /**
     * 认证配置（使用默认 TTL、冷却与试错次数）
     */
    private AuthProperties authProperties;

    /**
     * Stub 发信器，用于捕获最近一次发送的验证码
     */
    private StubEmailSender stubEmailSender;

    /**
     * 被测邮箱验证码服务
     */
    private EmailCodeServiceImpl emailCodeService;

    /**
     * 初始化测试时钟、配置、Stub 发信器与被测服务
     */
    @BeforeEach
    void setUp() {
        clock = new MutableClock(BASE_TIME);
        authProperties = new AuthProperties();
        stubEmailSender = new StubEmailSender();
        emailCodeService = new EmailCodeServiceImpl(clock, authProperties, stubEmailSender);
    }

    /**
     * 验证正常发送 6 位数字验证码、校验通过后被单次消费且重放同码被拒
     */
    @Test
    void shouldSendAndConsumeVerificationCodeOnlyOnce() {
        emailCodeService.sendCode(EMAIL, DEFAULT_PURPOSE);
        String code = stubEmailSender.getLastCode(EMAIL, DEFAULT_PURPOSE).orElseThrow();
        assertTrue(code.matches("\\d{6}"), "验证码应为 6 位纯数字");

        emailCodeService.verifyAndConsume(EMAIL, DEFAULT_PURPOSE, code);

        BizException replay = assertThrows(BizException.class, () -> emailCodeService.verifyAndConsume(EMAIL, DEFAULT_PURPOSE, code));
        assertEquals(ErrorCode.EMAIL_CODE_INVALID, replay.getErrorCode());
        assertEquals("请先获取邮箱验证码", replay.getMessage());
    }

    /**
     * 验证邮箱大小写与首尾空格归一化后发送与校验保持一致
     */
    @Test
    void shouldNormalizeEmailCaseAndWhitespaceConsistently() {
        emailCodeService.sendCode("  User.Name+Tag@Example.COM  ", DEFAULT_PURPOSE);
        String code = stubEmailSender.getLastCode("user.name+tag@example.com", DEFAULT_PURPOSE).orElseThrow();

        emailCodeService.verifyAndConsume("USER.NAME+TAG@EXAMPLE.COM", DEFAULT_PURPOSE, code);
    }

    /**
     * 验证 60 秒冷却期内重发被限频拒绝，冷却结束后可重发且新码覆盖旧码
     */
    @Test
    void shouldEnforceCooldownAndAllowResendAfterSixtySeconds() {
        emailCodeService.sendCode(EMAIL, DEFAULT_PURPOSE);
        String firstCode = stubEmailSender.getLastCode(EMAIL, DEFAULT_PURPOSE).orElseThrow();

        clock.advance(Duration.ofSeconds(59));
        BizException cooldown = assertThrows(BizException.class, () -> emailCodeService.sendCode(EMAIL, DEFAULT_PURPOSE));
        assertEquals(ErrorCode.EMAIL_CODE_COOLDOWN, cooldown.getErrorCode());

        clock.advance(Duration.ofSeconds(1));
        emailCodeService.sendCode(EMAIL, DEFAULT_PURPOSE);
        String secondCode = stubEmailSender.getLastCode(EMAIL, DEFAULT_PURPOSE).orElseThrow();

        if (!secondCode.equals(firstCode)) {
            BizException staleCode = assertThrows(BizException.class, () -> emailCodeService.verifyAndConsume(EMAIL, DEFAULT_PURPOSE, firstCode));
            assertEquals(ErrorCode.EMAIL_CODE_INVALID, staleCode.getErrorCode());
        }
        emailCodeService.verifyAndConsume(EMAIL, DEFAULT_PURPOSE, secondCode);
    }

    /**
     * 验证跨场景隔离：LOGIN 场景签发的验证码不能用于 DELETE_ACCOUNT，且原 LOGIN 验证码仍有效
     */
    @Test
    void shouldIsolateVerificationCodeAcrossPurposes() {
        emailCodeService.sendCode(EMAIL, EmailCodePurpose.LOGIN);
        String loginCode = stubEmailSender.getLastCode(EMAIL, EmailCodePurpose.LOGIN).orElseThrow();
        assertEquals(loginCode, stubEmailSender.getLastCode(EMAIL).orElseThrow(), "便捷查询应返回最近一次任意场景验证码");

        BizException wrongPurpose = assertThrows(BizException.class, () -> emailCodeService.verifyAndConsume(EMAIL, EmailCodePurpose.DELETE_ACCOUNT, loginCode));
        assertEquals(ErrorCode.EMAIL_CODE_INVALID, wrongPurpose.getErrorCode());
        assertEquals("请先获取邮箱验证码", wrongPurpose.getMessage());

        // 校验失败后原 LOGIN 验证码仍未被消费，可正常通过
        emailCodeService.verifyAndConsume(EMAIL, EmailCodePurpose.LOGIN, loginCode);
    }

    /**
     * 验证同一邮箱切换场景仍共享同一个 60 秒冷却窗口，防止绕过限频轰炸邮箱
     */
    @Test
    void shouldShareCooldownAcrossPurposesForSameEmail() {
        emailCodeService.sendCode(EMAIL, EmailCodePurpose.LOGIN);

        clock.advance(Duration.ofSeconds(30));
        BizException crossPurposeCooldown = assertThrows(BizException.class, () -> emailCodeService.sendCode(EMAIL, EmailCodePurpose.DELETE_ACCOUNT));
        assertEquals(ErrorCode.EMAIL_CODE_COOLDOWN, crossPurposeCooldown.getErrorCode());
        assertEquals("验证码发送过于频繁，请 30 秒后重试", crossPurposeCooldown.getMessage());

        clock.advance(Duration.ofSeconds(30));
        emailCodeService.sendCode(EMAIL, EmailCodePurpose.DELETE_ACCOUNT);
        String deleteCode = stubEmailSender.getLastCode(EMAIL, EmailCodePurpose.DELETE_ACCOUNT).orElseThrow();
        emailCodeService.verifyAndConsume(EMAIL, EmailCodePurpose.DELETE_ACCOUNT, deleteCode);
    }

    /**
     * 验证场景为空时发送与校验均抛出参数校验异常
     */
    @Test
    void shouldRejectNullPurpose() {
        BizException sendError = assertThrows(BizException.class, () -> emailCodeService.sendCode(EMAIL, null));
        assertEquals(ErrorCode.VALIDATION_ERROR, sendError.getErrorCode());
        assertEquals("验证码场景不能为空", sendError.getMessage());

        BizException verifyError = assertThrows(BizException.class, () -> emailCodeService.verifyAndConsume(EMAIL, null, "123456"));
        assertEquals(ErrorCode.VALIDATION_ERROR, verifyError.getErrorCode());
        assertEquals("验证码场景不能为空", verifyError.getMessage());
    }

    /**
     * 验证超过 5 分钟 TTL 后校验抛出过期异常并移除记录，且可重新获取新验证码
     */
    @Test
    void shouldRejectExpiredCodeAfterTtl() {
        emailCodeService.sendCode(EMAIL, DEFAULT_PURPOSE);
        String code = stubEmailSender.getLastCode(EMAIL, DEFAULT_PURPOSE).orElseThrow();

        clock.advance(Duration.ofSeconds(301));
        BizException expired = assertThrows(BizException.class, () -> emailCodeService.verifyAndConsume(EMAIL, DEFAULT_PURPOSE, code));
        assertEquals(ErrorCode.EMAIL_CODE_EXPIRED, expired.getErrorCode());
        assertEquals("验证码已过期，请重新获取", expired.getMessage());

        BizException afterRemoval = assertThrows(BizException.class, () -> emailCodeService.verifyAndConsume(EMAIL, DEFAULT_PURPOSE, code));
        assertEquals(ErrorCode.EMAIL_CODE_INVALID, afterRemoval.getErrorCode());
        assertEquals("请先获取邮箱验证码", afterRemoval.getMessage());

        emailCodeService.sendCode(EMAIL, DEFAULT_PURPOSE);
        String newCode = stubEmailSender.getLastCode(EMAIL, DEFAULT_PURPOSE).orElseThrow();
        emailCodeService.verifyAndConsume(EMAIL, DEFAULT_PURPOSE, newCode);
    }

    /**
     * 验证连续输错 5 次后验证码立即作废，第 6 次输入正确验证码也被拒绝
     */
    @Test
    void shouldInvalidateCodeAfterFiveFailedAttempts() {
        emailCodeService.sendCode(EMAIL, DEFAULT_PURPOSE);
        String correctCode = stubEmailSender.getLastCode(EMAIL, DEFAULT_PURPOSE).orElseThrow();
        String wrongCode = "000000".equals(correctCode) ? "111111" : "000000";

        for (int attempt = 1; attempt <= 4; attempt++) {
            BizException mismatch = assertThrows(BizException.class, () -> emailCodeService.verifyAndConsume(EMAIL, DEFAULT_PURPOSE, wrongCode));
            assertEquals(ErrorCode.EMAIL_CODE_INVALID, mismatch.getErrorCode());
            assertEquals("验证码不正确", mismatch.getMessage());
        }

        BizException exceeded = assertThrows(BizException.class, () -> emailCodeService.verifyAndConsume(EMAIL, DEFAULT_PURPOSE, wrongCode));
        assertEquals(ErrorCode.EMAIL_CODE_INVALID, exceeded.getErrorCode());
        assertEquals("验证码错误次数过多，请重新获取", exceeded.getMessage());

        BizException afterInvalidated = assertThrows(BizException.class, () -> emailCodeService.verifyAndConsume(EMAIL, DEFAULT_PURPOSE, correctCode));
        assertEquals(ErrorCode.EMAIL_CODE_INVALID, afterInvalidated.getErrorCode());
        assertEquals("请先获取邮箱验证码", afterInvalidated.getMessage());
    }

    /**
     * 验证未达 5 次试错上限时，输入正确验证码仍可校验通过
     */
    @Test
    void shouldAllowCorrectCodeAfterFailedAttemptsBelowLimit() {
        emailCodeService.sendCode(EMAIL, DEFAULT_PURPOSE);
        String correctCode = stubEmailSender.getLastCode(EMAIL, DEFAULT_PURPOSE).orElseThrow();
        String wrongCode = "000000".equals(correctCode) ? "111111" : "000000";

        assertThrows(BizException.class, () -> emailCodeService.verifyAndConsume(EMAIL, DEFAULT_PURPOSE, wrongCode));
        assertThrows(BizException.class, () -> emailCodeService.verifyAndConsume(EMAIL, DEFAULT_PURPOSE, wrongCode));

        emailCodeService.verifyAndConsume(EMAIL, DEFAULT_PURPOSE, correctCode);
    }

    /**
     * 验证发信失败时回滚验证码与冷却缓存，下一次可立即重试发送且不受 60 秒冷却限制
     */
    @Test
    void shouldRollbackCachedCodeAndCooldownWhenEmailSendingFails() {
        StubEmailSender delegate = new StubEmailSender();
        EmailSender failingOnceSender = new EmailSender() {

            /**
             * 是否在本次调用中模拟发信失败
             */
            private boolean shouldFail = true;

            @Override
            public void sendVerificationCode(String toEmail, EmailCodePurpose purpose, String code, long ttlSeconds) {
                if (shouldFail) {
                    shouldFail = false;
                    throw new BizException(ErrorCode.INTERNAL_ERROR, "验证码邮件发送失败，请稍后重试");
                }
                delegate.sendVerificationCode(toEmail, purpose, code, ttlSeconds);
            }
        };
        EmailCodeServiceImpl resilientService = new EmailCodeServiceImpl(clock, authProperties, failingOnceSender);

        BizException sendFailure = assertThrows(BizException.class, () -> resilientService.sendCode(EMAIL, DEFAULT_PURPOSE));
        assertEquals(ErrorCode.INTERNAL_ERROR, sendFailure.getErrorCode());

        BizException noRecord = assertThrows(BizException.class, () -> resilientService.verifyAndConsume(EMAIL, DEFAULT_PURPOSE, "123456"));
        assertEquals(ErrorCode.EMAIL_CODE_INVALID, noRecord.getErrorCode());
        assertEquals("请先获取邮箱验证码", noRecord.getMessage());

        resilientService.sendCode(EMAIL, DEFAULT_PURPOSE);
        String code = delegate.getLastCode(EMAIL, DEFAULT_PURPOSE).orElseThrow();
        resilientService.verifyAndConsume(EMAIL, DEFAULT_PURPOSE, code);
    }

    /**
     * 验证非法邮箱与非法验证码格式在进入风控缓存前即被拒绝
     */
    @Test
    void shouldRejectInvalidEmailAndCodeFormat() {
        BizException invalidEmail = assertThrows(BizException.class, () -> emailCodeService.sendCode("not-an-email", DEFAULT_PURPOSE));
        assertEquals(ErrorCode.VALIDATION_ERROR, invalidEmail.getErrorCode());

        BizException invalidCode = assertThrows(BizException.class, () -> emailCodeService.verifyAndConsume(EMAIL, DEFAULT_PURPOSE, "12345"));
        assertEquals(ErrorCode.VALIDATION_ERROR, invalidCode.getErrorCode());
    }

    /**
     * 可拨动时间的测试时钟
     */
    private static final class MutableClock extends Clock {

        /**
         * 当前测试时间
         */
        private Instant current;

        /**
         * 时区
         */
        private final ZoneId zone;

        /**
         * 以 UTC 时区构造测试时钟
         *
         * @param initial 初始时间
         */
        private MutableClock(Instant initial) {
            this(initial, ZoneOffset.UTC);
        }

        /**
         * 构造测试时钟
         *
         * @param current 当前时间
         * @param zone 时区
         */
        private MutableClock(Instant current, ZoneId zone) {
            this.current = current;
            this.zone = zone;
        }

        /**
         * 向前拨动指定时间
         *
         * @param duration 时间增量
         */
        void advance(Duration duration) {
            this.current = this.current.plus(duration);
        }

        @Override
        public ZoneId getZone() {
            return zone;
        }

        @Override
        public Clock withZone(ZoneId zone) {
            return new MutableClock(current, zone);
        }

        @Override
        public Instant instant() {
            return current;
        }
    }
}
