package com.liangqian.server.utils;

import com.liangqian.server.exception.BizException;
import com.liangqian.server.pojo.enums.ErrorCode;
import lombok.extern.slf4j.Slf4j;

import java.time.Clock;
import java.time.Duration;
import java.time.OffsetDateTime;
import java.time.ZoneOffset;

/**
 * 同步时钟偏移钳制工具
 * <p>
 * 客户端系统时钟可能超前服务端，若直接参与 LWW 判定会导致该设备长期压制其他设备的正常更新。
 * 本工具仅钳制 LWW 更新时间戳 {@code updated_at}，绝不修改账单业务发生时间 {@code occurred_at}。
 */
@Slf4j
public final class SyncClockUtils {

    /**
     * 允许客户端时钟超前服务端的最大容忍偏移
     */
    public static final Duration MAX_FUTURE_DRIFT = Duration.ofMinutes(5);

    /**
     * 禁止实例化工具类
     */
    private SyncClockUtils() {
    }

    /**
     * 将客户端同步更新时间戳钳制为安全的 UTC 时间
     * <p>
     * 客户端时间超前服务端 UTC 超过 {@link #MAX_FUTURE_DRIFT} 时，钳制为服务端当前 UTC 时间并记录 WARN 日志；
     * 否则原样保留客户端瞬时时间并转换为 UTC 偏移。
     *
     * @param clientUpdatedAt 客户端上报的更新时间（UTC 或任意时区偏移）
     * @param clock 服务端时钟源
     * @return 钳制结果，包含生效的 UTC 更新时间与是否发生钳制
     * @throws BizException 客户端更新时间为 null 时抛出 VALIDATION_ERROR
     */
    public static ClampResult clampUpdatedAt(OffsetDateTime clientUpdatedAt, Clock clock) {
        if (clientUpdatedAt == null) {
            throw new BizException(ErrorCode.VALIDATION_ERROR, "同步更新时间不能为空");
        }
        OffsetDateTime serverNow = OffsetDateTime.now(clock).withOffsetSameInstant(ZoneOffset.UTC);
        if (clientUpdatedAt.isAfter(serverNow.plus(MAX_FUTURE_DRIFT))) {
            // 客户端时钟超前过多：钳制为服务端当前 UTC，避免 LWW 被未来时间戳长期压制
            log.warn("客户端同步更新时间超前服务端超过 {}，已钳制为服务端 UTC 时间，clientUpdatedAt={}, serverNow={}",
                    MAX_FUTURE_DRIFT, clientUpdatedAt, serverNow);
            return new ClampResult(serverNow, true);
        }
        return new ClampResult(clientUpdatedAt.withOffsetSameInstant(ZoneOffset.UTC), false);
    }

    /**
     * 同步更新时间钳制结果
     *
     * @param effectiveUpdatedAt 最终参与 LWW 判定的 UTC 更新时间
     * @param clamped 是否发生了时钟超前钳制
     */
    public record ClampResult(OffsetDateTime effectiveUpdatedAt, boolean clamped) {
    }
}
