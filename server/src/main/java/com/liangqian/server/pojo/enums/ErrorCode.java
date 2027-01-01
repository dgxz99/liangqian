package com.liangqian.server.pojo.enums;

import lombok.Getter;
import org.springframework.http.HttpStatus;

/**
 * 服务端统一语义错误码枚举
 * <p>
 * 每个错误码包含对外返回的稳定字符串编码、默认中文提示以及对应的 HTTP 状态码，
 * 由全局异常处理器映射为统一响应信封 {@code ApiResponse}，确保多端客户端可按编码精确分支处理。
 */
@Getter
public enum ErrorCode {

    /**
     * 请求成功
     */
    OK("OK", "成功", HttpStatus.OK),

    /**
     * 参数校验失败（字段格式、长度或业务边界不满足约定）
     */
    VALIDATION_ERROR("VALIDATION_ERROR", "参数校验失败", HttpStatus.BAD_REQUEST),

    /**
     * 请求格式或参数绑定错误
     */
    BAD_REQUEST("BAD_REQUEST", "请求参数错误", HttpStatus.BAD_REQUEST),

    /**
     * 未登录或登录状态已失效
     */
    UNAUTHORIZED("UNAUTHORIZED", "未登录或登录已失效", HttpStatus.UNAUTHORIZED),

    /**
     * 令牌签名、版本或状态校验失败
     */
    TOKEN_INVALID("TOKEN_INVALID", "登录凭证无效或已失效", HttpStatus.UNAUTHORIZED),

    /**
     * 已登录但无权访问目标资源
     */
    FORBIDDEN("FORBIDDEN", "无权访问该资源", HttpStatus.FORBIDDEN),

    /**
     * 目标资源不存在
     */
    NOT_FOUND("NOT_FOUND", "请求的资源不存在", HttpStatus.NOT_FOUND),

    /**
     * 资源状态冲突
     */
    CONFLICT("CONFLICT", "资源状态冲突", HttpStatus.CONFLICT),

    /**
     * 请求过于频繁触发限流
     */
    TOO_MANY_REQUESTS("TOO_MANY_REQUESTS", "请求过于频繁，请稍后重试", HttpStatus.TOO_MANY_REQUESTS),

    /**
     * 邮箱验证码错误
     */
    EMAIL_CODE_INVALID("EMAIL_CODE_INVALID", "邮箱验证码错误", HttpStatus.BAD_REQUEST),

    /**
     * 邮箱验证码已过期或已作废
     */
    EMAIL_CODE_EXPIRED("EMAIL_CODE_EXPIRED", "邮箱验证码已过期，请重新获取", HttpStatus.BAD_REQUEST),

    /**
     * 邮箱验证码发送处于冷却期内
     */
    EMAIL_CODE_COOLDOWN("EMAIL_CODE_COOLDOWN", "验证码发送过于频繁，请稍后再试", HttpStatus.TOO_MANY_REQUESTS),

    /**
     * 邮箱已被活跃账号占用
     */
    EMAIL_ALREADY_REGISTERED("EMAIL_ALREADY_REGISTERED", "该邮箱已注册", HttpStatus.CONFLICT),

    /**
     * 邮箱或密码凭证不正确
     */
    INVALID_CREDENTIALS("INVALID_CREDENTIALS", "邮箱或密码错误", HttpStatus.UNAUTHORIZED),

    /**
     * 账号尚未设置密码
     */
    PASSWORD_NOT_SET("PASSWORD_NOT_SET", "账号尚未设置密码，请使用验证码登录或重置密码", HttpStatus.BAD_REQUEST),

    /**
     * 注销账号前必须先转移共享账本所有权
     */
    OWNER_TRANSFER_REQUIRED("OWNER_TRANSFER_REQUIRED", "仍为共享账本所有者，请先转移所有权", HttpStatus.CONFLICT),

    /**
     * 账本访问权限已被撤销
     */
    BOOK_ACCESS_REVOKED("BOOK_ACCESS_REVOKED", "无权访问该账本或已被移出", HttpStatus.FORBIDDEN),

    /**
     * 邀请凭证无效
     */
    INVITE_INVALID("INVITE_INVALID", "邀请链接无效", HttpStatus.BAD_REQUEST),

    /**
     * 邀请凭证已过期或已失效
     */
    INVITE_EXPIRED("INVITE_EXPIRED", "邀请链接已过期", HttpStatus.BAD_REQUEST),

    /**
     * 媒体文件 MIME 类型不在白名单内
     */
    MEDIA_TYPE_NOT_ALLOWED("MEDIA_TYPE_NOT_ALLOWED", "不支持的文件类型", HttpStatus.BAD_REQUEST),

    /**
     * 媒体文件大小超过上限
     */
    MEDIA_SIZE_EXCEEDED("MEDIA_SIZE_EXCEEDED", "文件大小超过限制", HttpStatus.CONTENT_TOO_LARGE),

    /**
     * 媒体文件内容哈希与服务端实测不一致
     */
    MEDIA_HASH_MISMATCH("MEDIA_HASH_MISMATCH", "文件内容哈希不匹配", HttpStatus.BAD_REQUEST),

    /**
     * 服务端内部未预期异常
     */
    INTERNAL_ERROR("INTERNAL_ERROR", "服务器内部错误，请稍后重试", HttpStatus.INTERNAL_SERVER_ERROR);

    /**
     * 对外返回的稳定字符串错误码
     */
    private final String code;

    /**
     * 默认中文提示信息
     */
    private final String defaultMessage;

    /**
     * 对应的 HTTP 状态码
     */
    private final HttpStatus httpStatus;

    /**
     * 构造语义错误码
     *
     * @param code 对外返回的稳定字符串错误码
     * @param defaultMessage 默认中文提示信息
     * @param httpStatus 对应的 HTTP 状态码
     */
    ErrorCode(String code, String defaultMessage, HttpStatus httpStatus) {
        this.code = code;
        this.defaultMessage = defaultMessage;
        this.httpStatus = httpStatus;
    }
}
