package com.liangqian.server.pojo.req;

import com.liangqian.server.pojo.enums.UserGender;
import io.swagger.v3.oas.annotations.media.Schema;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import lombok.Data;

import java.util.UUID;

/**
 * 更新当前用户资料请求体
 */
@Data
@Schema(description = "更新当前用户资料请求体")
public class UpdateProfileReq {

    /**
     * 展示昵称
     */
    @NotBlank(message = "昵称不能为空")
    @Schema(description = "昵称：单行文本，清洗后最多 64 个 Unicode 码点", example = "两钱用户")
    private String nickname;

    /**
     * 个人简介
     */
    @Schema(description = "个人简介：多行文本，清洗后最多 200 个 Unicode 码点，可为空", example = "两钱烟火，三餐四季。")
    private String bio;

    /**
     * 性别
     */
    @NotNull(message = "性别不能为空")
    @Schema(description = "性别：unspecified / male / female（兼容枚举名大小写）", example = "unspecified")
    private UserGender gender;

    /**
     * 头像媒体资源 ID
     */
    @Schema(description = "头像媒体资源 ID，必须为当前用户上传且未软删的媒体资源；为空时清空头像", example = "0190f5d2-7b3a-7c4e-9f10-123456789abc")
    private UUID avatarAssetId;
}
