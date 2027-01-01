package com.liangqian.server;

import com.liangqian.server.mapper.UserMapper;
import com.liangqian.server.pojo.entity.User;
import com.liangqian.server.pojo.enums.UserGender;
import com.liangqian.server.pojo.enums.UserStatus;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.function.Executable;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.test.context.ActiveProfiles;

import javax.sql.DataSource;
import java.sql.Connection;
import java.sql.PreparedStatement;
import java.sql.ResultSet;
import java.sql.SQLException;
import java.sql.Timestamp;
import java.time.Instant;
import java.time.OffsetDateTime;
import java.time.ZoneOffset;
import java.time.temporal.ChronoUnit;
import java.util.ArrayList;
import java.util.HashSet;
import java.util.List;
import java.util.Set;
import java.util.UUID;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertNotNull;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;

/**
 * Flyway 14 表基线迁移与 PostgreSQL 17 约束集成测试。
 * <p>
 * 同时验证 Spring Boot 4.2.1 + MyBatis-Flex {@code @Mapper} 自动扫描与 PostgreSQL 原生
 * {@code UUID} / {@code TIMESTAMPTZ} / 业务枚举真实读写。
 */
@SpringBootTest
@ActiveProfiles("test")
class SchemaMigrationIntegrationTest {

    /**
     * 架构文档定义的全部 14 张服务端核心表
     */
    private static final Set<String> EXPECTED_TABLES = Set.of(
            "users",
            "account_book_members",
            "account_book_invites",
            "account_books",
            "categories",
            "payment_methods",
            "bills",
            "budgets",
            "import_batches",
            "media_assets",
            "bill_attachments",
            "account_book_event_cursor",
            "account_book_events",
            "sync_client_operations"
    );

    @Autowired
    private DataSource dataSource;

    @Autowired
    private UserMapper userMapper;

    /**
     * 本次测试创建的用户 ID，用于用例结束后清理
     */
    private final List<UUID> createdUserIds = new ArrayList<>();

    /**
     * 本次测试创建的账本 ID，用于级联清理该账本下全部测试数据
     */
    private final List<UUID> createdBookIds = new ArrayList<>();

    @AfterEach
    void cleanUpTestData() throws SQLException {
        try (Connection connection = dataSource.getConnection()) {
            connection.setAutoCommit(true);
            deleteByUuidList(connection, "DELETE FROM bill_attachments WHERE account_book_id = ANY (?)", createdBookIds);
            deleteByUuidList(connection, "DELETE FROM bills WHERE account_book_id = ANY (?)", createdBookIds);
            deleteByUuidList(connection, "DELETE FROM budgets WHERE account_book_id = ANY (?)", createdBookIds);
            deleteByUuidList(connection, "DELETE FROM categories WHERE account_book_id = ANY (?)", createdBookIds);
            deleteByUuidList(connection, "DELETE FROM payment_methods WHERE account_book_id = ANY (?)", createdBookIds);
            deleteByUuidList(connection, "DELETE FROM import_batches WHERE account_book_id = ANY (?)", createdBookIds);
            deleteByUuidList(connection, "DELETE FROM account_book_events WHERE account_book_id = ANY (?)", createdBookIds);
            deleteByUuidList(connection, "DELETE FROM account_book_event_cursor WHERE account_book_id = ANY (?)", createdBookIds);
            deleteByUuidList(connection, "DELETE FROM account_book_invites WHERE account_book_id = ANY (?)", createdBookIds);
            deleteByUuidList(connection, "DELETE FROM account_book_members WHERE account_book_id = ANY (?)", createdBookIds);
            deleteByUuidList(connection, "DELETE FROM media_assets WHERE account_book_id = ANY (?)", createdBookIds);
            deleteByUuidList(connection, "DELETE FROM account_books WHERE id = ANY (?)", createdBookIds);
            deleteByUuidList(connection, "DELETE FROM sync_client_operations WHERE user_id = ANY (?)", createdUserIds);
            deleteByUuidList(connection, "DELETE FROM users WHERE id = ANY (?)", createdUserIds);
        }
        createdUserIds.clear();
        createdBookIds.clear();
    }

    @Test
    void flywayShouldCreateAllFourteenCoreTables() throws SQLException {
        Set<String> tables = queryTableNames();
        assertTrue(tables.containsAll(EXPECTED_TABLES),
                "Flyway 迁移后应存在 14 张核心表，缺失: " + missingTables(tables));
        assertTrue(tables.contains("flyway_schema_history"), "应存在 Flyway 迁移历史表");

        try (Connection connection = dataSource.getConnection();
             PreparedStatement ps = connection.prepareStatement(
                     "SELECT COUNT(*) FROM flyway_schema_history WHERE version = '1' AND success = TRUE")) {
            try (ResultSet rs = ps.executeQuery()) {
                assertTrue(rs.next());
                assertEquals(1, rs.getInt(1), "V1__init_schema.sql 应成功记录于 Flyway 历史表");
            }
        }
    }

    @Test
    void userMapperShouldBeInjectedAndHandleUuidAndEnumRoundTrip() {
        UUID userId = UUID.randomUUID();
        createdUserIds.add(userId);
        OffsetDateTime now = OffsetDateTime.now(ZoneOffset.UTC).truncatedTo(ChronoUnit.MICROS);

        User user = User.builder()
                .id(userId)
                .username(null)
                .email("mapper-" + userId + "@test.liangqian.local")
                .passwordHash(null)
                .nickname("集成测试用户")
                .bio("码点与 Emoji 友好 ✨")
                .gender(UserGender.MALE)
                .avatarAssetId(null)
                .tokenVersion(1)
                .status(UserStatus.ACTIVE)
                .createdAt(now)
                .updatedAt(now)
                .build();

        int inserted = userMapper.insert(user);
        assertEquals(1, inserted, "UserMapper.insert 应写入 1 行");

        User loaded = userMapper.selectOneById(userId);
        assertNotNull(loaded, "MyBatis-Flex 应能按 UUID 主键查询到用户");
        assertEquals(userId, loaded.getId());
        assertEquals(user.getEmail(), loaded.getEmail());
        assertEquals("集成测试用户", loaded.getNickname());
        assertEquals(UserGender.MALE, loaded.getGender(), "自定义枚举处理器应按 dbValue 精确读写");
        assertEquals(UserStatus.ACTIVE, loaded.getStatus());
        assertEquals(1, loaded.getTokenVersion());
        assertNull(loaded.getUsername());
        assertNull(loaded.getPasswordHash());
        assertNotNull(loaded.getCreatedAt());
        assertEquals(now.toInstant(), loaded.getCreatedAt().toInstant(),
                "TIMESTAMPTZ 应保持 UTC 瞬时时间一致");
    }

    @Test
    void usersPartialUniqueIndexShouldOnlyConstrainActiveAccounts() throws SQLException {
        String email = "partial-unique@test.liangqian.local";
        UUID firstUserId = UUID.randomUUID();
        createdUserIds.add(firstUserId);

        try (Connection connection = dataSource.getConnection()) {
            connection.setAutoCommit(true);
            insertUser(connection, firstUserId, email, UserStatus.ACTIVE.getDbValue());

            UUID duplicateActiveId = UUID.randomUUID();
            SQLException duplicateError = expectSqlState("23505", () ->
                    insertUser(connection, duplicateActiveId, email, UserStatus.ACTIVE.getDbValue()));
            assertTrue(duplicateError.getMessage().contains("uk_users_email_active"),
                    "重复活跃邮箱应命中部分唯一索引 uk_users_email_active");

            // 原账号注销后，同邮箱应允许重新注册新的活跃账号
            try (PreparedStatement ps = connection.prepareStatement(
                    "UPDATE users SET status = ? WHERE id = ?")) {
                ps.setString(1, UserStatus.CANCELLED.getDbValue());
                ps.setObject(2, firstUserId);
                assertEquals(1, ps.executeUpdate());
            }

            UUID reRegisteredUserId = UUID.randomUUID();
            createdUserIds.add(reRegisteredUserId);
            insertUser(connection, reRegisteredUserId, email, UserStatus.ACTIVE.getDbValue());

            try (PreparedStatement ps = connection.prepareStatement(
                    "SELECT COUNT(*) FROM users WHERE email = ? AND status = 'active'")) {
                ps.setString(1, email);
                try (ResultSet rs = ps.executeQuery()) {
                    assertTrue(rs.next());
                    assertEquals(1, rs.getInt(1), "同一邮箱仅允许存在一个 active 账号");
                }
            }
        }
    }

    @Test
    void billsAmountCentsShouldRejectOutOfRangeValues() throws SQLException {
        UUID bookId = createBook("金额校验账本");
        OffsetDateTime now = OffsetDateTime.now(ZoneOffset.UTC);

        try (Connection connection = dataSource.getConnection()) {
            connection.setAutoCommit(true);

            // 校验下界：0 与负数均被 CHECK 约束拒绝
            expectSqlState("23514", () ->
                    insertBill(connection, UUID.randomUUID(), bookId, 0L, now));
            expectSqlState("23514", () ->
                    insertBill(connection, UUID.randomUUID(), bookId, -1L, now));

            // 校验上界：超过 99_999_999_999 被拒绝
            expectSqlState("23514", () ->
                    insertBill(connection, UUID.randomUUID(), bookId, 100_000_000_000L, now));

            // 边界值 99_999_999_999 应被允许
            UUID validBillId = UUID.randomUUID();
            insertBill(connection, validBillId, bookId, 99_999_999_999L, now);
            try (PreparedStatement ps = connection.prepareStatement(
                    "SELECT amount_cents FROM bills WHERE id = ?")) {
                ps.setObject(1, validBillId);
                try (ResultSet rs = ps.executeQuery()) {
                    assertTrue(rs.next());
                    assertEquals(99_999_999_999L, rs.getLong(1));
                }
            }
        }
    }

    @Test
    void budgetsUniqueConstraintShouldRejectDuplicateBookAndScope() throws SQLException {
        UUID bookId = createBook("预算唯一键账本");
        OffsetDateTime now = OffsetDateTime.now(ZoneOffset.UTC);
        String scopeKey = "2026-12";

        try (Connection connection = dataSource.getConnection()) {
            connection.setAutoCommit(true);
            insertBudget(connection, UUID.randomUUID(), bookId, scopeKey, 500_000L, now);

            SQLException duplicateError = expectSqlState("23505", () ->
                    insertBudget(connection, UUID.randomUUID(), bookId, scopeKey, 600_000L, now));
            assertTrue(duplicateError.getMessage().contains("uk_budgets_book_scope"),
                    "同账本同作用域预算应命中唯一约束 uk_budgets_book_scope");

            // 同账本不同作用域应允许独立记录
            insertBudget(connection, UUID.randomUUID(), bookId, "DEFAULT", 800_000L, now);
        }
    }

    @Test
    void editableNamesShouldNotHaveHardUniqueConstraints() throws SQLException {
        OffsetDateTime now = OffsetDateTime.now(ZoneOffset.UTC);

        UUID firstBookId = createBook("同名片账本");
        UUID secondBookId = createBook("同名片账本");

        try (Connection connection = dataSource.getConnection()) {
            connection.setAutoCommit(true);

            // 同一账本下允许同名分类（数据库层无硬唯一约束）
            insertCategory(connection, UUID.randomUUID(), firstBookId, "餐饮", now);
            insertCategory(connection, UUID.randomUUID(), firstBookId, "餐饮", now);

            // 同一账本下允许同名支付方式（数据库层无硬唯一约束）
            insertPaymentMethod(connection, UUID.randomUUID(), firstBookId, "微信", now);
            insertPaymentMethod(connection, UUID.randomUUID(), firstBookId, "微信", now);

            try (PreparedStatement ps = connection.prepareStatement(
                    "SELECT COUNT(*) FROM categories WHERE account_book_id = ? AND name = '餐饮'")) {
                ps.setObject(1, firstBookId);
                try (ResultSet rs = ps.executeQuery()) {
                    assertTrue(rs.next());
                    assertEquals(2, rs.getInt(1));
                }
            }
            try (PreparedStatement ps = connection.prepareStatement(
                    "SELECT COUNT(*) FROM payment_methods WHERE account_book_id = ? AND name = '微信'")) {
                ps.setObject(1, firstBookId);
                try (ResultSet rs = ps.executeQuery()) {
                    assertTrue(rs.next());
                    assertEquals(2, rs.getInt(1));
                }
            }
            try (PreparedStatement ps = connection.prepareStatement(
                    "SELECT COUNT(*) FROM account_books WHERE name = '同名片账本' AND id = ANY (?)")) {
                ps.setArray(1, connection.createArrayOf("uuid", new UUID[]{firstBookId, secondBookId}));
                try (ResultSet rs = ps.executeQuery()) {
                    assertTrue(rs.next());
                    assertEquals(2, rs.getInt(1));
                }
            }
        }
    }

    /**
     * 查询当前 public schema 的全部基础表名
     */
    private Set<String> queryTableNames() throws SQLException {
        Set<String> tables = new HashSet<>();
        try (Connection connection = dataSource.getConnection();
             PreparedStatement ps = connection.prepareStatement(
                     "SELECT table_name FROM information_schema.tables " +
                             "WHERE table_schema = 'public' AND table_type = 'BASE TABLE'");
             ResultSet rs = ps.executeQuery()) {
            while (rs.next()) {
                tables.add(rs.getString(1));
            }
        }
        return tables;
    }

    private Set<String> missingTables(Set<String> existingTables) {
        Set<String> missing = new HashSet<>(EXPECTED_TABLES);
        missing.removeAll(existingTables);
        return missing;
    }

    private UUID createBook(String name) throws SQLException {
        UUID bookId = UUID.randomUUID();
        createdBookIds.add(bookId);
        OffsetDateTime now = OffsetDateTime.now(ZoneOffset.UTC);
        try (Connection connection = dataSource.getConnection();
             PreparedStatement ps = connection.prepareStatement(
                     "INSERT INTO account_books (id, name, type, owner_user_id, sort_order, created_at, updated_at) " +
                             "VALUES (?, ?, 'personal', ?, 0, ?, ?)")) {
            connection.setAutoCommit(true);
            ps.setObject(1, bookId);
            ps.setString(2, name);
            ps.setObject(3, UUID.randomUUID());
            ps.setTimestamp(4, Timestamp.from(now.toInstant()));
            ps.setTimestamp(5, Timestamp.from(now.toInstant()));
            assertEquals(1, ps.executeUpdate());
        }
        return bookId;
    }

    private void insertUser(Connection connection, UUID id, String email, String status) throws SQLException {
        Instant now = Instant.now();
        try (PreparedStatement ps = connection.prepareStatement(
                "INSERT INTO users (id, email, nickname, token_version, status, created_at, updated_at) " +
                        "VALUES (?, ?, ?, 1, ?, ?, ?)")) {
            ps.setObject(1, id);
            ps.setString(2, email);
            ps.setString(3, "测试用户");
            ps.setString(4, status);
            ps.setTimestamp(5, Timestamp.from(now));
            ps.setTimestamp(6, Timestamp.from(now));
            ps.executeUpdate();
        }
    }

    private void insertBill(Connection connection, UUID id, UUID bookId, long amountCents,
                            OffsetDateTime now) throws SQLException {
        try (PreparedStatement ps = connection.prepareStatement(
                "INSERT INTO bills (id, account_book_id, transaction_type, amount_cents, occurred_at, " +
                        "source, created_at, updated_at) VALUES (?, ?, 'expense', ?, ?, 'manual', ?, ?)")) {
            ps.setObject(1, id);
            ps.setObject(2, bookId);
            ps.setLong(3, amountCents);
            ps.setTimestamp(4, Timestamp.from(now.toInstant()));
            ps.setTimestamp(5, Timestamp.from(now.toInstant()));
            ps.setTimestamp(6, Timestamp.from(now.toInstant()));
            ps.executeUpdate();
        }
    }

    private void insertBudget(Connection connection, UUID id, UUID bookId, String scopeKey,
                              long amountCents, OffsetDateTime now) throws SQLException {
        try (PreparedStatement ps = connection.prepareStatement(
                "INSERT INTO budgets (id, account_book_id, budget_scope_key, amount_cents, created_at, updated_at) " +
                        "VALUES (?, ?, ?, ?, ?, ?)")) {
            ps.setObject(1, id);
            ps.setObject(2, bookId);
            ps.setString(3, scopeKey);
            ps.setLong(4, amountCents);
            ps.setTimestamp(5, Timestamp.from(now.toInstant()));
            ps.setTimestamp(6, Timestamp.from(now.toInstant()));
            ps.executeUpdate();
        }
    }

    private void insertCategory(Connection connection, UUID id, UUID bookId, String name,
                                OffsetDateTime now) throws SQLException {
        try (PreparedStatement ps = connection.prepareStatement(
                "INSERT INTO categories (id, account_book_id, transaction_type, name, icon_key, " +
                        "created_at, updated_at) VALUES (?, ?, 'expense', ?, 'food', ?, ?)")) {
            ps.setObject(1, id);
            ps.setObject(2, bookId);
            ps.setString(3, name);
            ps.setTimestamp(4, Timestamp.from(now.toInstant()));
            ps.setTimestamp(5, Timestamp.from(now.toInstant()));
            ps.executeUpdate();
        }
    }

    private void insertPaymentMethod(Connection connection, UUID id, UUID bookId, String name,
                                     OffsetDateTime now) throws SQLException {
        try (PreparedStatement ps = connection.prepareStatement(
                "INSERT INTO payment_methods (id, account_book_id, name, icon_key, created_at, updated_at) " +
                        "VALUES (?, ?, ?, 'wechat', ?, ?)")) {
            ps.setObject(1, id);
            ps.setObject(2, bookId);
            ps.setString(3, name);
            ps.setTimestamp(4, Timestamp.from(now.toInstant()));
            ps.setTimestamp(5, Timestamp.from(now.toInstant()));
            ps.executeUpdate();
        }
    }

    private SQLException expectSqlState(String expectedSqlState, Executable executable) {
        SQLException exception = assertThrows(SQLException.class, executable);
        assertEquals(expectedSqlState, exception.getSQLState(),
                "数据库约束校验失败时应返回期望 SQLState: " + expectedSqlState);
        return exception;
    }

    private void deleteByUuidList(Connection connection, String sql, List<UUID> ids) throws SQLException {
        if (ids.isEmpty()) {
            return;
        }
        try (PreparedStatement ps = connection.prepareStatement(sql)) {
            ps.setArray(1, connection.createArrayOf("uuid", ids.toArray(new UUID[0])));
            ps.executeUpdate();
        }
    }
}
