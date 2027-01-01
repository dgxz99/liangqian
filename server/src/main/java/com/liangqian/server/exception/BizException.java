package com.liangqian.server.exception;

import com.liangqian.server.pojo.enums.ErrorCode;
import lombok.Getter;

/**
 * 业务异常
 * <p>
 * 由 Service 或工具类在校验失败、权限不足、资源冲突等可预期场景抛出，
 * 携带语义错误码与面向调用方的中文提示，由全局异常处理器映射为统一响应信封。
 */
@Getter
public class BizException extends RuntimeException {

    /**
     * 语义错误码
     */
    private final ErrorCode errorCode;

    /**
     * 使用错误码默认提示构造业务异常
     *
     * @param errorCode 语义错误码
     */
    public BizException(ErrorCode errorCode) {
        super(errorCode.getDefaultMessage());
        this.errorCode = errorCode;
    }

    /**
     * 使用自定义提示构造业务异常
     *
     * @param errorCode 语义错误码
     * @param message 自定义提示信息，为空白时回退为错误码默认提示
     */
    public BizException(ErrorCode errorCode, String message) {
        super(resolveMessage(errorCode, message));
        this.errorCode = errorCode;
    }

    /**
     * 使用自定义提示与根因异常构造业务异常
     *
     * @param errorCode 语义错误码
     * @param message 自定义提示信息，为空白时回退为错误码默认提示
     * @param cause 根因异常
     */
    public BizException(ErrorCode errorCode, String message, Throwable cause) {
        super(resolveMessage(errorCode, message), cause);
        this.errorCode = errorCode;
    }

    /**
     * 解析最终对外提示信息
     *
     * @param errorCode 语义错误码
     * @param message 自定义提示信息
     * @return 非空提示信息
     */
    private static String resolveMessage(ErrorCode errorCode, String message) {
        if (message == null || message.isBlank()) {
            return errorCode.getDefaultMessage();
        }
        return message;
    }
}
