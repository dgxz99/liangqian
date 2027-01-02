package com.liangqian.server.api;

import com.jayway.jsonpath.JsonPath;
import com.liangqian.server.service.AuthTokenService;
import com.liangqian.server.service.TokenVersionCacheService;
import com.liangqian.server.utils.AuthContextUtils;
import com.liangqian.server.utils.UuidV7Utils;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.http.HttpHeaders;
import org.springframework.http.MediaType;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.MvcResult;
import org.springframework.test.web.servlet.setup.MockMvcBuilders;
import org.springframework.web.context.WebApplicationContext;
import tools.jackson.databind.ObjectMapper;

import javax.sql.DataSource;
import java.nio.charset.StandardCharsets;
import java.sql.Connection;
import java.sql.PreparedStatement;
import java.sql.ResultSet;
import java.sql.SQLException;
import java.sql.Statement;
import java.sql.Timestamp;
import java.time.Instant;
import java.time.OffsetDateTime;
import java.time.ZoneOffset;
import java.time.temporal.ChronoUnit;
import java.util.HashSet;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.UUID;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertNotNull;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

/**
 * 统一同步网关批量推送 PG17 全链路集成测试
 * <p>
 * 使用真实 PostgreSQL 17 测试库与 MockMvc 覆盖弱网幂等重试、逆序外键拓扑排序与新账本自动认领、
 * 账本级权限隔离、非法金额与超长文本拦截、过期 LWW 忽略与超前时钟钳制、
 * 双端离线同月预算业务键合并、导入批次原子撤销以及同名实体共存与未登录 401。
 */
@SpringBootTest
@ActiveProfiles("test")
class SyncPushIntegrationTest {

    @Autowired
    private WebApplicationContext webApplicationContext;

    @Autowired
    private DataSource dataSource;

    @Autowired
    private AuthTokenService authTokenService;

    @Autowired
    private TokenVersionCacheService tokenVersionCacheService;

    @Autowired
    private ObjectMapper objectMapper;

    private MockMvc mockMvc;

    /**
     * 构建包含完整拦截器与全局异常处理器的 MockMvc 环境
     */
    @BeforeEach
    void setUp() {
        mockMvc = MockMvcBuilders.webAppContextSetup(webApplicationContext).build();
    }

    /**
     * 清理鉴权热缓存、线程上下文与全部测试数据
     */
    @AfterEach
    void cleanUp() throws SQLException {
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
     * 场景 1：弱网重试相同 clientOpId 幂等返回 DUPLICATE_ACCEPTED，事件与游标不重复增加
     */
    @Test
    void shouldAcceptDuplicateRetryIdempotently() throws Exception {
        TestUser user = createUser("sync-idempotent@example.com");
        UUID bookId = UuidV7Utils.nextId();
        UUID categoryId = UuidV7Utils.nextId();
        OffsetDateTime now = nowUtc();
        List<Map<String, Object>> operations = List.of(
                op("op-claim-1", bookId, "account_book", bookId, "UPSERT", iso(now), map("name", "幂等账本", "sortOrder", 0)),
                op("op-category-1", bookId, "category", categoryId, "UPSERT", iso(now),
                        map("transactionType", "expense", "name", "餐饮", "iconKey", "food", "sortOrder", 0, "isArchived", false)));

        String firstResponse = push(user.token(), operations);
        assertEquals("APPLIED", JsonPath.read(firstResponse, "$.data.results[0].status"));
        assertEquals("APPLIED", JsonPath.read(firstResponse, "$.data.results[1].status"));
        Map<String, Object> firstLatestSeqs = JsonPath.read(firstResponse, "$.data.bookLatestSeqs");
        assertEquals(2L, ((Number) firstLatestSeqs.get(bookId.toString())).longValue());
        assertEquals(2, queryInt("SELECT COUNT(*) FROM account_book_events WHERE account_book_id = ?", bookId));
        assertEquals(2L, queryLong("SELECT next_seq FROM account_book_event_cursor WHERE account_book_id = ?", bookId));

        String secondResponse = push(user.token(), operations);
        assertEquals("DUPLICATE_ACCEPTED", JsonPath.read(secondResponse, "$.data.results[0].status"));
        assertEquals("DUPLICATE_ACCEPTED", JsonPath.read(secondResponse, "$.data.results[1].status"));
        Map<String, Object> secondLatestSeqs = JsonPath.read(secondResponse, "$.data.bookLatestSeqs");
        assertEquals(2L, ((Number) secondLatestSeqs.get(bookId.toString())).longValue());
        assertEquals(2, queryInt("SELECT COUNT(*) FROM account_book_events WHERE account_book_id = ?", bookId));
        assertEquals(2L, queryLong("SELECT next_seq FROM account_book_event_cursor WHERE account_book_id = ?", bookId));
        assertEquals(2, queryInt("SELECT COUNT(*) FROM sync_client_operations WHERE user_id = ?", user.userId()));
    }

    /**
     * 场景 2：单批逆序提交 7 类实体一次全部成功并自动认领新账本、创建 owner 成员与事件游标
     */
    @Test
    void shouldApplyReversedTopologyBatchAndAutoClaimNewBook() throws Exception {
        TestUser user = createUser("sync-topology@example.com");
        UUID bookId = UuidV7Utils.nextId();
        UUID categoryId = UuidV7Utils.nextId();
        UUID paymentMethodId = UuidV7Utils.nextId();
        UUID importBatchId = UuidV7Utils.nextId();
        UUID billId = UuidV7Utils.nextId();
        UUID budgetId = UuidV7Utils.nextId();
        UUID attachmentId = UuidV7Utils.nextId();
        UUID assetId = UuidV7Utils.nextId();
        OffsetDateTime now = nowUtc();
        insertMediaAsset(assetId, user.userId(), now);

        List<Map<String, Object>> operations = List.of(
                op("rev-attachment", bookId, "bill_attachment", attachmentId, "UPSERT", iso(now),
                        map("billId", billId.toString(), "assetId", assetId.toString(), "sortOrder", 0)),
                op("rev-bill", bookId, "bill", billId, "UPSERT", iso(now),
                        map("transactionType", "expense", "amountCents", 12345L, "occurredAt", "2026-12-01T10:00:00Z",
                                "categoryId", categoryId.toString(), "paymentMethodId", paymentMethodId.toString(),
                                "merchant", "咖啡店", "remark", "拿铁", "source", "import_generic",
                                "externalRef", "EXT-1", "importBatchId", importBatchId.toString())),
                op("rev-budget", bookId, "budget", budgetId, "UPSERT", iso(now),
                        map("budgetScopeKey", "2026-12", "amountCents", 500000L)),
                op("rev-import-batch", bookId, "import_batch", importBatchId, "UPSERT", iso(now),
                        map("source", "import_generic", "fileName", "bill.csv", "importedCount", 1, "skippedCount", 0)),
                op("rev-payment", bookId, "payment_method", paymentMethodId, "UPSERT", iso(now),
                        map("name", "微信", "iconKey", "wechat", "sortOrder", 0, "isArchived", false)),
                op("rev-category", bookId, "category", categoryId, "UPSERT", iso(now),
                        map("transactionType", "expense", "name", "餐饮", "iconKey", "food", "colorKey", "amber", "sortOrder", 0, "isArchived", false)),
                op("rev-book", bookId, "account_book", bookId, "UPSERT", iso(now),
                        map("name", "逆序账本", "description", "一次成功", "sortOrder", 0,
                                "ownerUserId", user.userId().toString(), "type", "shared")));

        String response = push(user.token(), operations);
        Set<Long> assignedSeqs = new HashSet<>();
        for (int index = 0; index < operations.size(); index++) {
            assertEquals("APPLIED", JsonPath.read(response, "$.data.results[" + index + "].status"));
            assertEquals(operations.get(index).get("clientOpId"), JsonPath.read(response, "$.data.results[" + index + "].clientOpId"));
            Number seq = JsonPath.read(response, "$.data.results[" + index + "].seq");
            assertNotNull(seq);
            assignedSeqs.add(seq.longValue());
        }
        assertEquals(Set.of(1L, 2L, 3L, 4L, 5L, 6L, 7L), assignedSeqs);
        Map<String, Object> latestSeqs = JsonPath.read(response, "$.data.bookLatestSeqs");
        assertEquals(7L, ((Number) latestSeqs.get(bookId.toString())).longValue());

        assertEquals("逆序账本", queryString("SELECT name FROM account_books WHERE id = ?", bookId));
        assertEquals("personal", queryString("SELECT type FROM account_books WHERE id = ?", bookId));
        assertEquals(user.userId(), queryUuid("SELECT owner_user_id FROM account_books WHERE id = ?", bookId));
        assertEquals(1, queryInt("SELECT COUNT(*) FROM account_book_members WHERE account_book_id = ? AND user_id = ? AND role = 'owner' AND status = 'active'", bookId, user.userId()));
        assertEquals(7L, queryLong("SELECT next_seq FROM account_book_event_cursor WHERE account_book_id = ?", bookId));
        assertEquals(7, queryInt("SELECT COUNT(*) FROM account_book_events WHERE account_book_id = ?", bookId));
        assertEquals(1, queryInt("SELECT COUNT(*) FROM categories WHERE account_book_id = ? AND id = ?", bookId, categoryId));
        assertEquals(1, queryInt("SELECT COUNT(*) FROM payment_methods WHERE account_book_id = ? AND id = ?", bookId, paymentMethodId));
        assertEquals(1, queryInt("SELECT COUNT(*) FROM import_batches WHERE account_book_id = ? AND id = ?", bookId, importBatchId));
        assertEquals(1, queryInt("SELECT COUNT(*) FROM bills WHERE account_book_id = ? AND id = ?", bookId, billId));
        assertEquals(1, queryInt("SELECT COUNT(*) FROM budgets WHERE account_book_id = ? AND id = ?", bookId, budgetId));
        assertEquals(1, queryInt("SELECT COUNT(*) FROM bill_attachments WHERE account_book_id = ? AND id = ?", bookId, attachmentId));
    }

    /**
     * 场景 3：被移出共享账本 B 的用户在同一批中推送 B 与个人账本 A，B 全部拒绝且 A 正常落库推进游标
     */
    @Test
    void shouldIsolateRevokedSharedBookAndApplyPersonalBook() throws Exception {
        TestUser owner = createUser("sync-owner@example.com");
        TestUser member = createUser("sync-removed-member@example.com");
        OffsetDateTime now = nowUtc();
        UUID sharedBookId = UuidV7Utils.nextId();
        insertBookRow(sharedBookId, "共享账本B", "shared", owner.userId(), now);
        insertMemberRow(sharedBookId, owner.userId(), "owner", "active", null, now);
        insertMemberRow(sharedBookId, member.userId(), "member", "removed", "kicked", now);

        UUID personalBookId = UuidV7Utils.nextId();
        String claimResponse = push(member.token(), List.of(
                op("op-claim-a", personalBookId, "account_book", personalBookId, "UPSERT", iso(now), map("name", "个人账本A"))));
        assertEquals("APPLIED", JsonPath.read(claimResponse, "$.data.results[0].status"));

        UUID sharedCategoryId = UuidV7Utils.nextId();
        UUID personalCategoryId = UuidV7Utils.nextId();
        String response = push(member.token(), List.of(
                op("op-shared-b", sharedBookId, "category", sharedCategoryId, "UPSERT", iso(now.plusSeconds(1)),
                        map("transactionType", "expense", "name", "越权分类", "iconKey", "food", "sortOrder", 0, "isArchived", false)),
                op("op-personal-a", personalBookId, "category", personalCategoryId, "UPSERT", iso(now.plusSeconds(1)),
                        map("transactionType", "expense", "name", "合法分类", "iconKey", "food", "sortOrder", 0, "isArchived", false))));

        assertEquals("REJECTED", JsonPath.read(response, "$.data.results[0].status"));
        assertEquals("BOOK_ACCESS_REVOKED", JsonPath.read(response, "$.data.results[0].errorCode"));
        assertEquals("APPLIED", JsonPath.read(response, "$.data.results[1].status"));
        assertEquals(2, ((Number) JsonPath.read(response, "$.data.results[1].seq")).intValue());
        Map<String, Object> latestSeqs = JsonPath.read(response, "$.data.bookLatestSeqs");
        assertFalse(latestSeqs.containsKey(sharedBookId.toString()));
        assertEquals(2L, ((Number) latestSeqs.get(personalBookId.toString())).longValue());
        assertEquals(0, queryInt("SELECT COUNT(*) FROM categories WHERE account_book_id = ?", sharedBookId));
        assertEquals(1, queryInt("SELECT COUNT(*) FROM categories WHERE account_book_id = ? AND id = ?", personalBookId, personalCategoryId));
        assertEquals(0, queryInt("SELECT COUNT(*) FROM sync_client_operations WHERE user_id = ? AND client_op_id = 'op-shared-b'", member.userId()));
        assertEquals(2, queryInt("SELECT COUNT(*) FROM account_book_events WHERE account_book_id = ?", personalBookId));
        assertEquals(2L, queryLong("SELECT next_seq FROM account_book_event_cursor WHERE account_book_id = ?", personalBookId));
        assertEquals(0, queryInt("SELECT COUNT(*) FROM account_book_events WHERE account_book_id = ?", sharedBookId));
    }

    /**
     * 场景 4：非法金额与超长备注被拒绝且不写入幂等表，同批合法账单正常落库
     */
    @Test
    void shouldRejectInvalidAmountAndOverlongRemark() throws Exception {
        TestUser user = createUser("sync-validation@example.com");
        UUID bookId = UuidV7Utils.nextId();
        OffsetDateTime now = nowUtc();
        String claimResponse = push(user.token(), List.of(
                op("op-claim-v", bookId, "account_book", bookId, "UPSERT", iso(now), map("name", "校验账本"))));
        assertEquals("APPLIED", JsonPath.read(claimResponse, "$.data.results[0].status"));

        UUID zeroBillId = UuidV7Utils.nextId();
        UUID overflowBillId = UuidV7Utils.nextId();
        UUID longRemarkBillId = UuidV7Utils.nextId();
        UUID validBillId = UuidV7Utils.nextId();
        String response = push(user.token(), List.of(
                op("bad-zero", bookId, "bill", zeroBillId, "UPSERT", iso(now.plusSeconds(1)),
                        map("transactionType", "expense", "amountCents", 0L, "occurredAt", "2026-12-01T10:00:00Z", "source", "manual")),
                op("bad-overflow", bookId, "bill", overflowBillId, "UPSERT", iso(now.plusSeconds(1)),
                        map("transactionType", "expense", "amountCents", 100_000_000_000L, "occurredAt", "2026-12-01T10:00:00Z", "source", "manual")),
                op("bad-remark", bookId, "bill", longRemarkBillId, "UPSERT", iso(now.plusSeconds(1)),
                        map("transactionType", "expense", "amountCents", 1000L, "occurredAt", "2026-12-01T10:00:00Z", "source", "manual", "remark", "😀".repeat(513))),
                op("good-bill", bookId, "bill", validBillId, "UPSERT", iso(now.plusSeconds(1)),
                        map("transactionType", "expense", "amountCents", 2000L, "occurredAt", "2026-12-01T10:00:00Z", "source", "manual", "remark", "合法备注"))));

        for (int index = 0; index < 3; index++) {
            assertEquals("REJECTED", JsonPath.read(response, "$.data.results[" + index + "].status"));
            assertEquals("VALIDATION_ERROR", JsonPath.read(response, "$.data.results[" + index + "].errorCode"));
        }
        assertEquals("APPLIED", JsonPath.read(response, "$.data.results[3].status"));
        assertEquals(2, ((Number) JsonPath.read(response, "$.data.results[3].seq")).intValue());
        assertEquals(1, queryInt("SELECT COUNT(*) FROM bills WHERE account_book_id = ?", bookId));
        assertEquals(validBillId, queryUuid("SELECT id FROM bills WHERE account_book_id = ?", bookId));
        assertEquals(0, queryInt("SELECT COUNT(*) FROM sync_client_operations WHERE user_id = ? AND client_op_id IN ('bad-zero', 'bad-overflow', 'bad-remark')", user.userId()));
        assertEquals(1, queryInt("SELECT COUNT(*) FROM sync_client_operations WHERE user_id = ? AND client_op_id = 'good-bill'", user.userId()));
        assertEquals(2, queryInt("SELECT COUNT(*) FROM account_book_events WHERE account_book_id = ?", bookId));
    }

    /**
     * 场景 5：旧时间戳写入被 LWW 忽略且不覆盖云端较新版本，超前一年时钟被钳制但 occurred_at 保持原值
     */
    @Test
    void shouldIgnoreStaleWritesAndClampFutureClock() throws Exception {
        TestUser user = createUser("sync-clock@example.com");
        UUID bookId = UuidV7Utils.nextId();
        OffsetDateTime base = nowUtc();
        push(user.token(), List.of(
                op("op-claim-c", bookId, "account_book", bookId, "UPSERT", iso(base), map("name", "时钟账本"))));

        UUID billId = UuidV7Utils.nextId();
        OffsetDateTime initialUpdatedAt = base.minusMinutes(2);
        String firstBillResponse = push(user.token(), List.of(
                op("op-bill-initial", bookId, "bill", billId, "UPSERT", iso(initialUpdatedAt),
                        map("transactionType", "expense", "amountCents", 1000L, "occurredAt", "2026-01-15T08:30:00Z", "source", "manual"))));
        assertEquals("APPLIED", JsonPath.read(firstBillResponse, "$.data.results[0].status"));

        String staleResponse = push(user.token(), List.of(
                op("op-bill-stale", bookId, "bill", billId, "UPSERT", iso(base.minusMinutes(10)),
                        map("transactionType", "expense", "amountCents", 2000L, "occurredAt", "2026-01-15T08:30:00Z", "source", "manual"))));
        assertEquals("IGNORED_STALE", JsonPath.read(staleResponse, "$.data.results[0].status"));
        assertEquals(1000L, queryLong("SELECT amount_cents FROM bills WHERE id = ?", billId));
        assertEquals(initialUpdatedAt.toInstant(), queryInstant("SELECT updated_at FROM bills WHERE id = ?", billId));
        assertEquals(2, queryInt("SELECT COUNT(*) FROM account_book_events WHERE account_book_id = ?", bookId));
        assertEquals(2L, queryLong("SELECT next_seq FROM account_book_event_cursor WHERE account_book_id = ?", bookId));

        UUID futureBillId = UuidV7Utils.nextId();
        OffsetDateTime futureClientUpdatedAt = base.plusYears(1);
        Instant beforePush = Instant.now().minusSeconds(2);
        String futureResponse = push(user.token(), List.of(
                op("op-bill-future", bookId, "bill", futureBillId, "UPSERT", iso(futureClientUpdatedAt),
                        map("transactionType", "expense", "amountCents", 3000L, "occurredAt", "2025-05-01T12:00:00Z", "source", "manual"))));
        Instant afterPush = Instant.now().plusSeconds(2);
        assertEquals("APPLIED", JsonPath.read(futureResponse, "$.data.results[0].status"));
        Instant storedUpdatedAt = queryInstant("SELECT updated_at FROM bills WHERE id = ?", futureBillId);
        assertFalse(storedUpdatedAt.isBefore(beforePush), "超前客户端时钟应被钳制到服务端当前时间附近");
        assertFalse(storedUpdatedAt.isAfter(afterPush), "超前客户端时钟不应写入未来一年时间");
        assertTrue(storedUpdatedAt.isBefore(futureClientUpdatedAt.toInstant().minusSeconds(60)));
        assertEquals(Instant.parse("2025-05-01T12:00:00Z"), queryInstant("SELECT occurred_at FROM bills WHERE id = ?", futureBillId));
    }

    /**
     * 场景 6：双端离线同月预算按 (account_book_id, budget_scope_key) LWW 收敛，保留既有胜出主键
     */
    @Test
    void shouldMergeSameMonthBudgetByBusinessKeyLww() throws Exception {
        TestUser user = createUser("sync-budget@example.com");
        UUID bookId = UuidV7Utils.nextId();
        OffsetDateTime base = nowUtc();
        push(user.token(), List.of(
                op("op-claim-b", bookId, "account_book", bookId, "UPSERT", iso(base), map("name", "预算合并账本"))));

        UUID budgetIdA = UuidV7Utils.nextId();
        UUID budgetIdB = UuidV7Utils.nextId();
        UUID budgetIdC = UuidV7Utils.nextId();
        String firstResponse = push(user.token(), List.of(
                op("budget-a", bookId, "budget", budgetIdA, "UPSERT", iso(base.minusMinutes(5)),
                        map("budgetScopeKey", "2026-12", "amountCents", 100000L))));
        assertEquals("APPLIED", JsonPath.read(firstResponse, "$.data.results[0].status"));
        assertEquals(budgetIdA.toString(), JsonPath.read(firstResponse, "$.data.results[0].resolvedEntityId"));

        String secondResponse = push(user.token(), List.of(
                op("budget-b", bookId, "budget", budgetIdB, "UPSERT", iso(base.minusMinutes(1)),
                        map("budgetScopeKey", "2026-12", "amountCents", 200000L))));
        assertEquals("APPLIED", JsonPath.read(secondResponse, "$.data.results[0].status"));
        assertEquals(budgetIdA.toString(), JsonPath.read(secondResponse, "$.data.results[0].resolvedEntityId"));
        assertEquals(1, queryInt("SELECT COUNT(*) FROM budgets WHERE account_book_id = ? AND budget_scope_key = '2026-12'", bookId));
        assertEquals(budgetIdA, queryUuid("SELECT id FROM budgets WHERE account_book_id = ? AND budget_scope_key = '2026-12'", bookId));
        assertEquals(200000L, queryLong("SELECT amount_cents FROM budgets WHERE account_book_id = ? AND budget_scope_key = '2026-12'", bookId));
        assertEquals(budgetIdA, queryUuid("SELECT entity_id FROM account_book_events WHERE account_book_id = ? AND seq = 3", bookId));

        String thirdResponse = push(user.token(), List.of(
                op("budget-c", bookId, "budget", budgetIdC, "UPSERT", iso(base.minusMinutes(3)),
                        map("budgetScopeKey", "2026-12", "amountCents", 300000L))));
        assertEquals("IGNORED_STALE", JsonPath.read(thirdResponse, "$.data.results[0].status"));
        assertEquals(1, queryInt("SELECT COUNT(*) FROM budgets WHERE account_book_id = ? AND budget_scope_key = '2026-12'", bookId));
        assertEquals(200000L, queryLong("SELECT amount_cents FROM budgets WHERE account_book_id = ? AND budget_scope_key = '2026-12'", bookId));
        assertEquals(3, queryInt("SELECT COUNT(*) FROM account_book_events WHERE account_book_id = ?", bookId));
        assertEquals(3L, queryLong("SELECT next_seq FROM account_book_event_cursor WHERE account_book_id = ?", bookId));
    }

    /**
     * 场景 7：IMPORT_BATCH_ROLLBACK 同事务原子软删批次账单、回写 rolled_back_at 并仅追加单条撤销事件
     */
    @Test
    void shouldRollbackImportBatchAtomically() throws Exception {
        TestUser user = createUser("sync-rollback@example.com");
        UUID bookId = UuidV7Utils.nextId();
        OffsetDateTime base = nowUtc();
        push(user.token(), List.of(
                op("op-claim-r", bookId, "account_book", bookId, "UPSERT", iso(base), map("name", "撤销账本"))));

        UUID batchId = UuidV7Utils.nextId();
        UUID importedBill1Id = UuidV7Utils.nextId();
        UUID importedBill2Id = UuidV7Utils.nextId();
        UUID manualBillId = UuidV7Utils.nextId();
        String importResponse = push(user.token(), List.of(
                op("rb-batch", bookId, "import_batch", batchId, "UPSERT", iso(base.minusMinutes(2)),
                        map("source", "import_xiaomi", "fileName", "mi.csv", "importedCount", 2, "skippedCount", 0)),
                op("rb-bill-1", bookId, "bill", importedBill1Id, "UPSERT", iso(base.minusMinutes(2)),
                        map("transactionType", "expense", "amountCents", 1001L, "occurredAt", "2026-11-01T09:00:00Z", "source", "import_xiaomi", "importBatchId", batchId.toString())),
                op("rb-bill-2", bookId, "bill", importedBill2Id, "UPSERT", iso(base.minusMinutes(2)),
                        map("transactionType", "expense", "amountCents", 1002L, "occurredAt", "2026-11-02T09:00:00Z", "source", "import_xiaomi", "importBatchId", batchId.toString())),
                op("rb-manual", bookId, "bill", manualBillId, "UPSERT", iso(base.minusMinutes(2)),
                        map("transactionType", "expense", "amountCents", 1003L, "occurredAt", "2026-11-03T09:00:00Z", "source", "manual"))));
        for (int index = 0; index < 4; index++) {
            assertEquals("APPLIED", JsonPath.read(importResponse, "$.data.results[" + index + "].status"));
        }

        String rollbackResponse = push(user.token(), List.of(
                op("rb-rollback", bookId, "import_batch", batchId, "IMPORT_BATCH_ROLLBACK", iso(base), map())));
        assertEquals("APPLIED", JsonPath.read(rollbackResponse, "$.data.results[0].status"));
        assertEquals(batchId.toString(), JsonPath.read(rollbackResponse, "$.data.results[0].resolvedEntityId"));
        assertEquals(6, ((Number) JsonPath.read(rollbackResponse, "$.data.results[0].seq")).intValue());

        assertEquals(1, queryInt("SELECT COUNT(*) FROM bills WHERE id = ? AND deleted_at IS NOT NULL", importedBill1Id));
        assertEquals(1, queryInt("SELECT COUNT(*) FROM bills WHERE id = ? AND deleted_at IS NOT NULL", importedBill2Id));
        assertEquals(1, queryInt("SELECT COUNT(*) FROM bills WHERE id = ? AND deleted_at IS NULL", manualBillId));
        assertEquals(1, queryInt("SELECT COUNT(*) FROM import_batches WHERE id = ? AND rolled_back_at IS NOT NULL", batchId));
        assertEquals(1, queryInt("SELECT COUNT(*) FROM account_book_events WHERE account_book_id = ? AND op_type = 'IMPORT_BATCH_ROLLBACK'", bookId));
        assertEquals(batchId, queryUuid("SELECT entity_id FROM account_book_events WHERE account_book_id = ? AND op_type = 'IMPORT_BATCH_ROLLBACK'", bookId));
        String rollbackPayload = queryString("SELECT payload_json FROM account_book_events WHERE account_book_id = ? AND op_type = 'IMPORT_BATCH_ROLLBACK'", bookId);
        assertTrue(rollbackPayload.contains("\"affectedBillCount\":2"));
        assertEquals(6, queryInt("SELECT COUNT(*) FROM account_book_events WHERE account_book_id = ?", bookId));
    }

    /**
     * 场景 8：同账本两个不同 UUIDv7 的同名分类均成功共存，无 Authorization 请求返回 401
     */
    @Test
    void shouldAllowSameNameEntitiesAndRejectUnauthenticated() throws Exception {
        TestUser user = createUser("sync-same-name@example.com");
        UUID bookId = UuidV7Utils.nextId();
        OffsetDateTime now = nowUtc();
        push(user.token(), List.of(
                op("op-claim-s", bookId, "account_book", bookId, "UPSERT", iso(now), map("name", "同名账本"))));

        UUID firstCategoryId = UuidV7Utils.nextId();
        UUID secondCategoryId = UuidV7Utils.nextId();
        String sameNameResponse = push(user.token(), List.of(
                op("same-name-1", bookId, "category", firstCategoryId, "UPSERT", iso(now.plusSeconds(1)),
                        map("transactionType", "expense", "name", "餐饮", "iconKey", "food", "sortOrder", 0, "isArchived", false)),
                op("same-name-2", bookId, "category", secondCategoryId, "UPSERT", iso(now.plusSeconds(1)),
                        map("transactionType", "expense", "name", "餐饮", "iconKey", "food", "sortOrder", 1, "isArchived", false))));
        assertEquals("APPLIED", JsonPath.read(sameNameResponse, "$.data.results[0].status"));
        assertEquals("APPLIED", JsonPath.read(sameNameResponse, "$.data.results[1].status"));
        assertEquals(2, queryInt("SELECT COUNT(*) FROM categories WHERE account_book_id = ? AND name = '餐饮' AND deleted_at IS NULL", bookId));

        List<Map<String, Object>> unauthOperations = List.of(
                op("unauth-op", bookId, "category", UuidV7Utils.nextId(), "UPSERT", iso(now),
                        map("transactionType", "expense", "name", "未登录分类", "iconKey", "food", "sortOrder", 0, "isArchived", false)));
        mockMvc.perform(post("/api/v1/sync/push")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(buildRequestBody(unauthOperations).getBytes(StandardCharsets.UTF_8)))
                .andExpect(status().isUnauthorized())
                .andExpect(jsonPath("$.code").value("UNAUTHORIZED"));
    }

    /**
     * 场景 9：防止跨账本 entityId 伪造改写、防止越权引用他人媒体资源，并确保共享账本事件快照保留原所有者与类型
     */
    @Test
    void shouldRejectCrossBookSpoofingAndUnauthorizedMediaAndPreserveEventSnapshot() throws Exception {
        TestUser owner = createUser("sync-sec-owner@example.com");
        TestUser admin = createUser("sync-sec-admin@example.com");
        OffsetDateTime now = nowUtc();

        UUID ownerPrivateBookId = UuidV7Utils.nextId();
        UUID sharedBookId = UuidV7Utils.nextId();
        UUID adminBookId = UuidV7Utils.nextId();
        insertBookRow(ownerPrivateBookId, "所有者私有账本", "personal", owner.userId(), now);
        insertMemberRow(ownerPrivateBookId, owner.userId(), "owner", "active", null, now);
        insertBookRow(sharedBookId, "家庭共享账本", "shared", owner.userId(), now);
        insertMemberRow(sharedBookId, owner.userId(), "owner", "active", null, now);
        insertMemberRow(sharedBookId, admin.userId(), "admin", "active", null, now);
        insertBookRow(adminBookId, "管理员自己的账本", "personal", admin.userId(), now);
        insertMemberRow(adminBookId, admin.userId(), "owner", "active", null, now);

        UUID ownerPrivateAssetId = UuidV7Utils.nextId();
        insertMediaAsset(ownerPrivateAssetId, owner.userId(), now);
        UUID adminBillId = UuidV7Utils.nextId();

        // 1) 在 admin 自己的账本桶里伪造 entityId = ownerPrivateBookId 试图篡改他人账本
        // 2) 试图把他人私有媒体设为自己账本的封面与账单附件
        // 3) 合法作为 sharedBook 的 admin 修改共享账本名称，校验事件快照仍保持 ownerUserId = owner 与 type = shared
        String response = push(admin.token(), List.of(
                op("spoof-book-id", adminBookId, "account_book", ownerPrivateBookId, "UPSERT", iso(now.plusSeconds(1)),
                        map("name", "被篡改的账本")),
                op("unauth-cover", adminBookId, "account_book", adminBookId, "UPSERT", iso(now.plusSeconds(2)),
                        map("name", "换封面", "coverAssetId", ownerPrivateAssetId.toString())),
                op("valid-admin-bill", adminBookId, "bill", adminBillId, "UPSERT", iso(now.plusSeconds(3)),
                        map("transactionType", "expense", "amountCents", 1200, "occurredAt", iso(now))),
                op("unauth-attachment", adminBookId, "bill_attachment", UuidV7Utils.nextId(), "UPSERT", iso(now.plusSeconds(4)),
                        map("billId", adminBillId.toString(), "assetId", ownerPrivateAssetId.toString(), "sortOrder", 0)),
                op("admin-rename-shared", sharedBookId, "account_book", sharedBookId, "UPSERT", iso(now.plusSeconds(5)),
                        map("name", "家庭共享账本-已改名"))));

        assertEquals("REJECTED", JsonPath.read(response, "$.data.results[0].status"));
        assertEquals("VALIDATION_ERROR", JsonPath.read(response, "$.data.results[0].errorCode"));
        assertEquals("REJECTED", JsonPath.read(response, "$.data.results[1].status"));
        assertEquals("FORBIDDEN", JsonPath.read(response, "$.data.results[1].errorCode"));
        assertEquals("APPLIED", JsonPath.read(response, "$.data.results[2].status"));
        assertEquals("REJECTED", JsonPath.read(response, "$.data.results[3].status"));
        assertEquals("FORBIDDEN", JsonPath.read(response, "$.data.results[3].errorCode"));
        assertEquals("APPLIED", JsonPath.read(response, "$.data.results[4].status"));

        assertEquals("所有者私有账本", queryString("SELECT name FROM account_books WHERE id = ?", ownerPrivateBookId));
        String sharedEventPayload = queryString("SELECT payload_json FROM account_book_events WHERE account_book_id = ? AND entity_type = 'account_book'", sharedBookId);
        assertEquals(owner.userId().toString(), JsonPath.read(sharedEventPayload, "$.ownerUserId"));
        assertEquals("shared", JsonPath.read(sharedEventPayload, "$.type"));
        assertEquals("家庭共享账本-已改名", JsonPath.read(sharedEventPayload, "$.name"));
    }

    /**
     * 向测试库写入活跃用户并签发对应令牌
     *
     * @param email 用户邮箱
     * @return 新用户 ID 与无状态令牌视图
     */
    private TestUser createUser(String email) throws SQLException {
        UUID userId = UuidV7Utils.nextId();
        OffsetDateTime now = nowUtc();
        String nickname = email.substring(0, email.indexOf('@'));
        try (Connection connection = dataSource.getConnection();
             PreparedStatement ps = connection.prepareStatement("""
                     INSERT INTO users (id, username, email, password_hash, nickname, bio, gender, avatar_asset_id,
                                        token_version, status, created_at, updated_at)
                     VALUES (?, NULL, ?, NULL, ?, NULL, 'unspecified', NULL, 1, 'active', ?, ?)
                     """)) {
            connection.setAutoCommit(true);
            ps.setObject(1, userId);
            ps.setString(2, email);
            ps.setString(3, nickname);
            ps.setTimestamp(4, Timestamp.from(now.toInstant()));
            ps.setTimestamp(5, Timestamp.from(now.toInstant()));
            assertEquals(1, ps.executeUpdate());
        }
        String token = authTokenService.issueToken(userId, 1);
        return new TestUser(userId, token);
    }

    /**
     * 写入未软删的测试媒体资源占位记录
     *
     * @param assetId 媒体资源 ID
     * @param ownerUserId 所有者用户 ID
     * @param now 创建时间
     */
    private void insertMediaAsset(UUID assetId, UUID ownerUserId, OffsetDateTime now) throws SQLException {
        try (Connection connection = dataSource.getConnection();
             PreparedStatement ps = connection.prepareStatement("""
                     INSERT INTO media_assets (id, owner_user_id, account_book_id, usage_type, sha256, storage_key,
                                               mime_type, size_bytes, created_at)
                     VALUES (?, ?, NULL, 'bill_attachment', ?, ?, 'image/webp', 1024, ?)
                     """)) {
            connection.setAutoCommit(true);
            ps.setObject(1, assetId);
            ps.setObject(2, ownerUserId);
            ps.setString(3, "c".repeat(64));
            ps.setString(4, "bill_attachment/2026-12/" + assetId + ".webp");
            ps.setTimestamp(5, Timestamp.from(now.toInstant()));
            assertEquals(1, ps.executeUpdate());
        }
    }

    /**
     * 写入测试账本行（用于构造已存在共享账本夹具）
     *
     * @param bookId 账本 ID
     * @param name 账本名称
     * @param type 账本类型
     * @param ownerUserId 所有者用户 ID
     * @param now 创建与更新时间
     */
    private void insertBookRow(UUID bookId, String name, String type, UUID ownerUserId, OffsetDateTime now) throws SQLException {
        try (Connection connection = dataSource.getConnection();
             PreparedStatement ps = connection.prepareStatement("""
                     INSERT INTO account_books (id, name, type, owner_user_id, sort_order, created_at, updated_at)
                     VALUES (?, ?, ?, ?, 0, ?, ?)
                     """)) {
            connection.setAutoCommit(true);
            ps.setObject(1, bookId);
            ps.setString(2, name);
            ps.setString(3, type);
            ps.setObject(4, ownerUserId);
            ps.setTimestamp(5, Timestamp.from(now.toInstant()));
            ps.setTimestamp(6, Timestamp.from(now.toInstant()));
            assertEquals(1, ps.executeUpdate());
        }
    }

    /**
     * 写入账本成员关系测试记录
     *
     * @param bookId 账本 ID
     * @param userId 用户 ID
     * @param role 角色
     * @param status 状态
     * @param removeReason 移出原因，可为 null
     * @param now 时间
     */
    private void insertMemberRow(UUID bookId, UUID userId, String role, String status, String removeReason, OffsetDateTime now) throws SQLException {
        try (Connection connection = dataSource.getConnection();
             PreparedStatement ps = connection.prepareStatement("""
                     INSERT INTO account_book_members (id, account_book_id, user_id, role, member_nickname, status,
                                                       joined_at, remove_reason, updated_at)
                     VALUES (?, ?, ?, ?, NULL, ?, ?, ?, ?)
                     """)) {
            connection.setAutoCommit(true);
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
     * 通过 MockMvc 调用批量同步推送接口并返回响应 JSON 字符串
     *
     * @param token 无状态 JWT
     * @param operations 同步操作列表
     * @return 响应 JSON 字符串
     */
    private String push(String token, List<Map<String, Object>> operations) throws Exception {
        MvcResult result = mockMvc.perform(post("/api/v1/sync/push")
                        .header(HttpHeaders.AUTHORIZATION, "Bearer " + token)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(buildRequestBody(operations).getBytes(StandardCharsets.UTF_8)))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.code").value("OK"))
                .andReturn();
        return result.getResponse().getContentAsString(StandardCharsets.UTF_8);
    }

    /**
     * 构造批量推送请求体 JSON 字符串
     *
     * @param operations 同步操作列表
     * @return 请求体 JSON 字符串
     */
    private String buildRequestBody(List<Map<String, Object>> operations) {
        return objectMapper.writeValueAsString(map("operations", operations));
    }

    /**
     * 构造单条同步操作请求映射
     *
     * @param clientOpId 客户端幂等操作 ID
     * @param bookId 目标账本 ID
     * @param entityType 实体类型协议字符串
     * @param entityId 实体 ID
     * @param opType 操作类型协议字符串
     * @param clientUpdatedAt 客户端更新时间 ISO 字符串
     * @param payload 实体载荷映射
     * @return 同步操作请求映射
     */
    private Map<String, Object> op(String clientOpId, UUID bookId, String entityType, UUID entityId, String opType, String clientUpdatedAt, Map<String, Object> payload) {
        return map("clientOpId", clientOpId, "accountBookId", bookId.toString(), "entityType", entityType, "entityId", entityId.toString(),
                "opType", opType, "clientUpdatedAt", clientUpdatedAt, "payload", payload);
    }

    /**
     * 构造允许 null 值的顺序 Map
     *
     * @param keyValues 交替排列的键与值
     * @return 顺序 Map
     */
    private Map<String, Object> map(Object... keyValues) {
        Map<String, Object> result = new LinkedHashMap<>();
        for (int index = 0; index < keyValues.length; index += 2) {
            result.put((String) keyValues[index], keyValues[index + 1]);
        }
        return result;
    }

    /**
     * 获取当前 UTC 微秒精度时间
     *
     * @return 截断到微秒的 UTC 时间
     */
    private OffsetDateTime nowUtc() {
        return OffsetDateTime.now(ZoneOffset.UTC).truncatedTo(ChronoUnit.MICROS);
    }

    /**
     * 将时间格式化为 ISO-8601 偏移时间字符串
     *
     * @param value UTC 时间
     * @return ISO-8601 字符串
     */
    private String iso(OffsetDateTime value) {
        return value.toString();
    }

    /**
     * 执行单值整型查询
     *
     * @param sql 查询 SQL
     * @param params 绑定参数
     * @return 第一列整数值
     */
    private int queryInt(String sql, Object... params) throws SQLException {
        try (Connection connection = dataSource.getConnection(); PreparedStatement ps = connection.prepareStatement(sql)) {
            bindParams(ps, params);
            try (ResultSet rs = ps.executeQuery()) {
                assertTrue(rs.next(), "查询应返回至少一行: " + sql);
                return rs.getInt(1);
            }
        }
    }

    /**
     * 执行单值长整型查询
     *
     * @param sql 查询 SQL
     * @param params 绑定参数
     * @return 第一列长整数值
     */
    private long queryLong(String sql, Object... params) throws SQLException {
        try (Connection connection = dataSource.getConnection(); PreparedStatement ps = connection.prepareStatement(sql)) {
            bindParams(ps, params);
            try (ResultSet rs = ps.executeQuery()) {
                assertTrue(rs.next(), "查询应返回至少一行: " + sql);
                return rs.getLong(1);
            }
        }
    }

    /**
     * 执行单值字符串查询
     *
     * @param sql 查询 SQL
     * @param params 绑定参数
     * @return 第一列字符串值
     */
    private String queryString(String sql, Object... params) throws SQLException {
        try (Connection connection = dataSource.getConnection(); PreparedStatement ps = connection.prepareStatement(sql)) {
            bindParams(ps, params);
            try (ResultSet rs = ps.executeQuery()) {
                assertTrue(rs.next(), "查询应返回至少一行: " + sql);
                return rs.getString(1);
            }
        }
    }

    /**
     * 执行单值 UUID 查询
     *
     * @param sql 查询 SQL
     * @param params 绑定参数
     * @return 第一列 UUID 值
     */
    private UUID queryUuid(String sql, Object... params) throws SQLException {
        try (Connection connection = dataSource.getConnection(); PreparedStatement ps = connection.prepareStatement(sql)) {
            bindParams(ps, params);
            try (ResultSet rs = ps.executeQuery()) {
                assertTrue(rs.next(), "查询应返回至少一行: " + sql);
                return rs.getObject(1, UUID.class);
            }
        }
    }

    /**
     * 执行单值时间戳查询并返回 UTC 瞬时时间
     *
     * @param sql 查询 SQL
     * @param params 绑定参数
     * @return 第一列 Instant 值
     */
    private Instant queryInstant(String sql, Object... params) throws SQLException {
        try (Connection connection = dataSource.getConnection(); PreparedStatement ps = connection.prepareStatement(sql)) {
            bindParams(ps, params);
            try (ResultSet rs = ps.executeQuery()) {
                assertTrue(rs.next(), "查询应返回至少一行: " + sql);
                Timestamp timestamp = rs.getTimestamp(1);
                assertNotNull(timestamp);
                return timestamp.toInstant();
            }
        }
    }

    /**
     * 绑定 SQL 预编译参数
     *
     * @param ps 预编译语句
     * @param params 参数数组
     */
    private void bindParams(PreparedStatement ps, Object... params) throws SQLException {
        for (int index = 0; index < params.length; index++) {
            Object param = params[index];
            int parameterIndex = index + 1;
            if (param == null) {
                ps.setObject(parameterIndex, null);
            } else if (param instanceof UUID uuid) {
                ps.setObject(parameterIndex, uuid);
            } else if (param instanceof OffsetDateTime time) {
                ps.setTimestamp(parameterIndex, Timestamp.from(time.toInstant()));
            } else if (param instanceof Long longValue) {
                ps.setLong(parameterIndex, longValue);
            } else if (param instanceof Integer intValue) {
                ps.setInt(parameterIndex, intValue);
            } else {
                ps.setObject(parameterIndex, param);
            }
        }
    }

    /**
     * 测试用户与已签发令牌视图
     *
     * @param userId 用户 ID
     * @param token 无状态 JWT
     */
    private record TestUser(UUID userId, String token) {
    }
}
