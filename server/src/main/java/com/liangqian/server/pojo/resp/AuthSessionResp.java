package com.liangqian.server.pojo.resp;

import com.liangqian.server.pojo.enums.UserGender;
import io.swagger.v3.oas.annotations.media.Schema;
import lombok.AllArgsConstructor;
import lombok.Builder;
import lombok.Data;
import lombok.NoArgsConstructor;

import java.util.UUID;

/**
 * 认证会话响应体
 * <p>
 * 注册、登录、重置密码、修改密码与退出其他设备成功后返回，携带无状态 Bearer JWT 与当前用户会话元数据。
 */
@Data
@Builder
@NoArgsConstructor
@AllArgsConstructor
@Schema(description = "认证会话响应体")
public class AuthSessionResp {

    /**
     * 签名后的无状态 Bearer JWT
     */
    @Schema(description = "签名后的无状态 Bearer JWT，请求受保护接口时以 Authorization: Bearer <token> 携带")
    private String token;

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
}
