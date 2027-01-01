package com.liangqian.server.pojo.resp;

import com.liangqian.server.pojo.enums.ErrorCode;
import io.swagger.v3.oas.annotations.media.Schema;
import lombok.AccessLevel;
import lombok.AllArgsConstructor;
import lombok.Getter;

import java.time.OffsetDateTime;
import java.time.ZoneOffset;

/**
 * 统一响应信封
 * <p>
 * 除流式二进制下载与 WebSocket 外，全部 REST 接口均返回
 * {@code { code, message, data, timestamp }} 结构，其中 {@code timestamp} 固定为 UTC 时间。
 *
 * @param <T> 响应业务数据类型
 */
@Getter
@AllArgsConstructor(access = AccessLevel.PRIVATE)
@Schema(description = "统一响应信封")
public class ApiResponse<T> {

    /**
     * 语义错误码（成功固定为 {@code OK}）
     */
    @Schema(description = "语义错误码，成功固定为 OK", example = "OK")
    private final String code;

    /**
     * 面向调用方的提示信息
     */
    @Schema(description = "提示信息", example = "成功")
    private final String message;

    /**
     * 业务响应数据，失败时为 null
     */
    @Schema(description = "业务响应数据，失败时为 null")
    private final T data;

    /**
     * 响应生成时间（UTC）
     */
    @Schema(description = "响应生成时间（UTC）", example = "2026-01-01T00:00:00Z")
    private final OffsetDateTime timestamp;

    /**
     * 构造无业务数据的成功响应
     *
     * @param <T> 响应数据类型
     * @return 成功响应信封
     */
    public static <T> ApiResponse<T> ok() {
        return ok(null);
    }

    /**
     * 构造携带业务数据的成功响应
     *
     * @param data 业务响应数据
     * @param <T> 响应数据类型
     * @return 成功响应信封
     */
    public static <T> ApiResponse<T> ok(T data) {
        return new ApiResponse<>(ErrorCode.OK.getCode(), ErrorCode.OK.getDefaultMessage(), data, nowUtc());
    }

    /**
     * 使用错误码默认中文提示构造失败响应
     *
     * @param errorCode 语义错误码
     * @param <T> 响应数据类型
     * @return 失败响应信封
     */
    public static <T> ApiResponse<T> fail(ErrorCode errorCode) {
        return fail(errorCode, errorCode.getDefaultMessage());
    }

    /**
     * 使用自定义提示构造失败响应
     * <p>
     * 自定义提示为空白时回退为错误码默认提示。
     *
     * @param errorCode 语义错误码
     * @param message 自定义提示信息
     * @param <T> 响应数据类型
     * @return 失败响应信封
     */
    public static <T> ApiResponse<T> fail(ErrorCode errorCode, String message) {
        String resolvedMessage = message;
        if (resolvedMessage == null || resolvedMessage.isBlank()) {
            resolvedMessage = errorCode.getDefaultMessage();
        }
        return new ApiResponse<>(errorCode.getCode(), resolvedMessage, null, nowUtc());
    }

    /**
     * 获取当前 UTC 时间
     *
     * @return UTC 偏移时间
     */
    private static OffsetDateTime nowUtc() {
        return OffsetDateTime.now(ZoneOffset.UTC);
    }
}
