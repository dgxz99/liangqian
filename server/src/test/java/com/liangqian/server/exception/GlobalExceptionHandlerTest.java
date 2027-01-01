package com.liangqian.server.exception;

import com.liangqian.server.pojo.enums.ErrorCode;
import com.liangqian.server.pojo.resp.ApiResponse;
import jakarta.validation.ConstraintViolationException;
import jakarta.validation.constraints.Email;
import jakarta.validation.constraints.Min;
import jakarta.validation.constraints.NotBlank;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.http.HttpMethod;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.ResultActions;
import org.springframework.test.web.servlet.setup.MockMvcBuilders;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;
import org.springframework.web.multipart.MaxUploadSizeExceededException;
import org.springframework.web.servlet.resource.NoResourceFoundException;

import java.util.Set;

import static org.hamcrest.Matchers.containsString;
import static org.hamcrest.Matchers.not;
import static org.hamcrest.Matchers.nullValue;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

/**
 * {@link GlobalExceptionHandler} 单元测试
 * <p>
 * 通过独立 MockMvc 验证业务异常、Bean Validation、参数绑定、上传超限、资源不存在与未预期异常
 * 均映射为统一响应信封与正确的 HTTP 状态码，并确认 5xx 响应不泄漏内部异常信息。
 */
class GlobalExceptionHandlerTest {

    private MockMvc mockMvc;

    /**
     * 构建仅包含测试控制器与全局异常处理器的 MockMvc 环境
     */
    @BeforeEach
    void setUp() {
        mockMvc = MockMvcBuilders.standaloneSetup(new TestController())
                .setControllerAdvice(new GlobalExceptionHandler())
                .build();
    }

    /**
     * 验证业务异常保留语义错误码、自定义消息与对应 HTTP 状态码
     */
    @Test
    void shouldMapBizExceptionToApiResponseWithSemanticCode() throws Exception {
        expectError(get("/test/biz"), 403, ErrorCode.BOOK_ACCESS_REVOKED.getCode(), "无权访问该账本");
    }

    /**
     * 验证业务异常未传自定义消息时回退错误码默认提示
     */
    @Test
    void shouldFallbackToDefaultMessageWhenBizExceptionMessageBlank() throws Exception {
        expectError(get("/test/biz-default"), 401, ErrorCode.UNAUTHORIZED.getCode(),
                ErrorCode.UNAUTHORIZED.getDefaultMessage());
    }

    /**
     * 验证请求体 Bean Validation 失败返回 400 与 VALIDATION_ERROR
     */
    @Test
    void shouldMapMethodArgumentNotValidExceptionToValidationError() throws Exception {
        ResultActions actions = mockMvc.perform(post("/test/body")
                .contentType(MediaType.APPLICATION_JSON)
                .content("{\"email\":\"not-an-email\",\"name\":\"\"}"));

        actions.andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.code").value(ErrorCode.VALIDATION_ERROR.getCode()))
                .andExpect(jsonPath("$.message").value(containsString("邮箱格式不正确")))
                .andExpect(jsonPath("$.message").value(containsString("名称不能为空")))
                .andExpect(jsonPath("$.data").value(nullValue()))
                .andExpect(jsonPath("$.timestamp").isNotEmpty());
    }

    /**
     * 验证约束校验异常返回 400 与 VALIDATION_ERROR
     */
    @Test
    void shouldMapConstraintViolationExceptionToValidationError() throws Exception {
        expectError(get("/test/constraint"), 400, ErrorCode.VALIDATION_ERROR.getCode(), "金额必须大于 0");
    }

    /**
     * 验证控制器方法参数校验异常返回 400 与 VALIDATION_ERROR
     */
    @Test
    void shouldMapHandlerMethodValidationExceptionToValidationError() throws Exception {
        expectError(get("/test/validated-param").param("page", "0"), 400,
                ErrorCode.VALIDATION_ERROR.getCode(), "");
    }

    /**
     * 验证请求体非法 JSON 返回 400 与 BAD_REQUEST
     */
    @Test
    void shouldMapHttpMessageNotReadableExceptionToBadRequest() throws Exception {
        mockMvc.perform(post("/test/readable")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{invalid-json"))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.code").value(ErrorCode.BAD_REQUEST.getCode()))
                .andExpect(jsonPath("$.message").value(containsString("请求体格式错误")))
                .andExpect(jsonPath("$.timestamp").isNotEmpty());
    }

    /**
     * 验证路径变量类型不匹配返回 400 与 BAD_REQUEST
     */
    @Test
    void shouldMapMethodArgumentTypeMismatchExceptionToBadRequest() throws Exception {
        expectError(get("/test/type/not-a-number"), 400, ErrorCode.BAD_REQUEST.getCode(), "id");
    }

    /**
     * 验证缺少必填查询参数返回 400 与 BAD_REQUEST
     */
    @Test
    void shouldMapMissingServletRequestParameterExceptionToBadRequest() throws Exception {
        expectError(get("/test/param"), 400, ErrorCode.BAD_REQUEST.getCode(), "name");
    }

    /**
     * 验证上传文件超限返回 413 与 MEDIA_SIZE_EXCEEDED
     */
    @Test
    void shouldMapMaxUploadSizeExceededExceptionToMediaSizeExceeded() throws Exception {
        expectError(get("/test/upload"), 413, ErrorCode.MEDIA_SIZE_EXCEEDED.getCode(), "文件大小超过限制");
    }

    /**
     * 验证未知资源返回 404 与 NOT_FOUND
     */
    @Test
    void shouldMapNoResourceFoundExceptionToNotFound() throws Exception {
        expectError(get("/test/notfound"), 404, ErrorCode.NOT_FOUND.getCode(), "不存在");
    }

    /**
     * 验证未预期系统异常返回 500 通用错误且不泄漏内部消息与堆栈
     */
    @Test
    void shouldMapUnexpectedExceptionToGenericInternalErrorWithoutLeakingDetails() throws Exception {
        String body = mockMvc.perform(get("/test/error"))
                .andExpect(status().isInternalServerError())
                .andExpect(jsonPath("$.code").value(ErrorCode.INTERNAL_ERROR.getCode()))
                .andExpect(jsonPath("$.message").value(ErrorCode.INTERNAL_ERROR.getDefaultMessage()))
                .andExpect(jsonPath("$.data").value(nullValue()))
                .andExpect(jsonPath("$.timestamp").isNotEmpty())
                .andReturn()
                .getResponse()
                .getContentAsString();

        org.junit.jupiter.api.Assertions.assertFalse(body.contains("secret"), "响应体不应泄漏内部异常消息");
        org.junit.jupiter.api.Assertions.assertFalse(body.contains("database"), "响应体不应泄漏内部实现细节");
        org.junit.jupiter.api.Assertions.assertFalse(body.contains("IllegalStateException"), "响应体不应泄漏异常类型");
    }

    /**
     * 断言请求返回指定 HTTP 状态码、错误码与消息片段
     *
     * @param requestBuilder 请求构造器
     * @param expectedStatus 期望 HTTP 状态码
     * @param expectedCode 期望响应信封错误码
     * @param expectedMessageFragment 期望消息片段，空串表示仅校验消息非空
     */
    private void expectError(org.springframework.test.web.servlet.RequestBuilder requestBuilder,
                             int expectedStatus, String expectedCode, String expectedMessageFragment) throws Exception {
        ResultActions actions = mockMvc.perform(requestBuilder)
                .andExpect(status().is(expectedStatus))
                .andExpect(jsonPath("$.code").value(expectedCode))
                .andExpect(jsonPath("$.data").value(nullValue()))
                .andExpect(jsonPath("$.timestamp").isNotEmpty());
        if (expectedMessageFragment == null || expectedMessageFragment.isEmpty()) {
            actions.andExpect(jsonPath("$.message").value(not(nullValue())));
        } else {
            actions.andExpect(jsonPath("$.message").value(containsString(expectedMessageFragment)));
        }
    }

    /**
     * 测试用请求体
     */
    static class TestRequest {

        @NotBlank(message = "邮箱不能为空")
        @Email(message = "邮箱格式不正确")
        private String email;

        @NotBlank(message = "名称不能为空")
        private String name;

        public String getEmail() {
            return email;
        }

        public void setEmail(String email) {
            this.email = email;
        }

        public String getName() {
            return name;
        }

        public void setName(String name) {
            this.name = name;
        }
    }

    /**
     * 测试用控制器，覆盖各类异常触发入口
     */
    @RestController
    static class TestController {

        @GetMapping("/test/biz")
        public ApiResponse<Void> biz() {
            throw new BizException(ErrorCode.BOOK_ACCESS_REVOKED, "无权访问该账本");
        }

        @GetMapping("/test/biz-default")
        public ApiResponse<Void> bizDefault() {
            throw new BizException(ErrorCode.UNAUTHORIZED, "   ");
        }

        @PostMapping("/test/body")
        public ApiResponse<Void> body(@jakarta.validation.Valid @RequestBody TestRequest request) {
            return ApiResponse.ok();
        }

        @GetMapping("/test/param")
        public ApiResponse<Void> param(@RequestParam String name) {
            return ApiResponse.ok();
        }

        @GetMapping("/test/type/{id}")
        public ApiResponse<Void> type(@PathVariable int id) {
            return ApiResponse.ok();
        }

        @PostMapping("/test/readable")
        public ApiResponse<Void> readable(@RequestBody TestRequest request) {
            return ApiResponse.ok();
        }

        @GetMapping("/test/constraint")
        public ApiResponse<Void> constraint() {
            throw new ConstraintViolationException("金额必须大于 0", Set.of());
        }

        @GetMapping("/test/validated-param")
        public ApiResponse<Void> validatedParam(@RequestParam @Min(value = 1, message = "页码必须大于 0") int page) {
            return ApiResponse.ok();
        }

        @GetMapping("/test/upload")
        public ApiResponse<Void> upload() {
            throw new MaxUploadSizeExceededException(1024L);
        }

        @GetMapping("/test/notfound")
        public ApiResponse<Void> notFound() throws NoResourceFoundException {
            throw new NoResourceFoundException(HttpMethod.GET, "/missing-resource", "资源不存在");
        }

        @GetMapping("/test/error")
        public ApiResponse<Void> error() {
            throw new IllegalStateException("database password=secret");
        }
    }
}
