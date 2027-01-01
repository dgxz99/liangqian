package com.liangqian.server.utils;

import com.liangqian.server.exception.BizException;
import com.liangqian.server.pojo.enums.ErrorCode;

import java.security.SecureRandom;
import java.time.Clock;
import java.util.Objects;
import java.util.UUID;

/**
 * RFC 9562 UUIDv7 生成与校验工具
 * <p>
 * 位布局：48 位 UTC 毫秒时间戳 + 4 位版本号（{@code 0111}）+ 12 位同毫秒单调递增序列 +
 * 2 位变体位（{@code 10}）+ 62 位安全随机数。同一毫秒内通过递增序列保证生成的 UUIDv7
 * 严格有序，避免批量创建时出现乱序主键。
 */
public final class UuidV7Utils {

    /**
     * 48 位时间戳掩码
     */
    private static final long TIMESTAMP_MASK = 0xFFFFFFFFFFFFL;

    /**
     * 版本号 7 对应的位段（位于高 64 位 bit 15~12）
     */
    private static final long VERSION_7_BITS = 0x7000L;

    /**
     * 12 位序列掩码与最大值
     */
    private static final int SEQUENCE_MASK = 0x0FFF;
    private static final int SEQUENCE_MAX = 0x0FFF;

    /**
     * IETF 变体位 {@code 10}（位于低 64 位 bit 63~62）
     */
    private static final long VARIANT_BITS = 0x8000000000000000L;

    /**
     * 62 位随机位掩码
     */
    private static final long RANDOM_62_BITS_MASK = 0x3FFFFFFFFFFFFFFFL;

    /**
     * 安全随机数生成器（仅用于生成不可预测的 62 位随机段）
     */
    private static final SecureRandom SECURE_RANDOM = new SecureRandom();

    /**
     * 单调序列状态锁
     */
    private static final Object SEQUENCE_LOCK = new Object();

    /**
     * 上一次生成使用的毫秒时间戳
     */
    private static long lastTimestampMillis = -1L;

    /**
     * 当前毫秒已分配到的 12 位序列值
     */
    private static int currentSequence = 0;

    /**
     * 禁止实例化工具类
     */
    private UuidV7Utils() {
    }

    /**
     * 使用系统 UTC 时钟生成 UUIDv7
     *
     * @return 新的 UUIDv7
     */
    public static UUID nextId() {
        return nextId(Clock.systemUTC());
    }

    /**
     * 使用指定时钟生成 UUIDv7
     * <p>
     * 同一毫秒内通过 12 位序列单调递增；序列溢出时自动借用下一毫秒时间戳；
     * 若时钟回拨则沿用上一次时间戳继续递增序列，确保进程内生成的 UUIDv7 始终单调不回退。
     *
     * @param clock 时钟源，不可为空
     * @return 新的 UUIDv7
     */
    public static UUID nextId(Clock clock) {
        Objects.requireNonNull(clock, "clock 不能为空");
        long nowMillis = clock.millis();
        long timestampMillis;
        int sequence;
        synchronized (SEQUENCE_LOCK) {
            if (lastTimestampMillis < 0 || nowMillis > lastTimestampMillis) {
                // 进入新毫秒：重置序列从 0 开始
                lastTimestampMillis = nowMillis;
                currentSequence = 0;
            } else {
                // 同毫秒或时钟回拨：递增 12 位序列
                currentSequence++;
                if (currentSequence > SEQUENCE_MAX) {
                    // 同毫秒序列耗尽：推进 1 毫秒并重置序列，避免溢出回绕破坏单调性
                    lastTimestampMillis++;
                    currentSequence = 0;
                }
            }
            timestampMillis = lastTimestampMillis;
            sequence = currentSequence;
        }
        // 拼接高 64 位：48 位时间戳 + 版本号 0111 + 12 位单调序列
        long mostSignificantBits = ((timestampMillis & TIMESTAMP_MASK) << 16)
                | VERSION_7_BITS
                | (sequence & SEQUENCE_MASK);
        // 拼接低 64 位：变体位 10 + 62 位安全随机数
        long random62Bits = SECURE_RANDOM.nextLong() & RANDOM_62_BITS_MASK;
        long leastSignificantBits = VARIANT_BITS | random62Bits;
        return new UUID(mostSignificantBits, leastSignificantBits);
    }

    /**
     * 判断 UUID 是否为符合 RFC 9562 的 UUIDv7
     *
     * @param uuid 待校验 UUID
     * @return 版本号为 7 且具备 IETF 变体位时返回 true
     */
    public static boolean isValidUuidV7(UUID uuid) {
        if (uuid == null) {
            return false;
        }
        return uuid.version() == 7 && uuid.variant() == 2;
    }

    /**
     * 解析并校验 UUIDv7 字符串
     *
     * @param value UUID 字符串
     * @return 解析后的 UUIDv7
     * @throws BizException 字符串为空、格式非法或版本不是 UUIDv7 时抛出
     */
    public static UUID parseUuidV7(String value) {
        if (value == null || value.isBlank()) {
            throw new BizException(ErrorCode.VALIDATION_ERROR, "UUIDv7 不能为空");
        }
        UUID parsed;
        try {
            parsed = UUID.fromString(value);
        } catch (IllegalArgumentException ex) {
            throw new BizException(ErrorCode.VALIDATION_ERROR, "UUIDv7 格式非法");
        }
        if (!isValidUuidV7(parsed)) {
            throw new BizException(ErrorCode.VALIDATION_ERROR, "标识必须为合法的 UUIDv7");
        }
        return parsed;
    }
}
