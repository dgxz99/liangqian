package com.liangqian.server.utils;

import com.liangqian.server.exception.BizException;
import com.liangqian.server.pojo.entity.Bill;
import com.liangqian.server.pojo.enums.BillSource;
import com.liangqian.server.pojo.enums.ErrorCode;
import com.liangqian.server.pojo.enums.TransactionType;
import org.junit.jupiter.api.Test;

import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.time.OffsetDateTime;
import java.time.ZoneOffset;
import java.time.temporal.ChronoUnit;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertSame;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;

/**
 * {@link SyncClockUtils} 单元测试
 * <p>
 * 覆盖过去时间原样转 UTC、未来容忍边界（+5 分钟整不钳制）、超限钳制至服务端 UTC、
 * 空更新时间校验以及账单场景下仅钳制 updatedAt 而不篡改 occurredAt。
 */
class SyncClockUtilsTest {

    /**
     * 固定服务端 UTC 时间
     */
    private static final Instant SERVER_INSTANT = Instant.parse("2026-12-15T10:00:00Z");

    /**
     * 固定 UTC 服务端时钟
     */
    private static final Clock FIXED_CLOCK = Clock.fixed(SERVER_INSTANT, ZoneOffset.UTC);

    /**
     * 验证过去时间原样保留瞬时值并转换为 UTC 偏移且不钳制
     */
    @Test
    void shouldKeepPastTimeAndConvertToUtcWithoutClamping() {
        OffsetDateTime clientUpdatedAt = OffsetDateTime.parse("2026-12-15T09:00:00+08:00");

        SyncClockUtils.ClampResult result = SyncClockUtils.clampUpdatedAt(clientUpdatedAt, FIXED_CLOCK);

        assertFalse(result.clamped());
        assertEquals(ZoneOffset.UTC, result.effectiveUpdatedAt().getOffset());
        assertEquals(clientUpdatedAt.toInstant(), result.effectiveUpdatedAt().toInstant());
    }

    /**
     * 验证超前 4 分 59 秒与恰好超前 5 分钟均不钳制
     */
    @Test
    void shouldNotClampWithinAndAtMaxFutureDriftBoundary() {
        OffsetDateTime serverNow = OffsetDateTime.ofInstant(SERVER_INSTANT, ZoneOffset.UTC);

        OffsetDateTime withinBoundary = serverNow.plusSeconds(4 * 60 + 59);
        SyncClockUtils.ClampResult withinResult = SyncClockUtils.clampUpdatedAt(withinBoundary, FIXED_CLOCK);
        assertFalse(withinResult.clamped());
        assertEquals(withinBoundary.toInstant(), withinResult.effectiveUpdatedAt().toInstant());
        assertEquals(ZoneOffset.UTC, withinResult.effectiveUpdatedAt().getOffset());

        OffsetDateTime exactBoundary = serverNow.plus(SyncClockUtils.MAX_FUTURE_DRIFT);
        SyncClockUtils.ClampResult exactResult = SyncClockUtils.clampUpdatedAt(exactBoundary, FIXED_CLOCK);
        assertFalse(exactResult.clamped());
        assertEquals(exactBoundary.toInstant(), exactResult.effectiveUpdatedAt().toInstant());
        assertEquals(ZoneOffset.UTC, exactResult.effectiveUpdatedAt().getOffset());
    }

    /**
     * 验证超前 5 分 1 秒与超前 1 年均钳制为服务端当前 UTC 时间
     */
    @Test
    void shouldClampWhenFutureDriftExceedsMaxBoundary() {
        OffsetDateTime serverNow = OffsetDateTime.ofInstant(SERVER_INSTANT, ZoneOffset.UTC);

        OffsetDateTime justOverBoundary = serverNow.plusMinutes(5).plusSeconds(1).withOffsetSameInstant(ZoneOffset.ofHours(8));
        SyncClockUtils.ClampResult justOverResult = SyncClockUtils.clampUpdatedAt(justOverBoundary, FIXED_CLOCK);
        assertTrue(justOverResult.clamped());
        assertEquals(ZoneOffset.UTC, justOverResult.effectiveUpdatedAt().getOffset());
        assertEquals(SERVER_INSTANT, justOverResult.effectiveUpdatedAt().toInstant());

        OffsetDateTime oneYearAhead = serverNow.plus(Duration.ofDays(365));
        SyncClockUtils.ClampResult oneYearResult = SyncClockUtils.clampUpdatedAt(oneYearAhead, FIXED_CLOCK);
        assertTrue(oneYearResult.clamped());
        assertEquals(ZoneOffset.UTC, oneYearResult.effectiveUpdatedAt().getOffset());
        assertEquals(SERVER_INSTANT, oneYearResult.effectiveUpdatedAt().toInstant());
    }

    /**
     * 验证客户端同步更新时间为 null 时抛出 VALIDATION_ERROR
     */
    @Test
    void shouldRejectNullUpdatedAtWithValidationError() {
        BizException exception = assertThrows(BizException.class,
                () -> SyncClockUtils.clampUpdatedAt(null, FIXED_CLOCK));

        assertEquals(ErrorCode.VALIDATION_ERROR, exception.getErrorCode());
        assertEquals("同步更新时间不能为空", exception.getMessage());
    }

    /**
     * 验证处理账单时仅钳制 updatedAt，业务发生时间 occurredAt 完整保留原值
     */
    @Test
    void shouldClampOnlyUpdatedAtAndPreserveBillOccurredAt() {
        OffsetDateTime serverNow = OffsetDateTime.ofInstant(SERVER_INSTANT, ZoneOffset.UTC);
        OffsetDateTime rawOccurredAt = serverNow.plusYears(1).truncatedTo(ChronoUnit.MICROS);
        OffsetDateTime rawUpdatedAt = serverNow.plusYears(1).truncatedTo(ChronoUnit.MICROS);

        Bill bill = Bill.builder()
                .id(UuidV7Utils.nextId())
                .accountBookId(UuidV7Utils.nextId())
                .transactionType(TransactionType.EXPENSE)
                .amountCents(1288L)
                .occurredAt(rawOccurredAt)
                .source(BillSource.MANUAL)
                .createdAt(serverNow.minusDays(1))
                .updatedAt(rawUpdatedAt)
                .build();

        SyncClockUtils.ClampResult result = SyncClockUtils.clampUpdatedAt(bill.getUpdatedAt(), FIXED_CLOCK);
        bill.setUpdatedAt(result.effectiveUpdatedAt());

        assertTrue(result.clamped());
        assertEquals(SERVER_INSTANT, bill.getUpdatedAt().toInstant());
        assertEquals(rawOccurredAt.toInstant(), bill.getOccurredAt().toInstant());
        assertSame(rawOccurredAt, bill.getOccurredAt());
    }
}
