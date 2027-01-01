package com.liangqian.server.pojo.req;

import io.swagger.v3.oas.annotations.media.Schema;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Pattern;
import lombok.Data;

/**
 * 永久注销账号请求体
 */
@Data
@Schema(description = "永久注销账号请求体")
public class DeleteAccountReq {

    /**
     * 6 位纯数字邮箱验证码
     */
    @NotBlank(message = "邮箱验证码不能为空")
    @Pattern(regexp = "^\\d{6}$", message = "邮箱验证码需为 6 位纯数字")
    @Schema(description = "账号注销场景 6 位纯数字邮箱验证码", example = "123456")
    private String code;
}
