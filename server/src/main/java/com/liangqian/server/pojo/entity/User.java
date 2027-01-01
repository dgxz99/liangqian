package com.liangqian.server.pojo.entity;

import com.liangqian.server.pojo.enums.UserGender;
import com.liangqian.server.pojo.enums.UserStatus;
import com.mybatisflex.annotation.Id;
import com.mybatisflex.annotation.KeyType;
import com.mybatisflex.annotation.Table;
import lombok.AllArgsConstructor;
import lombok.Builder;
import lombok.Data;
import lombok.NoArgsConstructor;

import java.time.OffsetDateTime;
import java.util.UUID;

/**
 * 用户表实体（对应表 {@code users}）
 * <p>
 * 纯邮箱认证基线：{@code email} 非空且仅活跃账号占用唯一索引，{@code username} 与 {@code password_hash} 允许为空。
 */
@Data
@Builder
@NoArgsConstructor
@AllArgsConstructor
@Table("users")
public class User {

    /**
     * 用户全局 ID（UUIDv7，主键）
     */
    @Id(keyType = KeyType.None)
    private UUID id;

    /**
     * 可选登录用户名（纯邮箱注册流程下可为空）
     */
    private String username;

    /**
     * 绑定邮箱（小写归一化存储，最大 254 码点）
     */
    private String email;

    /**
     * BCrypt 密码摘要（仅验证码首次登录建号时可为空）
     */
    private String passwordHash;

    /**
     * 展示昵称（注销时脱敏为 已注销用户#XXXX）
     */
    private String nickname;

    /**
     * 个人简介 / 签名
     */
    private String bio;

    /**
     * 性别：unspecified / male / female
     */
    private UserGender gender;

    /**
     * 头像媒体 ID（外键指向 media_assets.id）
     */
    private UUID avatarAssetId;

    /**
     * 令牌版本号，签入 JWT 用于无状态失效控制
     */
    private Integer tokenVersion;

    /**
     * 账号状态：active / cancelled
     */
    private UserStatus status;

    /**
     * 创建时间（UTC）
     */
    private OffsetDateTime createdAt;

    /**
     * 最后更新时间（UTC）
     */
    private OffsetDateTime updatedAt;
}
