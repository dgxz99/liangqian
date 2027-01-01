package com.liangqian.server.exception;

import cn.dev33.satoken.exception.NotLoginException;
import com.liangqian.server.pojo.enums.ErrorCode;
import com.liangqian.server.pojo.resp.ApiResponse;
import jakarta.validation.ConstraintViolation;
import jakarta.validation.ConstraintViolationException;
import lombok.extern.slf4j.Slf4j;
import org.springframework.context.MessageSourceResolvable;
import org.springframework.http.ResponseEntity;
import org.springframework.http.converter.HttpMessageNotReadableException;
import org.springframework.web.bind.MethodArgumentNotValidException;
import org.springframework.web.bind.MissingServletRequestParameterException;
import org.springframework.web.bind.annotation.ExceptionHandler;
import org.springframework.web.bind.annotation.RestControllerAdvice;
import org.springframework.web.method.annotation.HandlerMethodValidationException;
import org.springframework.web.method.annotation.MethodArgumentTypeMismatchException;
import org.springframework.web.multipart.MaxUploadSizeExceededException;
import org.springframework.web.servlet.resource.NoResourceFoundException;

import java.util.List;
import java.util.Objects;

/**
 * 全局异常处理器
 * <p>
 * 将业务异常、参数校验异常与未预期系统异常统一映射为 {@link ApiResponse} 响应信封与对应 HTTP 状态码。
 * 4xx 业务与参数异常记录精简 WARN 日志便于追踪，5xx 系统异常记录 ERROR 完整堆栈，
 * 但对外仅返回通用 {@link ErrorCode#INTERNAL_ERROR}，避免泄漏内部实现细节与堆栈信息。
 */
@Slf4j
@RestControllerAdvice
public class GlobalExceptionHandler {

    /**
     * 处理业务异常
     *
     * @param ex 业务异常
     * @return 统一失败响应
     */
    @ExceptionHandler(BizException.class)
    public ResponseEntity<ApiResponse<Void>> handleBizException(BizException ex) {
        ErrorCode errorCode = ex.getErrorCode();
        if (errorCode.getHttpStatus().is5xxServerError()) {
            log.error("业务异常落入服务端错误码，code={}", errorCode.getCode(), ex);
            return buildFailResponse(ErrorCode.INTERNAL_ERROR, ErrorCode.INTERNAL_ERROR.getDefaultMessage());
        }
        log.warn("业务异常 code={}，message={}", errorCode.getCode(), ex.getMessage());
        return buildFailResponse(errorCode, ex.getMessage());
    }

    /**
     * 处理 Sa-Token 未登录或登录失效异常
     * <p>
     * 统一映射为 HTTP 401 与 {@link ErrorCode#TOKEN_INVALID}，避免落入 500 系统异常分支；
     * 日志不记录异常消息与令牌内容，防止泄漏明文凭证
     *
     * @param ex 未登录异常
     * @return 统一失败响应
     */
    @ExceptionHandler(NotLoginException.class)
    public ResponseEntity<ApiResponse<Void>> handleNotLoginException(NotLoginException ex) {
        log.warn("Sa-Token 鉴权失败，未登录或登录已失效，errorType={}", ex.getType());
        return buildFailResponse(ErrorCode.TOKEN_INVALID, "登录态已失效，请重新登录");
    }

    /**
     * 处理请求体 Bean Validation 校验失败异常
     *
     * @param ex 请求体校验异常
     * @return 统一失败响应
     */
    @ExceptionHandler(MethodArgumentNotValidException.class)
    public ResponseEntity<ApiResponse<Void>> handleMethodArgumentNotValid(MethodArgumentNotValidException ex) {
        List<String> messages = ex.getBindingResult().getFieldErrors().stream()
                .map(fieldError -> {
                    String defaultMessage = fieldError.getDefaultMessage();
                    if (defaultMessage == null || defaultMessage.isBlank()) {
                        return fieldError.getField() + " 参数不合法";
                    }
                    return defaultMessage;
                })
                .distinct()
                .toList();
        String message = joinMessages(messages, ErrorCode.VALIDATION_ERROR.getDefaultMessage());
        log.warn("请求体参数校验失败，message={}", message);
        return buildFailResponse(ErrorCode.VALIDATION_ERROR, message);
    }

    /**
     * 处理方法级参数约束校验失败异常
     *
     * @param ex 约束校验异常
     * @return 统一失败响应
     */
    @ExceptionHandler(ConstraintViolationException.class)
    public ResponseEntity<ApiResponse<Void>> handleConstraintViolation(ConstraintViolationException ex) {
        List<String> messages = ex.getConstraintViolations() == null
                ? List.of()
                : ex.getConstraintViolations().stream()
                .map(ConstraintViolation::getMessage)
                .filter(Objects::nonNull)
                .distinct()
                .toList();
        String message = joinMessages(messages, ex.getMessage());
        log.warn("方法参数约束校验失败，message={}", message);
        return buildFailResponse(ErrorCode.VALIDATION_ERROR, message);
    }

    /**
     * 处理控制器方法参数校验失败异常
     *
     * @param ex 控制器方法参数校验异常
     * @return 统一失败响应
     */
    @ExceptionHandler(HandlerMethodValidationException.class)
    public ResponseEntity<ApiResponse<Void>> handleHandlerMethodValidation(HandlerMethodValidationException ex) {
        List<String> messages = ex.getAllErrors().stream()
                .map(MessageSourceResolvable::getDefaultMessage)
                .filter(Objects::nonNull)
                .distinct()
                .toList();
        String message = joinMessages(messages, ErrorCode.VALIDATION_ERROR.getDefaultMessage());
        log.warn("控制器方法参数校验失败，message={}", message);
        return buildFailResponse(ErrorCode.VALIDATION_ERROR, message);
    }

    /**
     * 处理请求体缺失或 JSON 解析失败异常
     *
     * @param ex 请求体解析异常
     * @return 统一失败响应
     */
    @ExceptionHandler(HttpMessageNotReadableException.class)
    public ResponseEntity<ApiResponse<Void>> handleHttpMessageNotReadable(HttpMessageNotReadableException ex) {
        log.warn("请求体解析失败，message={}", ex.getMessage());
        return buildFailResponse(ErrorCode.BAD_REQUEST, "请求体格式错误或无法解析");
    }

    /**
     * 处理路径变量或查询参数类型转换失败异常
     *
     * @param ex 参数类型不匹配异常
     * @return 统一失败响应
     */
    @ExceptionHandler(MethodArgumentTypeMismatchException.class)
    public ResponseEntity<ApiResponse<Void>> handleMethodArgumentTypeMismatch(MethodArgumentTypeMismatchException ex) {
        log.warn("请求参数类型不匹配，parameter={}，message={}", ex.getName(), ex.getMessage());
        return buildFailResponse(ErrorCode.BAD_REQUEST, "请求参数类型错误：" + ex.getName());
    }

    /**
     * 处理必填请求参数缺失异常
     *
     * @param ex 必填参数缺失异常
     * @return 统一失败响应
     */
    @ExceptionHandler(MissingServletRequestParameterException.class)
    public ResponseEntity<ApiResponse<Void>> handleMissingServletRequestParameter(MissingServletRequestParameterException ex) {
        log.warn("缺少必填请求参数，parameter={}", ex.getParameterName());
        return buildFailResponse(ErrorCode.BAD_REQUEST, "缺少必填请求参数：" + ex.getParameterName());
    }

    /**
     * 处理上传文件超过大小上限异常
     *
     * @param ex 上传大小超限异常
     * @return 统一失败响应
     */
    @ExceptionHandler(MaxUploadSizeExceededException.class)
    public ResponseEntity<ApiResponse<Void>> handleMaxUploadSizeExceeded(MaxUploadSizeExceededException ex) {
        log.warn("上传文件大小超过限制，message={}", ex.getMessage());
        return buildFailResponse(ErrorCode.MEDIA_SIZE_EXCEEDED, ErrorCode.MEDIA_SIZE_EXCEEDED.getDefaultMessage());
    }

    /**
     * 处理静态资源或未知路径不存在异常
     *
     * @param ex 资源不存在异常
     * @return 统一失败响应
     */
    @ExceptionHandler(NoResourceFoundException.class)
    public ResponseEntity<ApiResponse<Void>> handleNoResourceFound(NoResourceFoundException ex) {
        log.warn("请求资源不存在，message={}", ex.getMessage());
        return buildFailResponse(ErrorCode.NOT_FOUND, ErrorCode.NOT_FOUND.getDefaultMessage());
    }

    /**
     * 兜底处理未预期系统异常
     * <p>
     * 仅服务端日志记录完整堆栈，对外统一返回 500 与通用错误提示，严禁泄漏异常消息、SQL 或堆栈。
     *
     * @param ex 未预期异常
     * @return 通用内部错误响应
     */
    @ExceptionHandler(Exception.class)
    public ResponseEntity<ApiResponse<Void>> handleUnexpectedException(Exception ex) {
        log.error("系统未预期异常，已脱敏返回通用错误", ex);
        return buildFailResponse(ErrorCode.INTERNAL_ERROR, ErrorCode.INTERNAL_ERROR.getDefaultMessage());
    }

    /**
     * 合并去重后的校验提示信息
     *
     * @param messages 提示信息列表
     * @param fallback 列表为空时的兜底提示
     * @return 最终提示信息
     */
    private String joinMessages(List<String> messages, String fallback) {
        if (messages == null || messages.isEmpty()) {
            if (fallback == null || fallback.isBlank()) {
                return ErrorCode.VALIDATION_ERROR.getDefaultMessage();
            }
            return fallback;
        }
        return String.join("；", messages);
    }

    /**
     * 构造语义错误对应的统一失败响应
     *
     * @param errorCode 语义错误码
     * @param message 提示信息
     * @return 带 HTTP 状态码的统一失败响应
     */
    private ResponseEntity<ApiResponse<Void>> buildFailResponse(ErrorCode errorCode, String message) {
        return ResponseEntity.status(errorCode.getHttpStatus()).body(ApiResponse.fail(errorCode, message));
    }
}
