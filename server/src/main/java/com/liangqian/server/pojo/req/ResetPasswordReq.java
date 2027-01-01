package com.liangqian.server.pojo.req;

import io.swagger.v3.oas.annotations.media.Schema;
import jakarta.validation.constraints.Email;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Pattern;
import jakarta.validation.constraints.Size;
import lombok.Data;

/**
 * 忘记密码重置请求体
 */
@Data
@Schema(description = "忘记密码重置请求体")
public class ResetPasswordReq {

    /**
     * 邮箱地址
     */
    @NotBlank(message = "邮箱不能为空")
    @Email(message = "邮箱格式不正确")
    @Size(max = 254, message = "邮箱长度不能超过 254 个字符")
    @Schema(description = "邮箱地址", example = "user@example.com")
    private String email;

    /**
     * 6 位纯数字邮箱验证码
     */
    @NotBlank(message = "邮箱验证码不能为空")
    @Pattern(regexp = "^\\d{6}$", message = "邮箱验证码需为 6 位纯数字")
    @Schema(description = "重置密码场景 6 位纯数字邮箱验证码", example = "123456")
    private String code;

    /**
     * 新密码
     */
    @NotBlank(message = "新密码不能为空")
    @Schema(description = "新密码：8~32 位可见 ASCII 字符（不含空格），同时包含字母与数字", example = "NewPassw0rd!")
    private String newPassword;

    /**
     * 确认新密码
     */
    @NotBlank(message = "确认密码不能为空")
    @Schema(description = "确认新密码，必须与 newPassword 一致", example = "NewPassw0rd!")
    private String confirmPassword;
}
