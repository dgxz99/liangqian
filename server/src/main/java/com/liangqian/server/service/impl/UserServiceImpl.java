package com.liangqian.server.service.impl;

import com.liangqian.server.exception.BizException;
import com.liangqian.server.mapper.AccountBookMemberMapper;
import com.liangqian.server.mapper.MediaAssetMapper;
import com.liangqian.server.mapper.UserMapper;
import com.liangqian.server.pojo.entity.MediaAsset;
import com.liangqian.server.pojo.entity.User;
import com.liangqian.server.pojo.enums.EmailCodePurpose;
import com.liangqian.server.pojo.enums.ErrorCode;
import com.liangqian.server.pojo.enums.UserGender;
import com.liangqian.server.pojo.enums.UserStatus;
import com.liangqian.server.pojo.req.ChangePasswordReq;
import com.liangqian.server.pojo.req.DeleteAccountReq;
import com.liangqian.server.pojo.req.UpdateProfileReq;
import com.liangqian.server.pojo.resp.AuthSessionResp;
import com.liangqian.server.pojo.resp.UserProfileResp;
import com.liangqian.server.service.AuthTokenService;
import com.liangqian.server.service.EmailCodeService;
import com.liangqian.server.service.TokenVersionCacheService;
import com.liangqian.server.service.UserService;
import com.liangqian.server.utils.AuthContextUtils;
import com.liangqian.server.utils.InputSanitizer;
import com.liangqian.server.utils.MaskUtils;
import lombok.extern.slf4j.Slf4j;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.transaction.support.TransactionSynchronization;
import org.springframework.transaction.support.TransactionSynchronizationManager;

import java.security.SecureRandom;
import java.time.Clock;
import java.time.OffsetDateTime;
import java.util.Locale;
import java.util.UUID;

/**
 * 当前用户资料、登录态改密与账号注销服务实现
 * <p>
 * 资料更新按 Unicode 码点硬上限清洗校验并校验头像资源归属；改密成功后原子递增令牌版本并立即驱逐鉴权热缓存；
 * 注销账号在单事务内完成共享账本所有者检查、验证码消费、昵称脱敏、邮箱占位与成员关系移出，
 * 事务提交后驱逐鉴权缓存确保旧令牌立即返回 401。
 */
@Slf4j
@Service
public class UserServiceImpl implements UserService {

    /**
     * 用户表 Mapper
     */
    private final UserMapper userMapper;

    /**
     * 媒体资源表 Mapper
     */
    private final MediaAssetMapper mediaAssetMapper;

    /**
     * 账本成员关系表 Mapper
     */
    private final AccountBookMemberMapper accountBookMemberMapper;

    /**
     * 邮箱验证码服务
     */
    private final EmailCodeService emailCodeService;

    /**
     * 无状态 JWT 认证令牌服务
     */
    private final AuthTokenService authTokenService;

    /**
     * 用户令牌版本热缓存服务
     */
    private final TokenVersionCacheService tokenVersionCacheService;

    /**
     * 密码编码器
     */
    private final PasswordEncoder passwordEncoder;

    /**
     * 统一时钟
     */
    private final Clock clock;

    /**
     * 安全随机数生成器，用于生成注销脱敏短码
     */
    private final SecureRandom secureRandom = new SecureRandom();

    /**
     * 构造用户服务
     *
     * @param userMapper 用户表 Mapper
     * @param mediaAssetMapper 媒体资源表 Mapper
     * @param accountBookMemberMapper 账本成员关系表 Mapper
     * @param emailCodeService 邮箱验证码服务
     * @param authTokenService 无状态 JWT 认证令牌服务
     * @param tokenVersionCacheService 用户令牌版本热缓存服务
     * @param passwordEncoder 密码编码器
     * @param clock 统一时钟
     */
    public UserServiceImpl(UserMapper userMapper, MediaAssetMapper mediaAssetMapper, AccountBookMemberMapper accountBookMemberMapper, EmailCodeService emailCodeService,
            AuthTokenService authTokenService, TokenVersionCacheService tokenVersionCacheService, PasswordEncoder passwordEncoder, Clock clock) {
        this.userMapper = userMapper;
        this.mediaAssetMapper = mediaAssetMapper;
        this.accountBookMemberMapper = accountBookMemberMapper;
        this.emailCodeService = emailCodeService;
        this.authTokenService = authTokenService;
        this.tokenVersionCacheService = tokenVersionCacheService;
        this.passwordEncoder = passwordEncoder;
        this.clock = clock;
    }

    /**
     * 获取当前登录用户资料
     *
     * @return 当前用户资料响应体
     */
    @Override
    public UserProfileResp getCurrentProfile() {
        UUID userId = AuthContextUtils.requireCurrentUserId();
        User user = requireActiveCurrentUser(userId);
        return buildUserProfileResp(user);
    }

    /**
     * 更新当前登录用户资料
     *
     * @param req 更新资料请求体
     * @return 更新后的最新用户资料响应体
     */
    @Override
    public UserProfileResp updateCurrentProfile(UpdateProfileReq req) {
        UUID userId = AuthContextUtils.requireCurrentUserId();
        requireActiveCurrentUser(userId);

        // 步骤 1：按 Unicode 码点硬上限清洗校验昵称与个人简介
        String nickname = InputSanitizer.sanitizeSingleLine(req.getNickname(), InputSanitizer.NICKNAME_MAX, true, "昵称");
        String bio = InputSanitizer.sanitizeMultiline(req.getBio(), InputSanitizer.BIO_MAX, false, "个人简介");
        UserGender gender = req.getGender();
        if (gender == null) {
            throw new BizException(ErrorCode.VALIDATION_ERROR, "性别不能为空");
        }

        // 步骤 2：引用头像时校验媒体资源存在、未软删且归属当前用户
        UUID avatarAssetId = req.getAvatarAssetId();
        if (avatarAssetId != null) {
            MediaAsset asset = mediaAssetMapper.findActiveById(avatarAssetId);
            if (asset == null || !userId.equals(asset.getOwnerUserId())) {
                log.warn("更新个人资料被拒：头像资源不存在或不属于当前用户，userId={}，avatarAssetId={}", userId, avatarAssetId);
                throw new BizException(ErrorCode.FORBIDDEN, "无权使用该头像资源");
            }
        }

        // 步骤 3：落库更新并回查返回最新资料
        OffsetDateTime now = OffsetDateTime.now(clock);
        int updatedRows = userMapper.updateProfile(userId, nickname, bio, gender, avatarAssetId, now);
        if (updatedRows != 1) {
            throw new BizException(ErrorCode.UNAUTHORIZED, "登录态已失效，请重新登录");
        }
        User latest = userMapper.selectOneById(userId);
        if (latest == null) {
            throw new BizException(ErrorCode.UNAUTHORIZED, "登录态已失效，请重新登录");
        }
        log.info("个人资料更新成功，userId={}", userId);
        return buildUserProfileResp(latest);
    }

    /**
     * 登录态修改密码：校验当前密码或邮箱验证码后更新密码、递增令牌版本并换发新令牌
     *
     * @param req 修改密码请求体
     * @return 认证会话响应
     */
    @Override
    public AuthSessionResp changePassword(ChangePasswordReq req) {
        UUID userId = AuthContextUtils.requireCurrentUserId();
        User user = requireActiveCurrentUser(userId);

        // 步骤 1：校验新密码强度与两次输入一致
        InputSanitizer.validatePassword(req.getNewPassword());
        if (!req.getNewPassword().equals(req.getConfirmPassword())) {
            throw new BizException(ErrorCode.VALIDATION_ERROR, "两次输入的新密码不一致");
        }

        // 步骤 2：按验证方式校验当前密码或当前用户邮箱的修改密码验证码
        if (Boolean.TRUE.equals(req.getByEmailCode())) {
            emailCodeService.verifyAndConsume(user.getEmail(), EmailCodePurpose.CHANGE_PASSWORD, req.getEmailCode());
        } else {
            String currentPassword = req.getCurrentPassword();
            if (currentPassword == null || currentPassword.isEmpty()) {
                throw new BizException(ErrorCode.VALIDATION_ERROR, "请输入当前密码");
            }
            if (user.getPasswordHash() == null || user.getPasswordHash().isBlank()) {
                log.warn("修改密码被拒：账号尚未设置密码，userId={}", userId);
                throw new BizException(ErrorCode.PASSWORD_NOT_SET, "当前账号尚未设置密码，请改用邮箱验证码设置");
            }
            if (!passwordEncoder.matches(currentPassword, user.getPasswordHash())) {
                log.warn("修改密码被拒：当前密码不正确，userId={}", userId);
                throw new BizException(ErrorCode.INVALID_CREDENTIALS, "当前密码不正确");
            }
        }

        // 步骤 3：原子更新密码摘要并递增令牌版本，随后立即驱逐鉴权热缓存
        String passwordHash = passwordEncoder.encode(req.getNewPassword());
        OffsetDateTime now = OffsetDateTime.now(clock);
        Integer newTokenVersion = userMapper.updatePasswordAndIncrementTokenVersionReturning(userId, passwordHash, now);
        if (newTokenVersion == null) {
            throw new BizException(ErrorCode.UNAUTHORIZED, "登录态已失效，请重新登录");
        }
        tokenVersionCacheService.evict(userId);
        user.setPasswordHash(passwordHash);
        user.setTokenVersion(newTokenVersion);
        user.setUpdatedAt(now);

        // 步骤 4：为当前端签发新版本令牌，旧版本令牌立即失效
        String token = authTokenService.issueToken(userId, newTokenVersion);
        log.info("登录态修改密码成功并换发新令牌，旧令牌已失效，userId={}，email={}", userId, MaskUtils.maskEmail(user.getEmail()));
        return AuthSessionResp.builder()
                .token(token)
                .userId(user.getId())
                .email(user.getEmail())
                .tokenVersion(newTokenVersion)
                .hasPassword(true)
                .nickname(user.getNickname())
                .bio(user.getBio())
                .gender(user.getGender())
                .avatarAssetId(user.getAvatarAssetId())
                .build();
    }

    /**
     * 永久注销当前账号：校验共享账本所有权与邮箱验证码后脱敏资料、移出成员关系并释放邮箱
     * <p>
     * 先在事务内检查共享账本所有者归属，不通过时直接拒绝且不消耗验证码；
     * 通过后再校验消费验证码、脱敏更新用户行并批量移出成员关系，事务提交后驱逐鉴权热缓存。
     *
     * @param req 注销账号请求体
     */
    @Override
    @Transactional
    public void deleteCurrentAccount(DeleteAccountReq req) {
        UUID userId = AuthContextUtils.requireCurrentUserId();
        User user = requireActiveCurrentUser(userId);

        // 步骤 1：先校验是否仍为存在其他活跃成员的未软删共享账本所有者，避免白消耗验证码
        if (accountBookMemberMapper.countOwnedSharedBooksWithOtherActiveMembers(userId) > 0) {
            log.warn("账号注销被拒：仍为存在其他活跃成员的共享账本所有者，userId={}，email={}", userId, MaskUtils.maskEmail(user.getEmail()));
            throw new BizException(ErrorCode.OWNER_TRANSFER_REQUIRED, "您仍是多人共享账本的所有者，请先转移所有权或移出其他成员后再注销");
        }

        // 步骤 2：校验并单次消费账号注销验证码
        emailCodeService.verifyAndConsume(user.getEmail(), EmailCodePurpose.DELETE_ACCOUNT, req.getCode());

        // 步骤 3：生成 4 位大写十六进制短码并脱敏更新用户行（保留历史 user_id 外键引用）
        byte[] shortCodeBytes = new byte[2];
        secureRandom.nextBytes(shortCodeBytes);
        String shortCode = String.format(Locale.ROOT, "%04X", ((shortCodeBytes[0] & 0xFF) << 8) | (shortCodeBytes[1] & 0xFF));
        String anonymizedNickname = "已注销用户#" + shortCode;
        String anonymizedEmail = "cancelled_" + userId + "@deleted.local";
        OffsetDateTime now = OffsetDateTime.now(clock);
        int updatedUsers = userMapper.cancelAccount(userId, anonymizedNickname, anonymizedEmail, now);
        if (updatedUsers != 1) {
            throw new BizException(ErrorCode.UNAUTHORIZED, "登录态已失效，请重新登录");
        }

        // 步骤 4：将该用户全部活跃成员记录批量置为 removed / user_cancelled，保留历史账单与成员记录
        int removedMemberships = accountBookMemberMapper.removeAllActiveMembershipsForUserCancellation(userId, now);

        // 步骤 5：事务提交后驱逐鉴权热缓存，确保旧令牌立即失效
        if (TransactionSynchronizationManager.isSynchronizationActive()) {
            TransactionSynchronizationManager.registerSynchronization(new TransactionSynchronization() {
                @Override
                public void afterCommit() {
                    tokenVersionCacheService.evict(userId);
                }
            });
        } else {
            tokenVersionCacheService.evict(userId);
        }
        log.info("账号永久注销成功：已完成昵称脱敏、成员关系移出与邮箱释放，userId={}，email={}，shortCode={}，removedMemberships={}", userId, MaskUtils.maskEmail(user.getEmail()), shortCode, removedMemberships);
    }

    /**
     * 获取并校验当前活跃用户
     *
     * @param userId 用户 ID
     * @return 活跃用户实体
     */
    private User requireActiveCurrentUser(UUID userId) {
        User user = userMapper.selectOneById(userId);
        if (user == null || user.getStatus() != UserStatus.ACTIVE) {
            throw new BizException(ErrorCode.UNAUTHORIZED, "登录态已失效，请重新登录");
        }
        return user;
    }

    /**
     * 将用户实体映射为用户资料响应体
     *
     * @param user 用户实体
     * @return 用户资料响应体
     */
    private UserProfileResp buildUserProfileResp(User user) {
        return UserProfileResp.builder()
                .userId(user.getId())
                .email(user.getEmail())
                .nickname(user.getNickname())
                .bio(user.getBio())
                .gender(user.getGender())
                .avatarAssetId(user.getAvatarAssetId())
                .tokenVersion(user.getTokenVersion())
                .hasPassword(user.getPasswordHash() != null && !user.getPasswordHash().isBlank())
                .createdAt(user.getCreatedAt())
                .updatedAt(user.getUpdatedAt())
                .build();
    }
}
