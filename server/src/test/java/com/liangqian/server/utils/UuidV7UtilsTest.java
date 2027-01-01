package com.liangqian.server.utils;

import com.liangqian.server.exception.BizException;
import com.liangqian.server.pojo.enums.ErrorCode;
import org.junit.jupiter.api.Test;

import java.time.Clock;
import java.time.Instant;
import java.time.ZoneOffset;
import java.util.HashSet;
import java.util.Set;
import java.util.UUID;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertNotNull;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;

/**
 * {@link UuidV7Utils} 单元测试
 * <p>
 * 覆盖 RFC 9562 位布局、固定时钟时间戳编码、同毫秒单调递增序列与 UUIDv7 解析校验。
 */
class UuidV7UtilsTest {

    /**
     * 固定未来时钟，避免受系统真实时间与测试执行顺序影响
     */
    private static final Instant FIXED_INSTANT = Instant.parse("2100-01-01T00:00:00.123Z");
    private static final Clock FIXED_CLOCK = Clock.fixed(FIXED_INSTANT, ZoneOffset.UTC);

    /**
     * 验证生成的 UUID 符合 RFC 9562 版本号、变体位与 48 位时间戳编码
     */
    @Test
    void shouldGenerateRfc9562CompliantUuidV7WithFixedClockTimestamp() {
        UUID uuid = UuidV7Utils.nextId(FIXED_CLOCK);

        assertNotNull(uuid);
        assertTrue(UuidV7Utils.isValidUuidV7(uuid), "生成的 UUID 应满足 UUIDv7 位规范");
        assertEquals(7, uuid.version(), "版本号位必须为 7");
        assertEquals(2, uuid.variant(), "变体位必须为 IETF 10");

        long timestampMillis = uuid.getMostSignificantBits() >>> 16;
        assertEquals(FIXED_INSTANT.toEpochMilli(), timestampMillis, "高 48 位应精确编码 UTC 毫秒时间戳");

        long variantBits = (uuid.getLeastSignificantBits() >>> 62) & 0x3L;
        assertEquals(2L, variantBits, "低 64 位最高 2 位必须为 10");

        int sequence = (int) (uuid.getMostSignificantBits() & 0x0FFFL);
        assertTrue(sequence >= 0 && sequence <= 0xFFF, "12 位序列应位于合法范围");
    }

    /**
     * 验证同一毫秒内连续生成的 UUIDv7 序列严格递增
     */
    @Test
    void shouldIncrementSequenceMonotonicallyWithinSameMillisecond() {
        UUID first = UuidV7Utils.nextId(FIXED_CLOCK);
        long previousTimestamp = first.getMostSignificantBits() >>> 16;
        int previousSequence = (int) (first.getMostSignificantBits() & 0x0FFFL);

        Set<UUID> generated = new HashSet<>();
        generated.add(first);

        for (int i = 0; i < 50; i++) {
            UUID current = UuidV7Utils.nextId(FIXED_CLOCK);
            long currentTimestamp = current.getMostSignificantBits() >>> 16;
            int currentSequence = (int) (current.getMostSignificantBits() & 0x0FFFL);

            assertEquals(previousTimestamp, currentTimestamp, "同一毫秒内时间戳位应保持不变");
            assertEquals(previousSequence + 1, currentSequence, "同毫秒内 12 位序列应逐次递增");
            assertTrue(generated.add(current), "连续生成的 UUIDv7 不应重复");

            previousTimestamp = currentTimestamp;
            previousSequence = currentSequence;
        }
    }

    /**
     * 验证默认系统时钟生成的 UUIDv7 合法且不重复
     */
    @Test
    void shouldGenerateValidAndUniqueUuidV7WithSystemClock() {
        UUID first = UuidV7Utils.nextId();
        UUID second = UuidV7Utils.nextId();

        assertTrue(UuidV7Utils.isValidUuidV7(first));
        assertTrue(UuidV7Utils.isValidUuidV7(second));
        assertFalse(first.equals(second), "连续生成的 UUIDv7 不应相同");
        assertTrue((first.getMostSignificantBits() >>> 16) > 0, "时间戳位应大于 0");
    }

    /**
     * 验证 UUIDv7 合法性判断会拒绝 null 与非 v7 UUID
     */
    @Test
    void shouldRejectNullAndNonV7Uuid() {
        assertFalse(UuidV7Utils.isValidUuidV7(null));
        assertFalse(UuidV7Utils.isValidUuidV7(UUID.randomUUID()), "随机 UUIDv4 不应被判定为 UUIDv7");
        assertFalse(UuidV7Utils.isValidUuidV7(UUID.nameUUIDFromBytes("liangqian".getBytes())),
                "基于名称的 UUIDv3 不应被判定为 UUIDv7");
    }

    /**
     * 验证 UUIDv7 字符串解析与非法输入异常
     */
    @Test
    void shouldParseValidUuidV7AndThrowBizExceptionForInvalidInput() {
        UUID uuid = UuidV7Utils.nextId(FIXED_CLOCK);
        assertEquals(uuid, UuidV7Utils.parseUuidV7(uuid.toString()));

        BizException blankError = assertThrows(BizException.class, () -> UuidV7Utils.parseUuidV7("  "));
        assertEquals(ErrorCode.VALIDATION_ERROR, blankError.getErrorCode());

        BizException nullError = assertThrows(BizException.class, () -> UuidV7Utils.parseUuidV7(null));
        assertEquals(ErrorCode.VALIDATION_ERROR, nullError.getErrorCode());

        BizException malformedError = assertThrows(BizException.class, () -> UuidV7Utils.parseUuidV7("not-a-uuid"));
        assertEquals(ErrorCode.VALIDATION_ERROR, malformedError.getErrorCode());

        UUID uuidV4 = UUID.randomUUID();
        BizException wrongVersionError = assertThrows(BizException.class,
                () -> UuidV7Utils.parseUuidV7(uuidV4.toString()));
        assertEquals(ErrorCode.VALIDATION_ERROR, wrongVersionError.getErrorCode());
    }
}
