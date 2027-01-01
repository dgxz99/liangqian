package com.liangqian.server.service.impl;

import com.liangqian.server.exception.BizException;
import com.liangqian.server.mapper.UserMapper;
import com.liangqian.server.pojo.entity.User;
import com.liangqian.server.pojo.enums.EmailCodePurpose;
import com.liangqian.server.pojo.enums.ErrorCode;
import com.liangqian.server.pojo.enums.UserGender;
import com.liangqian.server.pojo.enums.UserStatus;
import com.liangqian.server.pojo.req.EmailCodeLoginReq;
import com.liangqian.server.pojo.req.PasswordLoginReq;
import com.liangqian.server.pojo.req.RegisterReq;
import com.liangqian.server.pojo.req.ResetPasswordReq;
import com.liangqian.server.pojo.req.SendEmailCodeReq;
import com.liangqian.server.pojo.resp.AuthSessionResp;
import com.liangqian.server.service.AuthService;
import com.liangqian.server.service.AuthTokenService;
import com.liangqian.server.service.EmailCodeService;
import com.liangqian.server.service.TokenVersionCacheService;
import com.liangqian.server.utils.AuthContextUtils;
import com.liangqian.server.utils.InputSanitizer;
import com.liangqian.server.utils.MaskUtils;
import com.liangqian.server.utils.UuidV7Utils;
import lombok.extern.slf4j.Slf4j;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.stereotype.Service;

import java.sql.SQLException;
import java.time.Clock;
import java.time.OffsetDateTime;
import java.util.UUID;

/**
 * 邮箱账号认证服务实现
 * <p>
 * 通过注入的 {@link PasswordEncoder}（BCrypt 实现）持久化与比对密码摘要，登录令牌采用携带 {@code token_version} 的无状态 JWT；
 * 重置密码与退出其他设备在数据库原子递增令牌版本后立即驱逐进程内鉴权热缓存，确保旧令牌毫秒级失效；
 * 日志仅输出脱敏邮箱与用户 ID，严禁打印明文密码与明文令牌。
 */
@Slf4j
@Service
public class AuthServiceImpl implements AuthService {

    /**
     * 默认昵称兜底值（邮箱 @ 前缀清洗截断后为空时使用）
     */
    private static final String DEFAULT_NICKNAME_FALLBACK = "两钱用户";

    /**
     * 用户表 Mapper
     */
    private final UserMapper userMapper;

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
     * 构造认证服务
     *
     * @param userMapper 用户表 Mapper
     * @param emailCodeService 邮箱验证码服务
     * @param authTokenService 无状态 JWT 认证令牌服务
     * @param tokenVersionCacheService 用户令牌版本热缓存服务
     * @param passwordEncoder 密码编码器
     * @param clock 统一时钟
     */
    public AuthServiceImpl(UserMapper userMapper, EmailCodeService emailCodeService, AuthTokenService authTokenService, TokenVersionCacheService tokenVersionCacheService, PasswordEncoder passwordEncoder, Clock clock) {
        this.userMapper = userMapper;
        this.emailCodeService = emailCodeService;
        this.authTokenService = authTokenService;
        this.tokenVersionCacheService = tokenVersionCacheService;
        this.passwordEncoder = passwordEncoder;
        this.clock = clock;
    }

    /**
     * 发送指定场景的 6 位数字邮箱验证码
     *
     * @param req 发送验证码请求体
     */
    @Override
    public void sendEmailCode(SendEmailCodeReq req) {
        emailCodeService.sendCode(req.getEmail(), req.getPurpose());
    }

    /**
     * 邮箱验证码注册并签发登录令牌
     *
     * @param req 注册请求体
     * @return 认证会话响应
     */
    @Override
    public AuthSessionResp register(RegisterReq req) {
        // 步骤 1：密码原样校验强度，归一化邮箱后校验并单次消费注册验证码
        InputSanitizer.validatePassword(req.getPassword());
        String email = InputSanitizer.normalizeAndValidateEmail(req.getEmail());
        emailCodeService.verifyAndConsume(email, EmailCodePurpose.REGISTER, req.getCode());

        // 步骤 2：检查活跃邮箱唯一性，提前拒绝重复注册
        if (userMapper.findActiveByEmail(email) != null) {
            log.warn("邮箱注册被拒：该邮箱已存在活跃账号，email={}", MaskUtils.maskEmail(email));
            throw new BizException(ErrorCode.EMAIL_ALREADY_REGISTERED, "该邮箱已注册");
        }

        // 步骤 3：生成 UUIDv7、默认昵称与 BCrypt 密码摘要并落库
        UUID userId = UuidV7Utils.nextId();
        OffsetDateTime now = OffsetDateTime.now(clock);
        String nickname = buildDefaultNickname(email);
        String passwordHash = passwordEncoder.encode(req.getPassword());
        User user = User.builder()
                .id(userId)
                .username(null)
                .email(email)
                .passwordHash(passwordHash)
                .nickname(nickname)
                .bio(null)
                .gender(UserGender.UNSPECIFIED)
                .avatarAssetId(null)
                .tokenVersion(1)
                .status(UserStatus.ACTIVE)
                .createdAt(now)
                .updatedAt(now)
                .build();
        try {
            userMapper.insert(user);
        } catch (RuntimeException ex) {
            if (isUniqueConstraintViolation(ex)) {
                log.warn("邮箱注册并发冲突：该邮箱已存在活跃账号，email={}", MaskUtils.maskEmail(email));
                throw new BizException(ErrorCode.EMAIL_ALREADY_REGISTERED, "该邮箱已注册");
            }
            throw ex;
        }

        // 步骤 4：签发当前令牌版本 JWT 并返回会话元数据
        String token = authTokenService.issueToken(user.getId(), user.getTokenVersion());
        log.info("邮箱注册成功并签发登录令牌，userId={}，email={}", user.getId(), MaskUtils.maskEmail(email));
        return buildAuthSessionResp(user, token);
    }

    /**
     * 邮箱验证码登录，未注册邮箱自动建号并签发登录令牌
     *
     * @param req 验证码登录请求体
     * @return 认证会话响应
     */
    @Override
    public AuthSessionResp loginWithEmailCode(EmailCodeLoginReq req) {
        // 步骤 1：归一化邮箱并校验消费登录场景验证码
        String email = InputSanitizer.normalizeAndValidateEmail(req.getEmail());
        emailCodeService.verifyAndConsume(email, EmailCodePurpose.LOGIN, req.getCode());

        // 步骤 2：已有活跃账号直接登录；无账号则自动建号（无密码态）
        User user = userMapper.findActiveByEmail(email);
        if (user == null) {
            user = createPasswordlessUser(email);
            log.info("验证码首次登录自动建号成功，userId={}，email={}", user.getId(), MaskUtils.maskEmail(email));
        }

        // 步骤 3：签发当前令牌版本 JWT 并返回会话元数据
        String token = authTokenService.issueToken(user.getId(), user.getTokenVersion());
        log.info("邮箱验证码登录成功并签发登录令牌，userId={}，email={}", user.getId(), MaskUtils.maskEmail(email));
        return buildAuthSessionResp(user, token);
    }

    /**
     * 邮箱密码登录并签发登录令牌
     *
     * @param req 密码登录请求体
     * @return 认证会话响应
     */
    @Override
    public AuthSessionResp loginWithPassword(PasswordLoginReq req) {
        // 步骤 1：归一化邮箱并原样校验密码规则（不静默 trim）
        String email = InputSanitizer.normalizeAndValidateEmail(req.getEmail());
        InputSanitizer.validatePassword(req.getPassword());

        // 步骤 2：查询活跃账号，统一对不存在账号返回凭证错误避免枚举
        User user = userMapper.findActiveByEmail(email);
        if (user == null) {
            log.warn("密码登录被拒：邮箱或密码错误，email={}", MaskUtils.maskEmail(email));
            throw new BizException(ErrorCode.INVALID_CREDENTIALS, "邮箱或密码错误");
        }

        // 步骤 3：未设置密码账号明确拒绝并提示改用验证码登录或重置密码
        if (user.getPasswordHash() == null || user.getPasswordHash().isBlank()) {
            log.warn("密码登录被拒：账号尚未设置密码，userId={}，email={}", user.getId(), MaskUtils.maskEmail(email));
            throw new BizException(ErrorCode.PASSWORD_NOT_SET, "账号尚未设置密码，请使用验证码登录或重置密码");
        }

        // 步骤 4：BCrypt 常量时间摘要比对，失败统一返回凭证错误
        if (!passwordEncoder.matches(req.getPassword(), user.getPasswordHash())) {
            log.warn("密码登录被拒：邮箱或密码错误，email={}", MaskUtils.maskEmail(email));
            throw new BizException(ErrorCode.INVALID_CREDENTIALS, "邮箱或密码错误");
        }

        // 步骤 5：签发当前令牌版本 JWT 并返回会话元数据
        String token = authTokenService.issueToken(user.getId(), user.getTokenVersion());
        log.info("邮箱密码登录成功并签发登录令牌，userId={}，email={}", user.getId(), MaskUtils.maskEmail(email));
        return buildAuthSessionResp(user, token);
    }

    /**
     * 忘记密码：校验邮箱验证码后重置密码、递增令牌版本并签发新令牌
     *
     * @param req 重置密码请求体
     * @return 认证会话响应
     */
    @Override
    public AuthSessionResp resetPassword(ResetPasswordReq req) {
        // 步骤 1：校验新密码强度与两次输入一致
        InputSanitizer.validatePassword(req.getNewPassword());
        if (!req.getNewPassword().equals(req.getConfirmPassword())) {
            throw new BizException(ErrorCode.VALIDATION_ERROR, "两次输入的新密码不一致");
        }

        // 步骤 2：归一化邮箱并校验消费重置密码验证码
        String email = InputSanitizer.normalizeAndValidateEmail(req.getEmail());
        emailCodeService.verifyAndConsume(email, EmailCodePurpose.RESET_PASSWORD, req.getCode());

        // 步骤 3：查询活跃账号，不存在时返回资源不存在错误
        User user = userMapper.findActiveByEmail(email);
        if (user == null) {
            log.warn("重置密码失败：活跃账号不存在，email={}", MaskUtils.maskEmail(email));
            throw new BizException(ErrorCode.NOT_FOUND, "账号不存在");
        }

        // 步骤 4：原子更新密码摘要并递增令牌版本，随后立即驱逐鉴权热缓存
        String passwordHash = passwordEncoder.encode(req.getNewPassword());
        OffsetDateTime now = OffsetDateTime.now(clock);
        Integer newTokenVersion = userMapper.updatePasswordAndIncrementTokenVersionReturning(user.getId(), passwordHash, now);
        if (newTokenVersion == null) {
            log.warn("重置密码失败：账号状态已变更，userId={}", user.getId());
            throw new BizException(ErrorCode.NOT_FOUND, "账号不存在");
        }
        tokenVersionCacheService.evict(user.getId());
        user.setPasswordHash(passwordHash);
        user.setTokenVersion(newTokenVersion);
        user.setUpdatedAt(now);

        // 步骤 5：为当前端签发新版本令牌，旧版本令牌立即失效
        String token = authTokenService.issueToken(user.getId(), newTokenVersion);
        log.info("邮箱验证码重置密码成功并换发新令牌，旧令牌已失效，userId={}，email={}", user.getId(), MaskUtils.maskEmail(email));
        return buildAuthSessionResp(user, token);
    }

    /**
     * 退出当前端登录态（无状态 JWT 由客户端丢弃，不递增令牌版本）
     */
    @Override
    public void logoutCurrent() {
        UUID userId = AuthContextUtils.requireCurrentUserId();
        User user = userMapper.selectOneById(userId);
        log.info("用户退出当前端（无状态 JWT 由客户端丢弃，不递增令牌版本），userId={}，email={}", userId, MaskUtils.maskEmail(user == null ? null : user.getEmail()));
    }

    /**
     * 退出其他设备：递增令牌版本使旧令牌全部失效，并为当前端换发新令牌
     *
     * @return 认证会话响应
     */
    @Override
    public AuthSessionResp logoutOtherDevices() {
        UUID userId = AuthContextUtils.requireCurrentUserId();
        User user = userMapper.selectOneById(userId);
        if (user == null || user.getStatus() != UserStatus.ACTIVE) {
            throw new BizException(ErrorCode.UNAUTHORIZED, "登录态已失效，请重新登录");
        }

        // 步骤 1：数据库原子递增令牌版本，使其他设备旧令牌全部失效
        OffsetDateTime now = OffsetDateTime.now(clock);
        Integer newTokenVersion = userMapper.incrementTokenVersionReturning(userId, now);
        if (newTokenVersion == null) {
            throw new BizException(ErrorCode.UNAUTHORIZED, "登录态已失效，请重新登录");
        }
        tokenVersionCacheService.evict(userId);
        user.setTokenVersion(newTokenVersion);
        user.setUpdatedAt(now);

        // 步骤 2：为当前端换发新版本令牌
        String token = authTokenService.issueToken(userId, newTokenVersion);
        log.info("用户已退出其他设备并换发新令牌，userId={}，email={}，newTokenVersion={}", userId, MaskUtils.maskEmail(user.getEmail()), newTokenVersion);
        return buildAuthSessionResp(user, token);
    }

    /**
     * 为验证码首次登录自动创建无密码态活跃账号
     * <p>
     * 并发场景下若触发活跃邮箱唯一索引冲突，重新查询已创建账号并复用，避免重复建号失败。
     *
     * @param email 归一化邮箱
     * @return 新建或并发已创建的活跃用户
     */
    private User createPasswordlessUser(String email) {
        UUID userId = UuidV7Utils.nextId();
        OffsetDateTime now = OffsetDateTime.now(clock);
        User newUser = User.builder()
                .id(userId)
                .username(null)
                .email(email)
                .passwordHash(null)
                .nickname(buildDefaultNickname(email))
                .bio(null)
                .gender(UserGender.UNSPECIFIED)
                .avatarAssetId(null)
                .tokenVersion(1)
                .status(UserStatus.ACTIVE)
                .createdAt(now)
                .updatedAt(now)
                .build();
        try {
            userMapper.insert(newUser);
            return newUser;
        } catch (RuntimeException ex) {
            if (!isUniqueConstraintViolation(ex)) {
                throw ex;
            }
            User existing = userMapper.findActiveByEmail(email);
            if (existing != null) {
                return existing;
            }
            log.warn("验证码首次登录建号发生并发冲突且未找到活跃账号，email={}", MaskUtils.maskEmail(email));
            throw new BizException(ErrorCode.EMAIL_ALREADY_REGISTERED, "该邮箱已注册");
        }
    }

    /**
     * 从邮箱 @ 前缀生成默认昵称，清洗后按 64 码点安全截断，空则回退默认昵称
     *
     * @param email 归一化邮箱
     * @return 默认昵称
     */
    private String buildDefaultNickname(String email) {
        String localPart = email.substring(0, email.indexOf('@'));
        String sanitized = InputSanitizer.sanitizeSingleLine(localPart, InputSanitizer.EMAIL_MAX, false, "昵称");
        String clamped = InputSanitizer.clampCodePoints(sanitized, InputSanitizer.NICKNAME_MAX);
        if (clamped.isBlank()) {
            return DEFAULT_NICKNAME_FALLBACK;
        }
        return clamped;
    }

    /**
     * 构造认证会话响应体
     *
     * @param user 用户实体
     * @param token 已签发的无状态 JWT
     * @return 认证会话响应
     */
    private AuthSessionResp buildAuthSessionResp(User user, String token) {
        return AuthSessionResp.builder()
                .token(token)
                .userId(user.getId())
                .email(user.getEmail())
                .tokenVersion(user.getTokenVersion())
                .hasPassword(user.getPasswordHash() != null && !user.getPasswordHash().isBlank())
                .nickname(user.getNickname())
                .bio(user.getBio())
                .gender(user.getGender())
                .avatarAssetId(user.getAvatarAssetId())
                .build();
    }

    /**
     * 判断异常链中是否包含 PostgreSQL 唯一约束冲突（SQLState 23505）
     *
     * @param ex 捕获到的运行时异常
     * @return 属于唯一约束冲突时返回 true
     */
    private static boolean isUniqueConstraintViolation(Throwable ex) {
        Throwable current = ex;
        while (current != null) {
            if (current instanceof SQLException sqlException && "23505".equals(sqlException.getSQLState())) {
                return true;
            }
            current = current.getCause();
        }
        return false;
    }
}
