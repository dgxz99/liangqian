package com.liangqian.server.api;

import com.jayway.jsonpath.JsonPath;
import com.liangqian.server.pojo.enums.EmailCodePurpose;
import com.liangqian.server.service.TokenVersionCacheService;
import com.liangqian.server.service.impl.StubEmailSender;
import com.liangqian.server.utils.AuthContextUtils;
import com.liangqian.server.utils.UuidV7Utils;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.test.context.TestConfiguration;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Import;
import org.springframework.context.annotation.Primary;
import org.springframework.http.HttpHeaders;
import org.springframework.http.MediaType;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.MvcResult;
import org.springframework.test.web.servlet.setup.MockMvcBuilders;
import org.springframework.web.context.WebApplicationContext;

import javax.sql.DataSource;
import java.nio.charset.StandardCharsets;
import java.sql.Connection;
import java.sql.PreparedStatement;
import java.sql.ResultSet;
import java.sql.SQLException;
import java.sql.Statement;
import java.sql.Timestamp;
import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.time.OffsetDateTime;
import java.time.ZoneId;
import java.time.ZoneOffset;
import java.util.Locale;
import java.util.UUID;
import java.util.concurrent.atomic.AtomicReference;

import static org.hamcrest.Matchers.nullValue;
import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertNotEquals;
import static org.junit.jupiter.api.Assertions.assertNotNull;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

/**
 * 认证、用户资料与账号注销 PG17 全链路集成测试
 * <p>
 * 使用真实 PostgreSQL 17 测试库与 MockMvc 覆盖邮箱注册、重复注册拒绝、密码登录、
 * 验证码首次登录自动建号、未设密账号拒绝密码登录、原密码与邮箱验证码两条改密分支、
 * 忘记密码重置、退出其他设备、个人资料 Unicode 码点边界与头像归属校验、
 * 共享账本 owner 注销拦截与注销脱敏释放邮箱重注册全流程。
 */
@SpringBootTest
@ActiveProfiles("test")
@Import(AuthAndUserIntegrationTest.TestClockConfig.class)
class AuthAndUserIntegrationTest {

    @Autowired
    private WebApplicationContext webApplicationContext;

    @Autowired
    private DataSource dataSource;

    @Autowired
    private StubEmailSender stubEmailSender;

    @Autowired
    private TokenVersionCacheService tokenVersionCacheService;

    @Autowired
    private MutableClock mutableClock;

    private MockMvc mockMvc;

    /**
     * 构建包含完整拦截器与全局异常处理器的 MockMvc 环境
     */
    @BeforeEach
    void setUp() {
        mockMvc = MockMvcBuilders.webAppContextSetup(webApplicationContext).build();
    }

    /**
     * 清理验证码、鉴权缓存、线程上下文与全部测试数据
     */
    @AfterEach
    void cleanUp() throws SQLException {
        stubEmailSender.clear();
        tokenVersionCacheService.evictAll();
        AuthContextUtils.clear();
        try (Connection connection = dataSource.getConnection(); Statement statement = connection.createStatement()) {
            connection.setAutoCommit(true);
            statement.executeUpdate("""
                    TRUNCATE TABLE bill_attachments, bills, budgets, categories, payment_methods, import_batches,
                    account_book_events, account_book_event_cursor, account_book_invites, account_book_members,
                    account_books, media_assets, users, sync_client_operations CASCADE
                    """);
        }
    }

    /**
     * 覆盖邮箱注册、重复注册拒绝与密码登录成功及错误密码拒绝
     */
    @Test
    void shouldRegisterRejectDuplicateAndLoginWithPassword() throws Exception {
        String rawEmail = "Register-User@Example.com";
        String normalizedEmail = rawEmail.toLowerCase(Locale.ROOT);
        String code = sendCodeAndFetch(rawEmail, EmailCodePurpose.REGISTER, "REGISTER");
        String registerBody = """
                {"email": %s, "code": %s, "password": %s}
                """.formatted(jsonQuote(rawEmail), jsonQuote(code), jsonQuote("Passw0rd!"));
        MvcResult registerResult = mockMvc.perform(post("/api/v1/auth/users")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(registerBody.getBytes(StandardCharsets.UTF_8)))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.code").value("OK"))
                .andExpect(jsonPath("$.data.token").isNotEmpty())
                .andExpect(jsonPath("$.data.email").value(normalizedEmail))
                .andExpect(jsonPath("$.data.tokenVersion").value(1))
                .andExpect(jsonPath("$.data.hasPassword").value(true))
                .andExpect(jsonPath("$.data.nickname").value("register-user"))
                .andExpect(jsonPath("$.data.gender").value("unspecified"))
                .andReturn();
        String registerResponse = registerResult.getResponse().getContentAsString(StandardCharsets.UTF_8);
        String userId = JsonPath.read(registerResponse, "$.data.userId");
        assertTrue(UuidV7Utils.isValidUuidV7(UUID.fromString(userId)), "注册生成的用户 ID 应为合法 UUIDv7");

        String duplicateCode = sendCodeAndFetch(rawEmail, EmailCodePurpose.REGISTER, "register");
        String duplicateBody = """
                {"email": %s, "code": %s, "password": %s}
                """.formatted(jsonQuote(normalizedEmail), jsonQuote(duplicateCode), jsonQuote("Passw0rd!"));
        mockMvc.perform(post("/api/v1/auth/users")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(duplicateBody.getBytes(StandardCharsets.UTF_8)))
                .andExpect(status().isConflict())
                .andExpect(jsonPath("$.code").value("EMAIL_ALREADY_REGISTERED"))
                .andExpect(jsonPath("$.data").value(nullValue()));

        String loginBody = """
                {"email": %s, "password": %s}
                """.formatted(jsonQuote(rawEmail.toUpperCase(Locale.ROOT)), jsonQuote("Passw0rd!"));
        mockMvc.perform(post("/api/v1/auth/sessions/password")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(loginBody.getBytes(StandardCharsets.UTF_8)))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.code").value("OK"))
                .andExpect(jsonPath("$.data.token").isNotEmpty())
                .andExpect(jsonPath("$.data.userId").value(userId))
                .andExpect(jsonPath("$.data.email").value(normalizedEmail))
                .andExpect(jsonPath("$.data.hasPassword").value(true));

        String wrongPasswordBody = """
                {"email": %s, "password": %s}
                """.formatted(jsonQuote(normalizedEmail), jsonQuote("WrongPass1"));
        mockMvc.perform(post("/api/v1/auth/sessions/password")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(wrongPasswordBody.getBytes(StandardCharsets.UTF_8)))
                .andExpect(status().isUnauthorized())
                .andExpect(jsonPath("$.code").value("INVALID_CREDENTIALS"));
    }

    /**
     * 覆盖验证码首次登录自动建号、无密码态与未设密账号密码登录及原密码改密被拒
     */
    @Test
    void shouldAutoCreatePasswordlessAccountOnEmailCodeLogin() throws Exception {
        String email = "code-login@example.com";
        String code = sendCodeAndFetch(email, EmailCodePurpose.LOGIN, "LOGIN");
        String loginBody = """
                {"email": %s, "code": %s}
                """.formatted(jsonQuote(email), jsonQuote(code));
        MvcResult loginResult = mockMvc.perform(post("/api/v1/auth/sessions/email-code")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(loginBody.getBytes(StandardCharsets.UTF_8)))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.code").value("OK"))
                .andExpect(jsonPath("$.data.token").isNotEmpty())
                .andExpect(jsonPath("$.data.email").value(email))
                .andExpect(jsonPath("$.data.tokenVersion").value(1))
                .andExpect(jsonPath("$.data.hasPassword").value(false))
                .andExpect(jsonPath("$.data.nickname").value("code-login"))
                .andExpect(jsonPath("$.data.gender").value("unspecified"))
                .andExpect(jsonPath("$.data.avatarAssetId").value(nullValue()))
                .andReturn();
        String loginResponse = loginResult.getResponse().getContentAsString(StandardCharsets.UTF_8);
        String token = JsonPath.read(loginResponse, "$.data.token");
        String userId = JsonPath.read(loginResponse, "$.data.userId");
        assertTrue(UuidV7Utils.isValidUuidV7(UUID.fromString(userId)), "验证码首次登录自动建号应使用 UUIDv7");

        String passwordLoginBody = """
                {"email": %s, "password": %s}
                """.formatted(jsonQuote(email), jsonQuote("Passw0rd!"));
        mockMvc.perform(post("/api/v1/auth/sessions/password")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(passwordLoginBody.getBytes(StandardCharsets.UTF_8)))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.code").value("PASSWORD_NOT_SET"));

        String changePasswordBody = """
                {"byEmailCode": false, "currentPassword": %s, "newPassword": %s, "confirmPassword": %s}
                """.formatted(jsonQuote("Passw0rd!"), jsonQuote("NewPassw0rd!"), jsonQuote("NewPassw0rd!"));
        mockMvc.perform(put("/api/v1/users/me/password")
                        .header(HttpHeaders.AUTHORIZATION, bearer(token))
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(changePasswordBody.getBytes(StandardCharsets.UTF_8)))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.code").value("PASSWORD_NOT_SET"));
    }

    /**
     * 覆盖登录态通过原密码与邮箱验证码两条分支修改密码并立即失效旧令牌
     */
    @Test
    void shouldChangePasswordByCurrentPasswordAndEmailCodeWithTokenInvalidation() throws Exception {
        String email = "change-password@example.com";
        String password1 = "Passw0rd!";
        RegisteredAccount account = registerAccount(email, password1);

        mockMvc.perform(get("/api/v1/users/me").header(HttpHeaders.AUTHORIZATION, bearer(account.token())))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.data.userId").value(account.userId()));

        String password2 = "NewPassw0rd!";
        String changeByPasswordBody = """
                {"byEmailCode": false, "currentPassword": %s, "newPassword": %s, "confirmPassword": %s}
                """.formatted(jsonQuote(password1), jsonQuote(password2), jsonQuote(password2));
        MvcResult changeByPasswordResult = mockMvc.perform(put("/api/v1/users/me/password")
                        .header(HttpHeaders.AUTHORIZATION, bearer(account.token()))
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(changeByPasswordBody.getBytes(StandardCharsets.UTF_8)))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.code").value("OK"))
                .andExpect(jsonPath("$.data.token").isNotEmpty())
                .andExpect(jsonPath("$.data.tokenVersion").value(2))
                .andExpect(jsonPath("$.data.hasPassword").value(true))
                .andReturn();
        String token2 = JsonPath.read(changeByPasswordResult.getResponse().getContentAsString(StandardCharsets.UTF_8), "$.data.token");

        mockMvc.perform(get("/api/v1/users/me").header(HttpHeaders.AUTHORIZATION, bearer(account.token())))
                .andExpect(status().isUnauthorized())
                .andExpect(jsonPath("$.code").value("TOKEN_INVALID"));
        mockMvc.perform(get("/api/v1/users/me").header(HttpHeaders.AUTHORIZATION, bearer(token2)))
                .andExpect(status().isOk());

        String changeEmailCode = sendCodeAndFetch(email, EmailCodePurpose.CHANGE_PASSWORD, "change_password");
        String password3 = "FinalPassw0rd!";
        String changeByCodeBody = """
                {"byEmailCode": true, "emailCode": %s, "newPassword": %s, "confirmPassword": %s}
                """.formatted(jsonQuote(changeEmailCode), jsonQuote(password3), jsonQuote(password3));
        MvcResult changeByCodeResult = mockMvc.perform(put("/api/v1/users/me/password")
                        .header(HttpHeaders.AUTHORIZATION, bearer(token2))
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(changeByCodeBody.getBytes(StandardCharsets.UTF_8)))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.data.tokenVersion").value(3))
                .andExpect(jsonPath("$.data.hasPassword").value(true))
                .andReturn();
        String token3 = JsonPath.read(changeByCodeResult.getResponse().getContentAsString(StandardCharsets.UTF_8), "$.data.token");

        mockMvc.perform(get("/api/v1/users/me").header(HttpHeaders.AUTHORIZATION, bearer(token2)))
                .andExpect(status().isUnauthorized())
                .andExpect(jsonPath("$.code").value("TOKEN_INVALID"));
        mockMvc.perform(get("/api/v1/users/me").header(HttpHeaders.AUTHORIZATION, bearer(token3)))
                .andExpect(status().isOk());

        String loginNewPasswordBody = """
                {"email": %s, "password": %s}
                """.formatted(jsonQuote(email), jsonQuote(password3));
        mockMvc.perform(post("/api/v1/auth/sessions/password")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(loginNewPasswordBody.getBytes(StandardCharsets.UTF_8)))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.data.tokenVersion").value(3));

        String loginOldPasswordBody = """
                {"email": %s, "password": %s}
                """.formatted(jsonQuote(email), jsonQuote(password2));
        mockMvc.perform(post("/api/v1/auth/sessions/password")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(loginOldPasswordBody.getBytes(StandardCharsets.UTF_8)))
                .andExpect(status().isUnauthorized())
                .andExpect(jsonPath("$.code").value("INVALID_CREDENTIALS"));
    }

    /**
     * 覆盖忘记密码通过邮箱验证码重置密码、旧令牌立即失效与新密码登录成功
     */
    @Test
    void shouldResetPasswordByEmailCodeAndInvalidateOldToken() throws Exception {
        String email = "reset-password@example.com";
        String oldPassword = "Passw0rd!";
        RegisteredAccount account = registerAccount(email, oldPassword);

        String resetCode = sendCodeAndFetch(email, EmailCodePurpose.RESET_PASSWORD, "reset_password");
        String newPassword = "ResetPassw0rd!";
        String resetBody = """
                {"email": %s, "code": %s, "newPassword": %s, "confirmPassword": %s}
                """.formatted(jsonQuote(email), jsonQuote(resetCode), jsonQuote(newPassword), jsonQuote(newPassword));
        MvcResult resetResult = mockMvc.perform(put("/api/v1/auth/password")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(resetBody.getBytes(StandardCharsets.UTF_8)))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.code").value("OK"))
                .andExpect(jsonPath("$.data.token").isNotEmpty())
                .andExpect(jsonPath("$.data.userId").value(account.userId()))
                .andExpect(jsonPath("$.data.tokenVersion").value(2))
                .andExpect(jsonPath("$.data.hasPassword").value(true))
                .andReturn();
        String newToken = JsonPath.read(resetResult.getResponse().getContentAsString(StandardCharsets.UTF_8), "$.data.token");

        mockMvc.perform(get("/api/v1/users/me").header(HttpHeaders.AUTHORIZATION, bearer(account.token())))
                .andExpect(status().isUnauthorized())
                .andExpect(jsonPath("$.code").value("TOKEN_INVALID"));
        mockMvc.perform(get("/api/v1/users/me").header(HttpHeaders.AUTHORIZATION, bearer(newToken)))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.data.email").value(email));

        String loginNewPasswordBody = """
                {"email": %s, "password": %s}
                """.formatted(jsonQuote(email), jsonQuote(newPassword));
        mockMvc.perform(post("/api/v1/auth/sessions/password")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(loginNewPasswordBody.getBytes(StandardCharsets.UTF_8)))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.data.userId").value(account.userId()))
                .andExpect(jsonPath("$.data.tokenVersion").value(2));

        String loginOldPasswordBody = """
                {"email": %s, "password": %s}
                """.formatted(jsonQuote(email), jsonQuote(oldPassword));
        mockMvc.perform(post("/api/v1/auth/sessions/password")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(loginOldPasswordBody.getBytes(StandardCharsets.UTF_8)))
                .andExpect(status().isUnauthorized())
                .andExpect(jsonPath("$.code").value("INVALID_CREDENTIALS"));
    }

    /**
     * 覆盖退出其他设备递增令牌版本、旧令牌立即失效与新令牌正常访问及退出当前端接口
     */
    @Test
    void shouldLogoutOtherDevicesAndInvalidateOldToken() throws Exception {
        String email = "logout-others@example.com";
        RegisteredAccount account = registerAccount(email, "Passw0rd!");

        MvcResult logoutOthersResult = mockMvc.perform(delete("/api/v1/auth/sessions/others")
                        .header(HttpHeaders.AUTHORIZATION, bearer(account.token())))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.code").value("OK"))
                .andExpect(jsonPath("$.data.token").isNotEmpty())
                .andExpect(jsonPath("$.data.tokenVersion").value(2))
                .andReturn();
        String newToken = JsonPath.read(logoutOthersResult.getResponse().getContentAsString(StandardCharsets.UTF_8), "$.data.token");

        mockMvc.perform(get("/api/v1/users/me").header(HttpHeaders.AUTHORIZATION, bearer(account.token())))
                .andExpect(status().isUnauthorized())
                .andExpect(jsonPath("$.code").value("TOKEN_INVALID"));
        mockMvc.perform(get("/api/v1/users/me").header(HttpHeaders.AUTHORIZATION, bearer(newToken)))
                .andExpect(status().isOk());

        mockMvc.perform(delete("/api/v1/auth/sessions/current")
                        .header(HttpHeaders.AUTHORIZATION, bearer(newToken)))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.code").value("OK"));
    }

    /**
     * 覆盖个人资料读取更新、Emoji 码点边界、超限拒绝与头像资源归属校验
     */
    @Test
    void shouldGetAndUpdateProfileWithCodePointBoundsAndAvatarOwnershipCheck() throws Exception {
        String emailA = "profile-a@example.com";
        String emailB = "profile-b@example.com";
        RegisteredAccount accountA = registerAccount(emailA, "Passw0rd!");
        RegisteredAccount accountB = registerAccount(emailB, "Passw0rd!");

        mockMvc.perform(get("/api/v1/users/me").header(HttpHeaders.AUTHORIZATION, bearer(accountA.token())))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.data.userId").value(accountA.userId()))
                .andExpect(jsonPath("$.data.email").value(emailA))
                .andExpect(jsonPath("$.data.hasPassword").value(true))
                .andExpect(jsonPath("$.data.tokenVersion").value(1));

        String nickname64 = "😀".repeat(63) + "a";
        String bio200 = "✨".repeat(199) + "z";
        assertEquals(64, nickname64.codePointCount(0, nickname64.length()));
        assertEquals(200, bio200.codePointCount(0, bio200.length()));
        String updateBody = """
                {"nickname": %s, "bio": %s, "gender": %s, "avatarAssetId": null}
                """.formatted(jsonQuote(nickname64), jsonQuote(bio200), jsonQuote("FEMALE"));
        mockMvc.perform(put("/api/v1/users/me")
                        .header(HttpHeaders.AUTHORIZATION, bearer(accountA.token()))
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(updateBody.getBytes(StandardCharsets.UTF_8)))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.data.nickname").value(nickname64))
                .andExpect(jsonPath("$.data.bio").value(bio200))
                .andExpect(jsonPath("$.data.gender").value("female"))
                .andExpect(jsonPath("$.data.avatarAssetId").value(nullValue()));

        mockMvc.perform(get("/api/v1/users/me").header(HttpHeaders.AUTHORIZATION, bearer(accountA.token())))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.data.nickname").value(nickname64))
                .andExpect(jsonPath("$.data.bio").value(bio200))
                .andExpect(jsonPath("$.data.gender").value("female"));

        String nickname65 = "😀".repeat(65);
        String overLimitBody = """
                {"nickname": %s, "bio": null, "gender": %s, "avatarAssetId": null}
                """.formatted(jsonQuote(nickname65), jsonQuote("unspecified"));
        mockMvc.perform(put("/api/v1/users/me")
                        .header(HttpHeaders.AUTHORIZATION, bearer(accountA.token()))
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(overLimitBody.getBytes(StandardCharsets.UTF_8)))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.code").value("VALIDATION_ERROR"));

        OffsetDateTime now = OffsetDateTime.now(ZoneOffset.UTC);
        UUID otherAssetId = UuidV7Utils.nextId();
        insertMediaAsset(otherAssetId, UUID.fromString(accountB.userId()), "avatar", now);
        String otherAvatarBody = """
                {"nickname": %s, "bio": %s, "gender": %s, "avatarAssetId": %s}
                """.formatted(jsonQuote("头像测试"), jsonQuote("个人简介"), jsonQuote("MALE"), jsonQuote(otherAssetId.toString()));
        mockMvc.perform(put("/api/v1/users/me")
                        .header(HttpHeaders.AUTHORIZATION, bearer(accountA.token()))
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(otherAvatarBody.getBytes(StandardCharsets.UTF_8)))
                .andExpect(status().isForbidden())
                .andExpect(jsonPath("$.code").value("FORBIDDEN"));

        UUID ownAssetId = UuidV7Utils.nextId();
        insertMediaAsset(ownAssetId, UUID.fromString(accountA.userId()), "avatar", now);
        String ownAvatarBody = """
                {"nickname": %s, "bio": %s, "gender": %s, "avatarAssetId": %s}
                """.formatted(jsonQuote("头像测试"), jsonQuote("个人简介"), jsonQuote("male"), jsonQuote(ownAssetId.toString()));
        mockMvc.perform(put("/api/v1/users/me")
                        .header(HttpHeaders.AUTHORIZATION, bearer(accountA.token()))
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(ownAvatarBody.getBytes(StandardCharsets.UTF_8)))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.data.nickname").value("头像测试"))
                .andExpect(jsonPath("$.data.avatarAssetId").value(ownAssetId.toString()))
                .andExpect(jsonPath("$.data.gender").value("male"));
    }

    /**
     * 覆盖共享账本 owner 注销拦截、移出其他成员后注销成功、脱敏落库、成员移出与邮箱释放重注册
     */
    @Test
    void shouldRejectSharedBookOwnerCancellationThenAnonymizeAndReleaseEmail() throws Exception {
        String emailA = "cancel-owner@example.com";
        String emailB = "cancel-member@example.com";
        RegisteredAccount ownerAccount = registerAccount(emailA, "Passw0rd!");
        RegisteredAccount memberAccount = registerAccount(emailB, "Passw0rd!");
        UUID ownerUserId = UUID.fromString(ownerAccount.userId());
        UUID memberUserId = UUID.fromString(memberAccount.userId());
        UUID bookId = UuidV7Utils.nextId();
        UUID billId = UuidV7Utils.nextId();
        OffsetDateTime now = OffsetDateTime.now(ZoneOffset.UTC);

        try (Connection connection = dataSource.getConnection()) {
            connection.setAutoCommit(true);
            try (PreparedStatement ps = connection.prepareStatement("INSERT INTO account_books (id, name, type, owner_user_id, sort_order, created_at, updated_at) VALUES (?, ?, 'shared', ?, 0, ?, ?)")) {
                ps.setObject(1, bookId);
                ps.setString(2, "共享测试账本");
                ps.setObject(3, ownerUserId);
                ps.setTimestamp(4, Timestamp.from(now.toInstant()));
                ps.setTimestamp(5, Timestamp.from(now.toInstant()));
                assertEquals(1, ps.executeUpdate());
            }
            insertMemberRow(connection, bookId, ownerUserId, "owner", "active", null, now);
            insertMemberRow(connection, bookId, memberUserId, "member", "active", null, now);
            try (PreparedStatement ps = connection.prepareStatement("INSERT INTO bills (id, account_book_id, transaction_type, amount_cents, occurred_at, source, created_by_user_id, created_at, updated_at) "
                    + "VALUES (?, ?, 'expense', 12345, ?, 'manual', ?, ?, ?)")) {
                ps.setObject(1, billId);
                ps.setObject(2, bookId);
                ps.setTimestamp(3, Timestamp.from(now.toInstant()));
                ps.setObject(4, ownerUserId);
                ps.setTimestamp(5, Timestamp.from(now.toInstant()));
                ps.setTimestamp(6, Timestamp.from(now.toInstant()));
                assertEquals(1, ps.executeUpdate());
            }
        }

        String deleteCode = sendCodeAndFetch(emailA, EmailCodePurpose.DELETE_ACCOUNT, "delete_account");
        String deleteBody = """
                {"code": %s}
                """.formatted(jsonQuote(deleteCode));
        mockMvc.perform(delete("/api/v1/users/me")
                        .header(HttpHeaders.AUTHORIZATION, bearer(ownerAccount.token()))
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(deleteBody.getBytes(StandardCharsets.UTF_8)))
                .andExpect(status().isConflict())
                .andExpect(jsonPath("$.code").value("OWNER_TRANSFER_REQUIRED"));

        try (Connection connection = dataSource.getConnection();
             PreparedStatement ps = connection.prepareStatement("UPDATE account_book_members SET status = 'removed', remove_reason = 'left', updated_at = ? WHERE account_book_id = ? AND user_id = ?")) {
            connection.setAutoCommit(true);
            ps.setTimestamp(1, Timestamp.from(OffsetDateTime.now(ZoneOffset.UTC).toInstant()));
            ps.setObject(2, bookId);
            ps.setObject(3, memberUserId);
            assertEquals(1, ps.executeUpdate());
        }

        mockMvc.perform(delete("/api/v1/users/me")
                        .header(HttpHeaders.AUTHORIZATION, bearer(ownerAccount.token()))
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(deleteBody.getBytes(StandardCharsets.UTF_8)))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.code").value("OK"))
                .andExpect(jsonPath("$.data").value(nullValue()));

        mockMvc.perform(get("/api/v1/users/me").header(HttpHeaders.AUTHORIZATION, bearer(ownerAccount.token())))
                .andExpect(status().isUnauthorized())
                .andExpect(jsonPath("$.code").value("TOKEN_INVALID"));

        try (Connection connection = dataSource.getConnection()) {
            connection.setAutoCommit(true);
            try (PreparedStatement ps = connection.prepareStatement("SELECT status, nickname, email, password_hash, username, bio, avatar_asset_id, token_version FROM users WHERE id = ?")) {
                ps.setObject(1, ownerUserId);
                try (ResultSet rs = ps.executeQuery()) {
                    assertTrue(rs.next(), "注销后用户行应保留以满足历史外键引用");
                    assertEquals("cancelled", rs.getString("status"));
                    String nickname = rs.getString("nickname");
                    assertNotNull(nickname);
                    assertTrue(nickname.matches("^已注销用户#[0-9A-F]{4}$"), "注销昵称应脱敏为 已注销用户#XXXX，实际为: " + nickname);
                    assertEquals("cancelled_" + ownerUserId + "@deleted.local", rs.getString("email"));
                    assertNull(rs.getString("password_hash"));
                    assertNull(rs.getString("username"));
                    assertNull(rs.getString("bio"));
                    assertNull(rs.getObject("avatar_asset_id"));
                    assertEquals(2, rs.getInt("token_version"));
                }
            }
            try (PreparedStatement ps = connection.prepareStatement("SELECT status, remove_reason FROM account_book_members WHERE account_book_id = ? AND user_id = ?")) {
                ps.setObject(1, bookId);
                ps.setObject(2, ownerUserId);
                try (ResultSet rs = ps.executeQuery()) {
                    assertTrue(rs.next(), "注销后成员记录应保留用于追溯历史归属");
                    assertEquals("removed", rs.getString("status"));
                    assertEquals("user_cancelled", rs.getString("remove_reason"));
                }
            }
            try (PreparedStatement ps = connection.prepareStatement("SELECT COUNT(*) FROM bills WHERE id = ? AND deleted_at IS NULL")) {
                ps.setObject(1, billId);
                try (ResultSet rs = ps.executeQuery()) {
                    assertTrue(rs.next());
                    assertEquals(1, rs.getInt(1), "账号注销后历史账单记录应完整保留");
                }
            }
        }

        String reRegisterCode = sendCodeAndFetch(emailA, EmailCodePurpose.REGISTER, "register");
        String reRegisterBody = """
                {"email": %s, "code": %s, "password": %s}
                """.formatted(jsonQuote(emailA), jsonQuote(reRegisterCode), jsonQuote("BrandNewPass1!"));
        MvcResult reRegisterResult = mockMvc.perform(post("/api/v1/auth/users")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(reRegisterBody.getBytes(StandardCharsets.UTF_8)))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.code").value("OK"))
                .andExpect(jsonPath("$.data.email").value(emailA))
                .andExpect(jsonPath("$.data.tokenVersion").value(1))
                .andExpect(jsonPath("$.data.hasPassword").value(true))
                .andReturn();
        String newUserId = JsonPath.read(reRegisterResult.getResponse().getContentAsString(StandardCharsets.UTF_8), "$.data.userId");
        assertNotEquals(ownerAccount.userId(), newUserId, "原邮箱重新注册应获得全新用户 ID");
        assertTrue(UuidV7Utils.isValidUuidV7(UUID.fromString(newUserId)), "重新注册账号应使用全新 UUIDv7");
    }

    /**
     * 发送验证码并从 Stub 发信器读取最新验证码，发送前拨动时钟跳过 60 秒冷却期
     *
     * @param rawEmail 原始邮箱
     * @param purpose 验证码场景
     * @param purposeJson 请求体中携带的场景字符串（用于覆盖大小写兼容）
     * @return 最新签发的 6 位验证码
     */
    private String sendCodeAndFetch(String rawEmail, EmailCodePurpose purpose, String purposeJson) throws Exception {
        mutableClock.advance(Duration.ofSeconds(61));
        String normalizedEmail = rawEmail.strip().toLowerCase(Locale.ROOT);
        String requestBody = """
                {"email": %s, "purpose": %s}
                """.formatted(jsonQuote(rawEmail), jsonQuote(purposeJson));
        mockMvc.perform(post("/api/v1/auth/email-codes")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(requestBody.getBytes(StandardCharsets.UTF_8)))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.code").value("OK"));
        return stubEmailSender.getLastCode(normalizedEmail, purpose).orElseThrow();
    }

    /**
     * 通过邮箱验证码注册新账号并返回令牌与用户 ID
     *
     * @param email 邮箱
     * @param password 密码
     * @return 注册成功后的令牌与用户 ID 视图
     */
    private RegisteredAccount registerAccount(String email, String password) throws Exception {
        String code = sendCodeAndFetch(email, EmailCodePurpose.REGISTER, "register");
        String requestBody = """
                {"email": %s, "code": %s, "password": %s}
                """.formatted(jsonQuote(email), jsonQuote(code), jsonQuote(password));
        MvcResult result = mockMvc.perform(post("/api/v1/auth/users")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(requestBody.getBytes(StandardCharsets.UTF_8)))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.code").value("OK"))
                .andExpect(jsonPath("$.data.token").isNotEmpty())
                .andExpect(jsonPath("$.data.hasPassword").value(true))
                .andReturn();
        String responseBody = result.getResponse().getContentAsString(StandardCharsets.UTF_8);
        String token = JsonPath.read(responseBody, "$.data.token");
        String userId = JsonPath.read(responseBody, "$.data.userId");
        return new RegisteredAccount(token, userId);
    }

    /**
     * 写入未软删的测试媒体资源记录
     *
     * @param assetId 媒体资源 ID
     * @param ownerUserId 所有者用户 ID
     * @param usageType 用途类型
     * @param now 创建时间
     */
    private void insertMediaAsset(UUID assetId, UUID ownerUserId, String usageType, OffsetDateTime now) throws SQLException {
        try (Connection connection = dataSource.getConnection();
             PreparedStatement ps = connection.prepareStatement("INSERT INTO media_assets (id, owner_user_id, account_book_id, usage_type, sha256, storage_key, mime_type, size_bytes, created_at) "
                     + "VALUES (?, ?, NULL, ?, ?, ?, 'image/webp', 1024, ?)")) {
            connection.setAutoCommit(true);
            ps.setObject(1, assetId);
            ps.setObject(2, ownerUserId);
            ps.setString(3, usageType);
            ps.setString(4, "a".repeat(64));
            ps.setString(5, "avatar/2026-01/" + assetId + ".webp");
            ps.setTimestamp(6, Timestamp.from(now.toInstant()));
            assertEquals(1, ps.executeUpdate());
        }
    }

    /**
     * 写入账本成员关系测试记录
     *
     * @param connection 数据库连接
     * @param bookId 账本 ID
     * @param userId 用户 ID
     * @param role 角色
     * @param status 状态
     * @param removeReason 移出原因，可为 null
     * @param now 时间
     */
    private void insertMemberRow(Connection connection, UUID bookId, UUID userId, String role, String status, String removeReason, OffsetDateTime now) throws SQLException {
        try (PreparedStatement ps = connection.prepareStatement("INSERT INTO account_book_members (id, account_book_id, user_id, role, member_nickname, status, joined_at, remove_reason, updated_at) VALUES (?, ?, ?, ?, NULL, ?, ?, ?, ?)")) {
            ps.setObject(1, UuidV7Utils.nextId());
            ps.setObject(2, bookId);
            ps.setObject(3, userId);
            ps.setString(4, role);
            ps.setString(5, status);
            ps.setTimestamp(6, Timestamp.from(now.toInstant()));
            ps.setString(7, removeReason);
            ps.setTimestamp(8, Timestamp.from(now.toInstant()));
            assertEquals(1, ps.executeUpdate());
        }
    }

    /**
     * 构造 Bearer 授权请求头值
     *
     * @param token 无状态 JWT
     * @return 授权头值
     */
    private String bearer(String token) {
        return "Bearer " + token;
    }

    /**
     * 将字符串转义为 JSON 字符串字面量
     *
     * @param value 原始字符串，可为 null
     * @return JSON 字符串字面量
     */
    private String jsonQuote(String value) {
        if (value == null) {
            return "null";
        }
        StringBuilder builder = new StringBuilder("\"");
        for (int i = 0; i < value.length(); i++) {
            char ch = value.charAt(i);
            switch (ch) {
                case '"' -> builder.append("\\\"");
                case '\\' -> builder.append("\\\\");
                case '\n' -> builder.append("\\n");
                case '\r' -> builder.append("\\r");
                case '\t' -> builder.append("\\t");
                default -> {
                    if (ch < 0x20) {
                        builder.append(String.format(Locale.ROOT, "\\u%04x", (int) ch));
                    } else {
                        builder.append(ch);
                    }
                }
            }
        }
        return builder.append('"').toString();
    }

    /**
     * 注册成功后的令牌与用户 ID 测试视图
     *
     * @param token 无状态 JWT
     * @param userId 用户 ID 字符串
     */
    private record RegisteredAccount(String token, String userId) {
    }

    /**
     * 测试专用可拨动 UTC 时钟配置
     * <p>
     * 通过 {@link Primary} 覆盖系统时钟，便于集成测试精准跳过验证码 60 秒发送冷却期。
     */
    @TestConfiguration
    static class TestClockConfig {

        /**
         * 注册可拨动测试时钟
         *
         * @return 可拨动测试时钟
         */
        @Bean
        @Primary
        MutableClock mutableClock() {
            return new MutableClock(Instant.now());
        }
    }

    /**
     * 可手动拨动的 UTC 测试时钟
     */
    static final class MutableClock extends Clock {

        /**
         * 当前 UTC 瞬时时间引用
         */
        private final AtomicReference<Instant> currentInstant;

        /**
         * 时区
         */
        private final ZoneId zone;

        /**
         * 使用指定初始瞬时时间构造 UTC 时钟
         *
         * @param initialInstant 初始瞬时时间
         */
        MutableClock(Instant initialInstant) {
            this(initialInstant, ZoneOffset.UTC);
        }

        /**
         * 使用指定初始瞬时时间与时区构造时钟
         *
         * @param initialInstant 初始瞬时时间
         * @param zone 时区
         */
        MutableClock(Instant initialInstant, ZoneId zone) {
            this.currentInstant = new AtomicReference<>(initialInstant);
            this.zone = zone;
        }

        /**
         * 向前拨动指定时长
         *
         * @param duration 拨动时长
         */
        void advance(Duration duration) {
            currentInstant.updateAndGet(instant -> instant.plus(duration));
        }

        @Override
        public ZoneId getZone() {
            return zone;
        }

        @Override
        public Clock withZone(ZoneId newZone) {
            return new MutableClock(currentInstant.get(), newZone);
        }

        @Override
        public Instant instant() {
            return currentInstant.get();
        }
    }
}
