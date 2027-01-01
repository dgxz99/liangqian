package com.liangqian.server.service.impl;

import com.github.benmanes.caffeine.cache.Cache;
import com.github.benmanes.caffeine.cache.Caffeine;
import com.liangqian.server.config.AuthProperties;
import com.liangqian.server.exception.BizException;
import com.liangqian.server.pojo.enums.EmailCodePurpose;
import com.liangqian.server.pojo.enums.ErrorCode;
import com.liangqian.server.service.EmailCodeService;
import com.liangqian.server.service.EmailSender;
import com.liangqian.server.utils.InputSanitizer;
import com.liangqian.server.utils.MaskUtils;
import lombok.extern.slf4j.Slf4j;
import org.springframework.stereotype.Service;

import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.security.SecureRandom;
import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.util.Locale;
import java.util.concurrent.atomic.AtomicReference;

/**
 * 基于 Caffeine 的邮箱验证码服务与风控实现
 * <p>
 * 单机进程内维护有界验证码缓存与邮箱维度冷却缓存：验证码按（邮箱 + 场景）严格隔离，
 * 冷却期则按邮箱统一生效，防止通过切换场景绕过 60 秒发送限频；
 * 核心到期、冷却与试错次数判定全部以注入的 {@link Clock} 为准，
 * 确保单元测试无需休眠即可精确推进时间验证边界行为。
 */
@Slf4j
@Service
public class EmailCodeServiceImpl implements EmailCodeService {

    /**
     * 缓存最大容量，限制低配容器下的内存占用
     */
    private static final long CACHE_MAXIMUM_SIZE = 10_000L;

    /**
     * 6 位数字验证码取值上界（不含）
     */
    private static final int CODE_BOUND = 1_000_000;

    /**
     * 统一时钟，用于签发时间、冷却期与有效期判定
     */
    private final Clock clock;

    /**
     * 认证与验证码风控配置
     */
    private final AuthProperties authProperties;

    /**
     * 验证码发信器
     */
    private final EmailSender emailSender;

    /**
     * 安全随机数生成器，用于生成不可预测的 6 位数字验证码
     */
    private final SecureRandom secureRandom = new SecureRandom();

    /**
     * 邮箱验证码缓存，key 为（归一化邮箱 + 场景），确保验证码不可跨场景复用
     */
    private final Cache<CodeCacheKey, CodeRecord> codeCache;

    /**
     * 邮箱维度发送冷却缓存，key 为归一化邮箱，value 为最近一次签发时间
     * <p>
     * 同一邮箱切换不同验证码场景仍共享同一个 60 秒冷却窗口，防止绕过限频轰炸邮箱。
     */
    private final Cache<String, Instant> cooldownCache;

    /**
     * 构造邮箱验证码服务
     *
     * @param clock 统一时钟
     * @param authProperties 认证配置
     * @param emailSender 验证码发信器
     */
    public EmailCodeServiceImpl(Clock clock, AuthProperties authProperties, EmailSender emailSender) {
        this.clock = clock;
        this.authProperties = authProperties;
        this.emailSender = emailSender;
        long ttlSeconds = Math.max(1L, authProperties.getEmailCode().getTtlSeconds());
        long cooldownSeconds = Math.max(1L, authProperties.getEmailCode().getCooldownSeconds());
        this.codeCache = Caffeine.newBuilder()
                .maximumSize(CACHE_MAXIMUM_SIZE)
                // Caffeine 仅作内存兜底清理，逻辑到期与冷却严格按注入时钟判断
                .expireAfterWrite(Duration.ofSeconds(ttlSeconds))
                .build();
        this.cooldownCache = Caffeine.newBuilder()
                .maximumSize(CACHE_MAXIMUM_SIZE)
                .expireAfterWrite(Duration.ofSeconds(cooldownSeconds))
                .build();
    }

    /**
     * 签发指定场景的 6 位数字验证码并发送到指定邮箱
     * <p>
     * 发送前在邮箱维度原子检查 60 秒冷却期（不同场景共享冷却）；
     * 发信失败时同时精准回滚本次写入的验证码记录与冷却时间戳，
     * 避免用户因发信瞬时故障被白白锁定冷却期。
     *
     * @param rawEmail 原始邮箱输入
     * @param purpose 验证码使用场景
     */
    @Override
    public void sendCode(String rawEmail, EmailCodePurpose purpose) {
        // 步骤 1：校验场景、归一化并校验邮箱格式，非法输入直接拒绝
        if (purpose == null) {
            throw new BizException(ErrorCode.VALIDATION_ERROR, "验证码场景不能为空");
        }
        String email = InputSanitizer.normalizeAndValidateEmail(rawEmail);
        Instant now = clock.instant();
        AuthProperties.EmailCode emailCodeConfig = authProperties.getEmailCode();
        long ttlSeconds = emailCodeConfig.getTtlSeconds();
        long cooldownSeconds = emailCodeConfig.getCooldownSeconds();

        // 步骤 2：在邮箱维度原子检查发送冷却期，跨场景共享同一冷却窗口
        AtomicReference<Long> cooldownRemainingSeconds = new AtomicReference<>();
        cooldownCache.asMap().compute(email, (_, existingIssuedAt) -> {
            if (existingIssuedAt != null && now.isBefore(existingIssuedAt.plusSeconds(cooldownSeconds))) {
                long remaining = Duration.between(now, existingIssuedAt.plusSeconds(cooldownSeconds)).getSeconds();
                cooldownRemainingSeconds.set(Math.max(1L, remaining));
                return existingIssuedAt;
            }
            return now;
        });

        Long remaining = cooldownRemainingSeconds.get();
        if (remaining != null) {
            log.warn("邮箱验证码发送触发冷却限频，收件邮箱={}，场景={}，剩余冷却={}秒", MaskUtils.maskEmail(email), purpose.name(), remaining);
            throw new BizException(ErrorCode.EMAIL_CODE_COOLDOWN, "验证码发送过于频繁，请 " + remaining + " 秒后重试");
        }

        // 步骤 3：写入按（邮箱 + 场景）隔离的新验证码记录
        CodeCacheKey cacheKey = new CodeCacheKey(email, purpose);
        CodeRecord newRecord = new CodeRecord(String.format(Locale.ROOT, "%06d", secureRandom.nextInt(CODE_BOUND)), now, now.plusSeconds(ttlSeconds), 0);
        codeCache.put(cacheKey, newRecord);

        // 步骤 4：调用发信器发送验证码；发信失败则精准回滚验证码与冷却时间戳
        try {
            emailSender.sendVerificationCode(email, purpose, newRecord.code(), ttlSeconds);
        } catch (RuntimeException ex) {
            // 仅移除本次新写入的实例，避免误删并发重发产生的新验证码
            codeCache.asMap().computeIfPresent(cacheKey, (key, current) -> current == newRecord ? null : current);
            // 仅清理本次写入的冷却时间戳，避免误删并发请求写入的新时间戳
            cooldownCache.asMap().computeIfPresent(email, (key, current) -> current.equals(now) ? null : current);
            log.error("验证码发信失败，已回滚验证码与冷却缓存，收件邮箱={}，场景={}", MaskUtils.maskEmail(email), purpose.name(), ex);
            throw ex;
        }
        log.info("邮箱验证码签发成功，收件邮箱={}，场景={}，有效期={}秒", MaskUtils.maskEmail(email), purpose.name(), ttlSeconds);
    }

    /**
     * 校验并单次消费指定场景的邮箱验证码
     * <p>
     * 通过 {@code compute} 在单键原子临界区内完成缺失判定、过期判定、常量时间比对、
     * 5 次试错作废与校验成功立即移除，避免并发校验竞态与重放；
     * 缓存键包含场景，其他场景签发的验证码在此处会被视为不存在。
     *
     * @param rawEmail 原始邮箱输入
     * @param purpose 验证码使用场景
     * @param rawCode 原始验证码输入
     */
    @Override
    public void verifyAndConsume(String rawEmail, EmailCodePurpose purpose, String rawCode) {
        // 步骤 1：校验场景、归一化邮箱并校验 6 位纯数字验证码格式
        if (purpose == null) {
            throw new BizException(ErrorCode.VALIDATION_ERROR, "验证码场景不能为空");
        }
        String email = InputSanitizer.normalizeAndValidateEmail(rawEmail);
        InputSanitizer.validateEmailCode(rawCode);

        Instant now = clock.instant();
        int maxAttempts = authProperties.getEmailCode().getMaxAttempts();
        CodeCacheKey cacheKey = new CodeCacheKey(email, purpose);
        AtomicReference<VerifyResult> resultRef = new AtomicReference<>(new VerifyResult(VerifyStatus.MISSING, 0));

        // 步骤 2：在 compute 原子临界区内完成到期判定、常量时间比对、试错计数与单次消费
        codeCache.asMap().compute(cacheKey, (key, existing) -> {
            if (existing == null) {
                resultRef.set(new VerifyResult(VerifyStatus.MISSING, 0));
                return null;
            }
            if (now.isAfter(existing.expiresAt())) {
                // 已过期立即移除记录，避免残留
                resultRef.set(new VerifyResult(VerifyStatus.EXPIRED, existing.failedAttempts()));
                return null;
            }
            if (!MessageDigest.isEqual(existing.code().getBytes(StandardCharsets.UTF_8), rawCode.getBytes(StandardCharsets.UTF_8))) {
                int failedAttempts = existing.failedAttempts() + 1;
                if (failedAttempts >= maxAttempts) {
                    // 达到试错上限立即作废验证码
                    resultRef.set(new VerifyResult(VerifyStatus.ATTEMPTS_EXCEEDED, failedAttempts));
                    return null;
                }
                // 未达上限时更新失败计数，保留原验证码继续有效
                resultRef.set(new VerifyResult(VerifyStatus.MISMATCH, failedAttempts));
                return new CodeRecord(existing.code(), existing.issuedAt(), existing.expiresAt(), failedAttempts);
            }
            // 步骤 3：校验通过立即移除记录，实现单次消费防重放
            resultRef.set(new VerifyResult(VerifyStatus.SUCCESS, existing.failedAttempts()));
            return null;
        });

        VerifyResult result = resultRef.get();
        String maskedEmail = MaskUtils.maskEmail(email);
        switch (result.status()) {
            case SUCCESS -> log.info("邮箱验证码校验通过并已消费，收件邮箱={}，场景={}", maskedEmail, purpose.name());
            case MISSING -> {
                log.warn("邮箱验证码校验被拒：未找到有效记录，收件邮箱={}，场景={}", maskedEmail, purpose.name());
                throw new BizException(ErrorCode.EMAIL_CODE_INVALID, "请先获取邮箱验证码");
            }
            case EXPIRED -> {
                log.warn("邮箱验证码校验被拒：验证码已过期，收件邮箱={}，场景={}", maskedEmail, purpose.name());
                throw new BizException(ErrorCode.EMAIL_CODE_EXPIRED, "验证码已过期，请重新获取");
            }
            case ATTEMPTS_EXCEEDED -> {
                log.warn("邮箱验证码校验被拒：连续输错达到上限并作废，收件邮箱={}，场景={}，失败次数={}", maskedEmail, purpose.name(), result.failedAttempts());
                throw new BizException(ErrorCode.EMAIL_CODE_INVALID, "验证码错误次数过多，请重新获取");
            }
            case MISMATCH -> {
                log.warn("邮箱验证码校验被拒：验证码不正确，收件邮箱={}，场景={}，失败次数={}", maskedEmail, purpose.name(), result.failedAttempts());
                throw new BizException(ErrorCode.EMAIL_CODE_INVALID, "验证码不正确");
            }
            default -> throw new IllegalStateException("未预期的验证码校验状态: " + result.status());
        }
    }

    /**
     * 验证码缓存键：由归一化邮箱与验证码场景唯一确定
     *
     * @param email 归一化邮箱
     * @param purpose 验证码使用场景
     */
    private record CodeCacheKey(String email, EmailCodePurpose purpose) {
    }

    /**
     * 验证码缓存记录
     *
     * @param code 6 位纯数字验证码
     * @param issuedAt 签发时间
     * @param expiresAt 过期时间
     * @param failedAttempts 已失败校验次数
     */
    private record CodeRecord(String code, Instant issuedAt, Instant expiresAt, int failedAttempts) {
    }

    /**
     * 验证码校验结果状态
     */
    private enum VerifyStatus {

        /**
         * 校验通过
         */
        SUCCESS,

        /**
         * 不存在有效验证码记录
         */
        MISSING,

        /**
         * 验证码已过期
         */
        EXPIRED,

        /**
         * 验证码不匹配但未达到试错上限
         */
        MISMATCH,

        /**
         * 连续输错达到上限并已作废
         */
        ATTEMPTS_EXCEEDED
    }

    /**
     * 验证码校验结果
     *
     * @param status 校验状态
     * @param failedAttempts 失败次数
     */
    private record VerifyResult(VerifyStatus status, int failedAttempts) {
    }
}
