package com.liangqian.server.pojo.req;

import io.swagger.v3.oas.annotations.media.Schema;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import lombok.Data;

/**
 * 登录态修改密码请求体
 */
@Data
@Schema(description = "登录态修改密码请求体")
public class ChangePasswordReq {

    /**
     * 是否使用邮箱验证码验证
     */
    @NotNull(message = "验证方式不能为空")
    @Schema(description = "true 使用邮箱验证码验证；false 使用当前密码验证", example = "false")
    private Boolean byEmailCode;

    /**
     * 当前密码（byEmailCode 为 false 时必填）
     */
    @Schema(description = "当前密码，仅在 byEmailCode = false 时必填", example = "Passw0rd!")
    private String currentPassword;

    /**
     * 6 位纯数字邮箱验证码（byEmailCode 为 true 时必填）
     */
    @Schema(description = "修改密码场景 6 位纯数字邮箱验证码，仅在 byEmailCode = true 时必填", example = "123456")
    private String emailCode;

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
