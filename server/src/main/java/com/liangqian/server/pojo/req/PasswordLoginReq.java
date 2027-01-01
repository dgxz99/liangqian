package com.liangqian.server.pojo.req;

import io.swagger.v3.oas.annotations.media.Schema;
import jakarta.validation.constraints.Email;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Size;
import lombok.Data;

/**
 * 邮箱密码登录请求体
 */
@Data
@Schema(description = "邮箱密码登录请求体")
public class PasswordLoginReq {

    /**
     * 邮箱地址
     */
    @NotBlank(message = "邮箱不能为空")
    @Email(message = "邮箱格式不正确")
    @Size(max = 254, message = "邮箱长度不能超过 254 个字符")
    @Schema(description = "邮箱地址", example = "user@example.com")
    private String email;

    /**
     * 登录密码
     */
    @NotBlank(message = "密码不能为空")
    @Schema(description = "登录密码（原样校验，不做 trim）", example = "Passw0rd!")
    private String password;
}
