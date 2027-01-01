package com.liangqian.server.pojo.resp;

import com.liangqian.server.pojo.enums.UserGender;
import io.swagger.v3.oas.annotations.media.Schema;
import lombok.AllArgsConstructor;
import lombok.Builder;
import lombok.Data;
import lombok.NoArgsConstructor;

import java.time.OffsetDateTime;
import java.util.UUID;

/**
 * 当前用户资料响应体
 */
@Data
@Builder
@NoArgsConstructor
@AllArgsConstructor
@Schema(description = "当前用户资料响应体")
public class UserProfileResp {

    /**
     * 用户全局 ID（UUIDv7）
     */
    @Schema(description = "用户全局 ID（UUIDv7）", example = "0190f5d2-7b3a-7c4e-9f10-123456789abc")
    private UUID userId;

    /**
     * 归一化后的小写邮箱
     */
    @Schema(description = "归一化后的小写邮箱", example = "user@example.com")
    private String email;

    /**
     * 展示昵称
     */
    @Schema(description = "展示昵称", example = "两钱用户")
    private String nickname;

    /**
     * 个人简介
     */
    @Schema(description = "个人简介")
    private String bio;

    /**
     * 性别
     */
    @Schema(description = "性别：unspecified / male / female", example = "unspecified")
    private UserGender gender;

    /**
     * 头像媒体资源 ID
     */
    @Schema(description = "头像媒体资源 ID")
    private UUID avatarAssetId;

    /**
     * 当前生效的令牌版本号
     */
    @Schema(description = "当前生效的令牌版本号", example = "1")
    private int tokenVersion;

    /**
     * 是否已设置密码
     */
    @Schema(description = "是否已设置登录密码", example = "true")
    private boolean hasPassword;

    /**
     * 创建时间（UTC）
     */
    @Schema(description = "创建时间（UTC）", example = "2026-01-01T00:00:00Z")
    private OffsetDateTime createdAt;

    /**
     * 最后更新时间（UTC）
     */
    @Schema(description = "最后更新时间（UTC）", example = "2026-01-01T00:00:00Z")
    private OffsetDateTime updatedAt;
}
