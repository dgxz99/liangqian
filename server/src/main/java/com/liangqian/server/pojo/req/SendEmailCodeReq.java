package com.liangqian.server.pojo.req;

import com.liangqian.server.pojo.enums.EmailCodePurpose;
import io.swagger.v3.oas.annotations.media.Schema;
import jakarta.validation.constraints.Email;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;
import lombok.Data;

/**
 * 发送邮箱验证码请求体
 */
@Data
@Schema(description = "发送邮箱验证码请求体")
public class SendEmailCodeReq {

    /**
     * 邮箱地址
     */
    @NotBlank(message = "邮箱不能为空")
    @Email(message = "邮箱格式不正确")
    @Size(max = 254, message = "邮箱长度不能超过 254 个字符")
    @Schema(description = "邮箱地址（服务端去除首尾空白并转小写归一化）", example = "user@example.com")
    private String email;

    /**
     * 验证码使用场景
     */
    @NotNull(message = "验证码场景不能为空")
    @Schema(description = "验证码场景：register / login / reset_password / change_password / delete_account", example = "register")
    private EmailCodePurpose purpose;
}
