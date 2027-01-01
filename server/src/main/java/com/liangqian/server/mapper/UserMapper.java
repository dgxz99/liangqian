package com.liangqian.server.mapper;

import com.liangqian.server.pojo.entity.User;
import com.liangqian.server.pojo.enums.UserGender;
import com.mybatisflex.core.BaseMapper;
import org.apache.ibatis.annotations.Mapper;
import org.apache.ibatis.annotations.Param;
import org.apache.ibatis.annotations.Select;
import org.apache.ibatis.annotations.Update;

import java.time.OffsetDateTime;
import java.util.UUID;

/**
 * 用户表 Mapper
 */
@Mapper
public interface UserMapper extends BaseMapper<User> {

    /**
     * 按邮箱查询活跃账号
     *
     * @param email 归一化后的小写邮箱
     * @return 活跃用户，不存在时返回 null
     */
    @Select("SELECT * FROM users WHERE email = #{email} AND status = 'active' LIMIT 1")
    User findActiveByEmail(@Param("email") String email);

    /**
     * 原子递增用户令牌版本号并返回递增后的版本号
     *
     * @param userId 用户 ID
     * @param updatedAt 更新时间（UTC）
     * @return 递增后的令牌版本号，账号不存在或非活跃时返回 null
     */
    @Select("UPDATE users SET token_version = token_version + 1, updated_at = #{updatedAt} WHERE id = #{userId} AND status = 'active' RETURNING token_version")
    Integer incrementTokenVersionReturning(@Param("userId") UUID userId, @Param("updatedAt") OffsetDateTime updatedAt);

    /**
     * 原子更新密码摘要并递增令牌版本号，返回递增后的版本号
     *
     * @param userId 用户 ID
     * @param passwordHash 新密码 BCrypt 摘要
     * @param updatedAt 更新时间（UTC）
     * @return 递增后的令牌版本号，账号不存在或非活跃时返回 null
     */
    @Select("UPDATE users SET password_hash = #{passwordHash}, token_version = token_version + 1, updated_at = #{updatedAt} WHERE id = #{userId} AND status = 'active' RETURNING token_version")
    Integer updatePasswordAndIncrementTokenVersionReturning(@Param("userId") UUID userId, @Param("passwordHash") String passwordHash, @Param("updatedAt") OffsetDateTime updatedAt);

    /**
     * 更新当前活跃用户资料并允许显式清空可空字段
     *
     * @param userId 用户 ID
     * @param nickname 清洗后的昵称
     * @param bio 清洗后的个人简介，可为 null
     * @param gender 性别枚举
     * @param avatarAssetId 头像媒体 ID，可为 null
     * @param updatedAt 更新时间（UTC）
     * @return 受影响的记录行数
     */
    @Update("UPDATE users SET nickname = #{nickname}, bio = #{bio,jdbcType=VARCHAR}, gender = #{gender}, avatar_asset_id = #{avatarAssetId,jdbcType=OTHER}, updated_at = #{updatedAt} WHERE id = #{userId} AND status = 'active'")
    int updateProfile(@Param("userId") UUID userId, @Param("nickname") String nickname, @Param("bio") String bio, @Param("gender") UserGender gender, @Param("avatarAssetId") UUID avatarAssetId, @Param("updatedAt") OffsetDateTime updatedAt);

    /**
     * 永久注销账号：置为 cancelled、脱敏昵称与邮箱占位、清空个人资料并递增令牌版本号
     *
     * @param userId 用户 ID
     * @param nickname 脱敏后的昵称（已注销用户#XXXX）
     * @param anonymizedEmail 脱敏占位邮箱
     * @param updatedAt 更新时间（UTC）
     * @return 受影响的记录行数
     */
    @Update("UPDATE users SET status = 'cancelled', nickname = #{nickname}, email = #{anonymizedEmail}, "
            + "password_hash = NULL, username = NULL, bio = NULL, avatar_asset_id = NULL, "
            + "token_version = token_version + 1, updated_at = #{updatedAt} WHERE id = #{userId} AND status = 'active'")
    int cancelAccount(@Param("userId") UUID userId, @Param("nickname") String nickname, @Param("anonymizedEmail") String anonymizedEmail, @Param("updatedAt") OffsetDateTime updatedAt);
}
