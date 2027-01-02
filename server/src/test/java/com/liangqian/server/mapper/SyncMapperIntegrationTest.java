package com.liangqian.server.mapper;

import com.liangqian.server.pojo.entity.AccountBook;
import com.liangqian.server.pojo.entity.AccountBookEvent;
import com.liangqian.server.pojo.entity.AccountBookEventCursor;
import com.liangqian.server.pojo.entity.Bill;
import com.liangqian.server.pojo.entity.BillAttachment;
import com.liangqian.server.pojo.entity.Budget;
import com.liangqian.server.pojo.entity.Category;
import com.liangqian.server.pojo.entity.ImportBatch;
import com.liangqian.server.pojo.entity.PaymentMethod;
import com.liangqian.server.pojo.entity.SyncClientOperation;
import com.liangqian.server.pojo.enums.BillSource;
import com.liangqian.server.pojo.enums.BookType;
import com.liangqian.server.pojo.enums.SyncEntityType;
import com.liangqian.server.pojo.enums.SyncOpType;
import com.liangqian.server.pojo.enums.TransactionType;
import com.liangqian.server.utils.UuidV7Utils;
import com.mybatisflex.core.query.QueryWrapper;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.test.context.ActiveProfiles;

import javax.sql.DataSource;
import java.sql.Connection;
import java.sql.PreparedStatement;
import java.sql.SQLException;
import java.sql.Timestamp;
import java.time.OffsetDateTime;
import java.time.ZoneOffset;
import java.time.temporal.ChronoUnit;
import java.util.ArrayList;
import java.util.Collections;
import java.util.List;
import java.util.Random;
import java.util.UUID;
import java.util.concurrent.Callable;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.Future;
import java.util.concurrent.TimeUnit;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertNotNull;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.junit.jupiter.api.Assertions.assertTrue;

/**
 * 7 类同步实体 Mapper 与同步基础设施 PG17 集成测试
 * <p>
 * 基于真实 PostgreSQL 17 覆盖全字段可空插入与 LWW 更新、旧时间戳忽略、软删除墓碑防复活、
 * 离线同名实体共存、预算业务唯一键合并与重新启用、跨账本隔离、导入批次原子撤销、
 * 幂等操作记录、事件游标水位，以及多线程并发游标分配与并发 LWW 收敛。
 */
@SpringBootTest
@ActiveProfiles("test")
class SyncMapperIntegrationTest {

    @Autowired
    private DataSource dataSource;

    @Autowired
    private AccountBookMapper accountBookMapper;

    @Autowired
    private CategoryMapper categoryMapper;

    @Autowired
    private PaymentMethodMapper paymentMethodMapper;

    @Autowired
    private ImportBatchMapper importBatchMapper;

    @Autowired
    private BillMapper billMapper;

    @Autowired
    private BudgetMapper budgetMapper;

    @Autowired
    private BillAttachmentMapper billAttachmentMapper;

    @Autowired
    private AccountBookEventCursorMapper cursorMapper;

    @Autowired
    private AccountBookEventMapper eventMapper;

    @Autowired
    private SyncClientOperationMapper syncClientOperationMapper;

    /**
     * 本次测试创建的账本级数据，用于用例结束后清理
     */
    private final List<UUID> createdBookIds = new ArrayList<>();

    /**
     * 本次测试创建的用户/幂等维度数据，用于用例结束后清理
     */
    private final List<UUID> createdUserIds = new ArrayList<>();

    /**
     * 清理当前用例创建的账本、关联业务数据、媒体占位与幂等操作记录
     */
    @AfterEach
    void cleanUp() throws SQLException {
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
            deleteByUuidList(connection, "UPDATE account_books SET cover_asset_id = NULL WHERE id = ANY (?)", createdBookIds);
            deleteByUuidList(connection, "DELETE FROM media_assets WHERE account_book_id = ANY (?)", createdBookIds);
            deleteByUuidList(connection, "DELETE FROM account_books WHERE id = ANY (?)", createdBookIds);
            deleteByUuidList(connection, "DELETE FROM sync_client_operations WHERE user_id = ANY (?)", createdUserIds);
            deleteByUuidList(connection, "DELETE FROM users WHERE id = ANY (?)", createdUserIds);
        }
        createdBookIds.clear();
        createdUserIds.clear();
    }

    /**
     * 验证 7 类同步实体可空字段全空插入、较新时间戳 LWW 更新生效且旧时间戳被忽略
     */
    @Test
    void shouldUpsertAllSevenSyncEntitiesWithNullableFieldsAndApplyNewerLwwUpdate() {
        OffsetDateTime base = nowMicros();
        OffsetDateTime createdAt = base.minusMinutes(10);
        OffsetDateTime initialUpdatedAt = base.minusMinutes(5);
        OffsetDateTime newerUpdatedAt = base.minusMinutes(1);
        OffsetDateTime staleUpdatedAt = base.minusMinutes(6);

        UUID ownerUserId = UuidV7Utils.nextId();
        UUID bookId = UuidV7Utils.nextId();
        createdBookIds.add(bookId);
        AccountBook initialBook = AccountBook.builder()
                .id(bookId)
                .name("初始账本")
                .description(null)
                .coverAssetId(null)
                .type(BookType.PERSONAL)
                .ownerUserId(ownerUserId)
                .sortOrder(0)
                .createdAt(createdAt)
                .updatedAt(initialUpdatedAt)
                .deletedAt(null)
                .build();
        assertEquals(1, accountBookMapper.upsertLww(initialBook));
        AccountBook loadedBook = accountBookMapper.selectOneById(bookId);
        assertNotNull(loadedBook);
        assertEquals("初始账本", loadedBook.getName());
        assertNull(loadedBook.getDescription());
        assertNull(loadedBook.getCoverAssetId());
        assertNull(loadedBook.getDeletedAt());

        UUID coverAssetId = createMediaAsset(bookId, createdAt);
        AccountBook updatedBook = AccountBook.builder()
                .id(bookId)
                .name("更新后的账本")
                .description("更新后的简介")
                .coverAssetId(coverAssetId)
                .type(BookType.SHARED)
                .ownerUserId(UuidV7Utils.nextId())
                .sortOrder(7)
                .createdAt(createdAt.plusMinutes(2))
                .updatedAt(newerUpdatedAt)
                .deletedAt(null)
                .build();
        assertEquals(1, accountBookMapper.upsertLww(updatedBook));
        loadedBook = accountBookMapper.selectOneById(bookId);
        assertEquals("更新后的账本", loadedBook.getName());
        assertEquals("更新后的简介", loadedBook.getDescription());
        assertEquals(coverAssetId, loadedBook.getCoverAssetId());
        assertEquals(7, loadedBook.getSortOrder());
        assertEquals(newerUpdatedAt.toInstant(), loadedBook.getUpdatedAt().toInstant());
        assertEquals(BookType.PERSONAL, loadedBook.getType(), "同步更新不应覆写账本类型");
        assertEquals(ownerUserId, loadedBook.getOwnerUserId(), "同步更新不应覆写账本所有者");
        assertEquals(createdAt.toInstant(), loadedBook.getCreatedAt().toInstant(), "同步更新不应覆写创建时间");

        AccountBook staleBook = AccountBook.builder()
                .id(bookId)
                .name("过期覆盖")
                .description(null)
                .coverAssetId(null)
                .type(BookType.PERSONAL)
                .ownerUserId(ownerUserId)
                .sortOrder(99)
                .createdAt(createdAt)
                .updatedAt(staleUpdatedAt)
                .deletedAt(null)
                .build();
        assertEquals(0, accountBookMapper.upsertLww(staleBook), "旧时间戳账本写入应被 LWW 忽略");
        assertEquals("更新后的账本", accountBookMapper.selectOneById(bookId).getName());

        UUID categoryId = UuidV7Utils.nextId();
        Category initialCategory = Category.builder()
                .id(categoryId)
                .accountBookId(bookId)
                .transactionType(TransactionType.EXPENSE)
                .name("餐饮")
                .iconKey("food")
                .colorKey(null)
                .sortOrder(1)
                .isArchived(false)
                .createdByUserId(null)
                .createdAt(createdAt)
                .updatedAt(initialUpdatedAt)
                .deletedAt(null)
                .build();
        assertEquals(1, categoryMapper.upsertLww(initialCategory));
        Category loadedCategory = categoryMapper.selectOneById(categoryId);
        assertNotNull(loadedCategory);
        assertEquals("餐饮", loadedCategory.getName());
        assertNull(loadedCategory.getColorKey());
        assertNull(loadedCategory.getCreatedByUserId());
        assertNull(loadedCategory.getDeletedAt());

        Category updatedCategory = Category.builder()
                .id(categoryId)
                .accountBookId(bookId)
                .transactionType(TransactionType.INCOME)
                .name("工资")
                .iconKey("salary")
                .colorKey("emerald")
                .sortOrder(2)
                .isArchived(true)
                .createdByUserId(UuidV7Utils.nextId())
                .createdAt(createdAt.plusMinutes(2))
                .updatedAt(newerUpdatedAt)
                .deletedAt(null)
                .build();
        assertEquals(1, categoryMapper.upsertLww(updatedCategory));
        loadedCategory = categoryMapper.selectOneById(categoryId);
        assertEquals(TransactionType.INCOME, loadedCategory.getTransactionType());
        assertEquals("工资", loadedCategory.getName());
        assertEquals("emerald", loadedCategory.getColorKey());
        assertEquals(2, loadedCategory.getSortOrder());
        assertTrue(loadedCategory.getIsArchived());
        assertNull(loadedCategory.getCreatedByUserId(), "同步更新不应覆写分类创建人");
        assertEquals(createdAt.toInstant(), loadedCategory.getCreatedAt().toInstant());

        Category staleCategory = Category.builder()
                .id(categoryId)
                .accountBookId(bookId)
                .transactionType(TransactionType.EXPENSE)
                .name("过期分类")
                .iconKey("food")
                .sortOrder(9)
                .isArchived(false)
                .createdAt(createdAt)
                .updatedAt(staleUpdatedAt)
                .build();
        assertEquals(0, categoryMapper.upsertLww(staleCategory));
        assertEquals("工资", categoryMapper.selectOneById(categoryId).getName());

        UUID paymentMethodId = UuidV7Utils.nextId();
        PaymentMethod initialPaymentMethod = PaymentMethod.builder()
                .id(paymentMethodId)
                .accountBookId(bookId)
                .name("现金")
                .iconKey("cash")
                .sortOrder(1)
                .isArchived(false)
                .createdByUserId(null)
                .createdAt(createdAt)
                .updatedAt(initialUpdatedAt)
                .deletedAt(null)
                .build();
        assertEquals(1, paymentMethodMapper.upsertLww(initialPaymentMethod));
        PaymentMethod loadedPaymentMethod = paymentMethodMapper.selectOneById(paymentMethodId);
        assertNotNull(loadedPaymentMethod);
        assertNull(loadedPaymentMethod.getCreatedByUserId());
        assertNull(loadedPaymentMethod.getDeletedAt());

        PaymentMethod updatedPaymentMethod = PaymentMethod.builder()
                .id(paymentMethodId)
                .accountBookId(bookId)
                .name("银行卡")
                .iconKey("bank")
                .sortOrder(4)
                .isArchived(true)
                .createdByUserId(UuidV7Utils.nextId())
                .createdAt(createdAt.plusMinutes(2))
                .updatedAt(newerUpdatedAt)
                .deletedAt(null)
                .build();
        assertEquals(1, paymentMethodMapper.upsertLww(updatedPaymentMethod));
        loadedPaymentMethod = paymentMethodMapper.selectOneById(paymentMethodId);
        assertEquals("银行卡", loadedPaymentMethod.getName());
        assertEquals("bank", loadedPaymentMethod.getIconKey());
        assertEquals(4, loadedPaymentMethod.getSortOrder());
        assertTrue(loadedPaymentMethod.getIsArchived());
        assertNull(loadedPaymentMethod.getCreatedByUserId(), "同步更新不应覆写支付方式创建人");
        assertEquals(createdAt.toInstant(), loadedPaymentMethod.getCreatedAt().toInstant());

        PaymentMethod stalePaymentMethod = PaymentMethod.builder()
                .id(paymentMethodId)
                .accountBookId(bookId)
                .name("过期支付方式")
                .iconKey("cash")
                .sortOrder(8)
                .isArchived(false)
                .createdAt(createdAt)
                .updatedAt(staleUpdatedAt)
                .build();
        assertEquals(0, paymentMethodMapper.upsertLww(stalePaymentMethod));
        assertEquals("银行卡", paymentMethodMapper.selectOneById(paymentMethodId).getName());

        UUID importBatchId = UuidV7Utils.nextId();
        ImportBatch initialBatch = ImportBatch.builder()
                .id(importBatchId)
                .accountBookId(bookId)
                .source(BillSource.IMPORT_XIAOMI)
                .fileName("xiaomi.csv")
                .importedCount(10)
                .skippedCount(2)
                .createdByUserId(null)
                .createdAt(createdAt)
                .updatedAt(initialUpdatedAt)
                .rolledBackAt(null)
                .build();
        assertEquals(1, importBatchMapper.upsertLww(initialBatch));
        ImportBatch loadedBatch = importBatchMapper.selectOneById(importBatchId);
        assertNotNull(loadedBatch);
        assertNull(loadedBatch.getCreatedByUserId());
        assertNull(loadedBatch.getRolledBackAt());

        ImportBatch updatedBatch = ImportBatch.builder()
                .id(importBatchId)
                .accountBookId(bookId)
                .source(BillSource.IMPORT_SHARK)
                .fileName("shark.csv")
                .importedCount(20)
                .skippedCount(3)
                .createdByUserId(UuidV7Utils.nextId())
                .createdAt(createdAt.plusMinutes(2))
                .updatedAt(newerUpdatedAt)
                .rolledBackAt(newerUpdatedAt.minusSeconds(30))
                .build();
        assertEquals(1, importBatchMapper.upsertLww(updatedBatch));
        loadedBatch = importBatchMapper.selectOneById(importBatchId);
        assertEquals(BillSource.IMPORT_SHARK, loadedBatch.getSource());
        assertEquals("shark.csv", loadedBatch.getFileName());
        assertEquals(20, loadedBatch.getImportedCount());
        assertEquals(3, loadedBatch.getSkippedCount());
        assertNull(loadedBatch.getCreatedByUserId(), "同步更新不应覆写导入批次创建人");
        assertEquals(createdAt.toInstant(), loadedBatch.getCreatedAt().toInstant());
        assertEquals(newerUpdatedAt.minusSeconds(30).toInstant(), loadedBatch.getRolledBackAt().toInstant());

        ImportBatch staleBatch = ImportBatch.builder()
                .id(importBatchId)
                .accountBookId(bookId)
                .source(BillSource.IMPORT_GENERIC)
                .fileName("stale.csv")
                .importedCount(1)
                .skippedCount(1)
                .createdAt(createdAt)
                .updatedAt(staleUpdatedAt)
                .rolledBackAt(null)
                .build();
        assertEquals(0, importBatchMapper.upsertLww(staleBatch));
        assertEquals("shark.csv", importBatchMapper.selectOneById(importBatchId).getFileName());

        UUID billId = UuidV7Utils.nextId();
        UUID updatedByUserId = UuidV7Utils.nextId();
        OffsetDateTime initialOccurredAt = base.minusDays(2);
        OffsetDateTime updatedOccurredAt = base.minusDays(3);
        Bill initialBill = Bill.builder()
                .id(billId)
                .accountBookId(bookId)
                .transactionType(TransactionType.EXPENSE)
                .amountCents(1500L)
                .occurredAt(initialOccurredAt)
                .categoryId(null)
                .paymentMethodId(null)
                .merchant(null)
                .remark(null)
                .source(BillSource.MANUAL)
                .externalRef(null)
                .dedupHash(null)
                .importBatchId(null)
                .createdByUserId(null)
                .updatedByUserId(null)
                .createdAt(createdAt)
                .updatedAt(initialUpdatedAt)
                .deletedAt(null)
                .build();
        assertEquals(1, billMapper.upsertLww(initialBill));
        Bill loadedBill = billMapper.selectOneById(billId);
        assertNotNull(loadedBill);
        assertNull(loadedBill.getCategoryId());
        assertNull(loadedBill.getPaymentMethodId());
        assertNull(loadedBill.getMerchant());
        assertNull(loadedBill.getRemark());
        assertNull(loadedBill.getExternalRef());
        assertNull(loadedBill.getDedupHash());
        assertNull(loadedBill.getImportBatchId());
        assertNull(loadedBill.getCreatedByUserId());
        assertNull(loadedBill.getUpdatedByUserId());
        assertNull(loadedBill.getDeletedAt());

        String dedupHash = "a".repeat(64);
        Bill updatedBill = Bill.builder()
                .id(billId)
                .accountBookId(bookId)
                .transactionType(TransactionType.INCOME)
                .amountCents(8800L)
                .occurredAt(updatedOccurredAt)
                .categoryId(categoryId)
                .paymentMethodId(paymentMethodId)
                .merchant("星巴克")
                .remark("美式咖啡")
                .source(BillSource.IMPORT_GENERIC)
                .externalRef("EXT-001")
                .dedupHash(dedupHash)
                .importBatchId(importBatchId)
                .createdByUserId(UuidV7Utils.nextId())
                .updatedByUserId(updatedByUserId)
                .createdAt(createdAt.plusMinutes(2))
                .updatedAt(newerUpdatedAt)
                .deletedAt(null)
                .build();
        assertEquals(1, billMapper.upsertLww(updatedBill));
        loadedBill = billMapper.selectOneById(billId);
        assertEquals(TransactionType.INCOME, loadedBill.getTransactionType());
        assertEquals(8800L, loadedBill.getAmountCents());
        assertEquals(updatedOccurredAt.toInstant(), loadedBill.getOccurredAt().toInstant());
        assertEquals(categoryId, loadedBill.getCategoryId());
        assertEquals(paymentMethodId, loadedBill.getPaymentMethodId());
        assertEquals("星巴克", loadedBill.getMerchant());
        assertEquals("美式咖啡", loadedBill.getRemark());
        assertEquals(BillSource.IMPORT_GENERIC, loadedBill.getSource());
        assertEquals("EXT-001", loadedBill.getExternalRef());
        assertEquals(dedupHash, loadedBill.getDedupHash());
        assertEquals(importBatchId, loadedBill.getImportBatchId());
        assertEquals(updatedByUserId, loadedBill.getUpdatedByUserId());
        assertNull(loadedBill.getCreatedByUserId(), "同步更新不应覆写账单记账人");
        assertEquals(createdAt.toInstant(), loadedBill.getCreatedAt().toInstant());

        Bill staleBill = Bill.builder()
                .id(billId)
                .accountBookId(bookId)
                .transactionType(TransactionType.EXPENSE)
                .amountCents(9999L)
                .occurredAt(initialOccurredAt)
                .source(BillSource.MANUAL)
                .createdAt(createdAt)
                .updatedAt(staleUpdatedAt)
                .build();
        assertEquals(0, billMapper.upsertLww(staleBill));
        assertEquals(8800L, billMapper.selectOneById(billId).getAmountCents());

        UUID budgetId = UuidV7Utils.nextId();
        String budgetScopeKey = "2026-12";
        Budget initialBudget = Budget.builder()
                .id(budgetId)
                .accountBookId(bookId)
                .budgetScopeKey(budgetScopeKey)
                .amountCents(50000L)
                .updatedByUserId(null)
                .createdAt(createdAt)
                .updatedAt(initialUpdatedAt)
                .deletedAt(null)
                .build();
        Budget insertedBudget = budgetMapper.upsertLwwReturning(initialBudget);
        assertNotNull(insertedBudget);
        assertEquals(budgetId, insertedBudget.getId());
        assertNull(insertedBudget.getUpdatedByUserId());
        assertNull(insertedBudget.getDeletedAt());

        Budget updatedBudget = Budget.builder()
                .id(budgetId)
                .accountBookId(bookId)
                .budgetScopeKey(budgetScopeKey)
                .amountCents(60000L)
                .updatedByUserId(updatedByUserId)
                .createdAt(createdAt.plusMinutes(2))
                .updatedAt(newerUpdatedAt)
                .deletedAt(null)
                .build();
        Budget mergedBudget = budgetMapper.upsertLwwReturning(updatedBudget);
        assertNotNull(mergedBudget);
        assertEquals(budgetId, mergedBudget.getId());
        assertEquals(60000L, mergedBudget.getAmountCents());
        assertEquals(updatedByUserId, mergedBudget.getUpdatedByUserId());
        assertEquals(newerUpdatedAt.toInstant(), mergedBudget.getUpdatedAt().toInstant());
        assertEquals(createdAt.toInstant(), mergedBudget.getCreatedAt().toInstant(), "预算合并不应覆写创建时间");

        Budget staleBudget = Budget.builder()
                .id(UuidV7Utils.nextId())
                .accountBookId(bookId)
                .budgetScopeKey(budgetScopeKey)
                .amountCents(1L)
                .updatedByUserId(updatedByUserId)
                .createdAt(createdAt)
                .updatedAt(staleUpdatedAt)
                .build();
        assertNull(budgetMapper.upsertLwwReturning(staleBudget), "旧时间戳预算写入应返回 null 并被忽略");
        assertEquals(60000L, budgetMapper.findByBookAndScope(bookId, budgetScopeKey).getAmountCents());

        UUID secondAssetId = createMediaAsset(bookId, createdAt);
        UUID attachmentId = UuidV7Utils.nextId();
        BillAttachment initialAttachment = BillAttachment.builder()
                .id(attachmentId)
                .accountBookId(bookId)
                .billId(billId)
                .assetId(coverAssetId)
                .sortOrder(0)
                .createdAt(createdAt)
                .updatedAt(initialUpdatedAt)
                .deletedAt(null)
                .build();
        assertEquals(1, billAttachmentMapper.upsertLww(initialAttachment));
        BillAttachment loadedAttachment = billAttachmentMapper.selectOneById(attachmentId);
        assertNotNull(loadedAttachment);
        assertNull(loadedAttachment.getDeletedAt());

        BillAttachment updatedAttachment = BillAttachment.builder()
                .id(attachmentId)
                .accountBookId(bookId)
                .billId(billId)
                .assetId(secondAssetId)
                .sortOrder(3)
                .createdAt(createdAt.plusMinutes(2))
                .updatedAt(newerUpdatedAt)
                .deletedAt(null)
                .build();
        assertEquals(1, billAttachmentMapper.upsertLww(updatedAttachment));
        loadedAttachment = billAttachmentMapper.selectOneById(attachmentId);
        assertEquals(secondAssetId, loadedAttachment.getAssetId());
        assertEquals(3, loadedAttachment.getSortOrder());
        assertEquals(newerUpdatedAt.toInstant(), loadedAttachment.getUpdatedAt().toInstant());

        BillAttachment staleAttachment = BillAttachment.builder()
                .id(attachmentId)
                .accountBookId(bookId)
                .billId(billId)
                .assetId(coverAssetId)
                .sortOrder(9)
                .createdAt(createdAt)
                .updatedAt(staleUpdatedAt)
                .build();
        assertEquals(0, billAttachmentMapper.upsertLww(staleAttachment));
        assertEquals(3, billAttachmentMapper.selectOneById(attachmentId).getSortOrder());
    }

    /**
     * 验证 5 类带软删除墓碑的实体现身墓碑后，更新时间戳的普通 UPSERT 无法复活记录
     */
    @Test
    void shouldPreventResurrectionAfterSoftDeleteTombstone() {
        OffsetDateTime base = nowMicros();
        OffsetDateTime t1 = base.minusMinutes(5);
        OffsetDateTime t2 = base.minusMinutes(2);
        OffsetDateTime t3 = base;
        UUID ownerUserId = UuidV7Utils.nextId();
        UUID bookId = createBook("墓碑账本", t1);

        UUID categoryId = UuidV7Utils.nextId();
        assertEquals(1, categoryMapper.upsertLww(Category.builder()
                .id(categoryId).accountBookId(bookId).transactionType(TransactionType.EXPENSE)
                .name("待删分类").iconKey("food").sortOrder(0).isArchived(false)
                .createdAt(t1).updatedAt(t1).build()));
        assertEquals(1, categoryMapper.upsertLww(Category.builder()
                .id(categoryId).accountBookId(bookId).transactionType(TransactionType.EXPENSE)
                .name("待删分类").iconKey("food").sortOrder(0).isArchived(false)
                .createdAt(t1).updatedAt(t2).deletedAt(t2).build()));
        assertEquals(0, categoryMapper.upsertLww(Category.builder()
                .id(categoryId).accountBookId(bookId).transactionType(TransactionType.EXPENSE)
                .name("复活尝试").iconKey("food").sortOrder(9).isArchived(false)
                .createdAt(t1).updatedAt(t3).build()));
        Category loadedCategory = categoryMapper.selectOneById(categoryId);
        assertEquals(t2.toInstant(), loadedCategory.getDeletedAt().toInstant());
        assertEquals("待删分类", loadedCategory.getName());

        UUID paymentMethodId = UuidV7Utils.nextId();
        assertEquals(1, paymentMethodMapper.upsertLww(PaymentMethod.builder()
                .id(paymentMethodId).accountBookId(bookId).name("待删支付方式").iconKey("cash")
                .sortOrder(0).isArchived(false).createdAt(t1).updatedAt(t1).build()));
        assertEquals(1, paymentMethodMapper.upsertLww(PaymentMethod.builder()
                .id(paymentMethodId).accountBookId(bookId).name("待删支付方式").iconKey("cash")
                .sortOrder(0).isArchived(false).createdAt(t1).updatedAt(t2).deletedAt(t2).build()));
        assertEquals(0, paymentMethodMapper.upsertLww(PaymentMethod.builder()
                .id(paymentMethodId).accountBookId(bookId).name("复活尝试").iconKey("cash")
                .sortOrder(9).isArchived(false).createdAt(t1).updatedAt(t3).build()));
        PaymentMethod loadedPaymentMethod = paymentMethodMapper.selectOneById(paymentMethodId);
        assertEquals(t2.toInstant(), loadedPaymentMethod.getDeletedAt().toInstant());
        assertEquals("待删支付方式", loadedPaymentMethod.getName());

        UUID billId = UuidV7Utils.nextId();
        OffsetDateTime occurredAt = base.minusDays(1);
        assertEquals(1, billMapper.upsertLww(Bill.builder()
                .id(billId).accountBookId(bookId).transactionType(TransactionType.EXPENSE)
                .amountCents(100L).occurredAt(occurredAt).source(BillSource.MANUAL)
                .createdAt(t1).updatedAt(t1).build()));
        assertEquals(1, billMapper.upsertLww(Bill.builder()
                .id(billId).accountBookId(bookId).transactionType(TransactionType.EXPENSE)
                .amountCents(100L).occurredAt(occurredAt).source(BillSource.MANUAL)
                .createdAt(t1).updatedAt(t2).deletedAt(t2).build()));
        assertEquals(0, billMapper.upsertLww(Bill.builder()
                .id(billId).accountBookId(bookId).transactionType(TransactionType.EXPENSE)
                .amountCents(999L).occurredAt(occurredAt).source(BillSource.MANUAL)
                .createdAt(t1).updatedAt(t3).build()));
        Bill loadedBill = billMapper.selectOneById(billId);
        assertEquals(t2.toInstant(), loadedBill.getDeletedAt().toInstant());
        assertEquals(100L, loadedBill.getAmountCents());

        UUID assetId = createMediaAsset(bookId, t1);
        UUID attachmentId = UuidV7Utils.nextId();
        assertEquals(1, billAttachmentMapper.upsertLww(BillAttachment.builder()
                .id(attachmentId).accountBookId(bookId).billId(billId).assetId(assetId)
                .sortOrder(0).createdAt(t1).updatedAt(t1).build()));
        assertEquals(1, billAttachmentMapper.upsertLww(BillAttachment.builder()
                .id(attachmentId).accountBookId(bookId).billId(billId).assetId(assetId)
                .sortOrder(0).createdAt(t1).updatedAt(t2).deletedAt(t2).build()));
        assertEquals(0, billAttachmentMapper.upsertLww(BillAttachment.builder()
                .id(attachmentId).accountBookId(bookId).billId(billId).assetId(assetId)
                .sortOrder(9).createdAt(t1).updatedAt(t3).build()));
        BillAttachment loadedAttachment = billAttachmentMapper.selectOneById(attachmentId);
        assertEquals(t2.toInstant(), loadedAttachment.getDeletedAt().toInstant());
        assertEquals(0, loadedAttachment.getSortOrder());

        assertEquals(1, accountBookMapper.upsertLww(AccountBook.builder()
                .id(bookId).name("墓碑账本").type(BookType.PERSONAL).ownerUserId(ownerUserId)
                .sortOrder(0).createdAt(t1).updatedAt(t2).deletedAt(t2).build()));
        assertEquals(0, accountBookMapper.upsertLww(AccountBook.builder()
                .id(bookId).name("复活账本").type(BookType.PERSONAL).ownerUserId(ownerUserId)
                .sortOrder(9).createdAt(t1).updatedAt(t3).build()));
        AccountBook loadedBook = accountBookMapper.selectOneById(bookId);
        assertEquals(t2.toInstant(), loadedBook.getDeletedAt().toInstant());
        assertEquals("墓碑账本", loadedBook.getName());
    }

    /**
     * 验证离线同名账本、分类与支付方式使用不同 UUIDv7 时可正常共存且不触发唯一约束冲突
     */
    @Test
    void shouldAllowOfflineSameNameEntitiesWithDistinctUuidV7() {
        OffsetDateTime now = nowMicros();
        UUID ownerUserId = UuidV7Utils.nextId();

        UUID firstBookId = UuidV7Utils.nextId();
        UUID secondBookId = UuidV7Utils.nextId();
        assertTrue(UuidV7Utils.isValidUuidV7(firstBookId));
        assertTrue(UuidV7Utils.isValidUuidV7(secondBookId));
        createdBookIds.add(firstBookId);
        createdBookIds.add(secondBookId);
        assertEquals(1, accountBookMapper.upsertLww(AccountBook.builder()
                .id(firstBookId).name("同名片账本").type(BookType.PERSONAL).ownerUserId(ownerUserId)
                .sortOrder(0).createdAt(now).updatedAt(now).build()));
        assertEquals(1, accountBookMapper.upsertLww(AccountBook.builder()
                .id(secondBookId).name("同名片账本").type(BookType.PERSONAL).ownerUserId(ownerUserId)
                .sortOrder(0).createdAt(now).updatedAt(now).build()));
        assertEquals(2, accountBookMapper.listByBookIds(List.of(firstBookId, secondBookId)).size());

        UUID firstCategoryId = UuidV7Utils.nextId();
        UUID secondCategoryId = UuidV7Utils.nextId();
        assertEquals(1, categoryMapper.upsertLww(Category.builder()
                .id(firstCategoryId).accountBookId(firstBookId).transactionType(TransactionType.EXPENSE)
                .name("餐饮").iconKey("food").sortOrder(0).isArchived(false).createdAt(now).updatedAt(now).build()));
        assertEquals(1, categoryMapper.upsertLww(Category.builder()
                .id(secondCategoryId).accountBookId(firstBookId).transactionType(TransactionType.EXPENSE)
                .name("餐饮").iconKey("food").sortOrder(1).isArchived(false).createdAt(now).updatedAt(now).build()));
        List<Category> categories = categoryMapper.listByAccountBookId(firstBookId);
        assertEquals(2, categories.size());
        assertEquals("餐饮", categories.get(0).getName());
        assertEquals("餐饮", categories.get(1).getName());

        UUID firstPaymentMethodId = UuidV7Utils.nextId();
        UUID secondPaymentMethodId = UuidV7Utils.nextId();
        assertEquals(1, paymentMethodMapper.upsertLww(PaymentMethod.builder()
                .id(firstPaymentMethodId).accountBookId(firstBookId).name("微信").iconKey("wechat")
                .sortOrder(0).isArchived(false).createdAt(now).updatedAt(now).build()));
        assertEquals(1, paymentMethodMapper.upsertLww(PaymentMethod.builder()
                .id(secondPaymentMethodId).accountBookId(firstBookId).name("微信").iconKey("wechat")
                .sortOrder(1).isArchived(false).createdAt(now).updatedAt(now).build()));
        assertEquals(2, paymentMethodMapper.listByAccountBookId(firstBookId).size());
    }

    /**
     * 验证预算按 (account_book_id, budget_scope_key) LWW 合并、保留既有主键、旧写入忽略与墓碑重新启用
     */
    @Test
    void shouldMergeBudgetsByBusinessKeyScopeAndAllowHigherTimestampReactivation() {
        OffsetDateTime base = nowMicros();
        UUID bookId = createBook("预算合并账本", base.minusHours(1));
        UUID userA = UuidV7Utils.nextId();
        UUID userB = UuidV7Utils.nextId();
        UUID userNew = UuidV7Utils.nextId();
        String scopeKey = "2026-12";
        OffsetDateTime t0 = base.minusHours(2);
        OffsetDateTime t1 = base.minusMinutes(30);
        OffsetDateTime t2 = base.minusMinutes(20);
        OffsetDateTime t3 = base.minusMinutes(10);
        OffsetDateTime t4 = base;

        UUID firstBudgetId = UuidV7Utils.nextId();
        Budget firstWin = budgetMapper.upsertLwwReturning(Budget.builder()
                .id(firstBudgetId).accountBookId(bookId).budgetScopeKey(scopeKey)
                .amountCents(100000L).updatedByUserId(userA).createdAt(t1).updatedAt(t1).build());
        assertNotNull(firstWin);
        assertEquals(firstBudgetId, firstWin.getId());
        assertEquals(100000L, firstWin.getAmountCents());

        Budget secondWin = budgetMapper.upsertLwwReturning(Budget.builder()
                .id(UuidV7Utils.nextId()).accountBookId(bookId).budgetScopeKey(scopeKey)
                .amountCents(200000L).updatedByUserId(userB).createdAt(t2).updatedAt(t2).build());
        assertNotNull(secondWin);
        assertEquals(firstBudgetId, secondWin.getId(), "同月预算合并应保留既有主键");
        assertEquals(200000L, secondWin.getAmountCents());
        assertEquals(userB, secondWin.getUpdatedByUserId());
        assertEquals(t1.toInstant(), secondWin.getCreatedAt().toInstant());

        assertNull(budgetMapper.upsertLwwReturning(Budget.builder()
                .id(UuidV7Utils.nextId()).accountBookId(bookId).budgetScopeKey(scopeKey)
                .amountCents(300000L).updatedByUserId(userA).createdAt(t0).updatedAt(t0).build()));
        assertEquals(200000L, budgetMapper.findByBookAndScope(bookId, scopeKey).getAmountCents());

        Budget tombstoneWin = budgetMapper.upsertLwwReturning(Budget.builder()
                .id(UuidV7Utils.nextId()).accountBookId(bookId).budgetScopeKey(scopeKey)
                .amountCents(250000L).updatedByUserId(userB).createdAt(t3).updatedAt(t3).deletedAt(t3).build());
        assertNotNull(tombstoneWin);
        assertEquals(firstBudgetId, tombstoneWin.getId());
        assertEquals(t3.toInstant(), tombstoneWin.getDeletedAt().toInstant());

        assertNull(budgetMapper.upsertLwwReturning(Budget.builder()
                .id(UuidV7Utils.nextId()).accountBookId(bookId).budgetScopeKey(scopeKey)
                .amountCents(400000L).updatedByUserId(userA).createdAt(t3.minusSeconds(30)).updatedAt(t3.minusSeconds(30)).build()));
        Budget stillDeleted = budgetMapper.findByBookAndScope(bookId, scopeKey);
        assertEquals(250000L, stillDeleted.getAmountCents());
        assertEquals(t3.toInstant(), stillDeleted.getDeletedAt().toInstant());

        Budget reactivated = budgetMapper.upsertLwwReturning(Budget.builder()
                .id(UuidV7Utils.nextId()).accountBookId(bookId).budgetScopeKey(scopeKey)
                .amountCents(500000L).updatedByUserId(userNew).createdAt(t4).updatedAt(t4).deletedAt(null).build());
        assertNotNull(reactivated);
        assertEquals(firstBudgetId, reactivated.getId());
        assertNull(reactivated.getDeletedAt());
        assertEquals(500000L, reactivated.getAmountCents());
        assertEquals(userNew, reactivated.getUpdatedByUserId());
        assertEquals(t4.toInstant(), reactivated.getUpdatedAt().toInstant());
        assertEquals(1, budgetMapper.listByAccountBookId(bookId).size());
    }

    /**
     * 验证跨账本使用其他账本已有记录主键执行 upsertLww 返回 0 且原账本数据完好
     */
    @Test
    void shouldIsolateCrossAccountBookWrites() {
        OffsetDateTime base = nowMicros();
        OffsetDateTime t1 = base.minusMinutes(5);
        OffsetDateTime t2 = base;
        UUID bookA = createBook("账本A", t1);
        UUID bookB = createBook("账本B", t1);

        UUID categoryId = UuidV7Utils.nextId();
        assertEquals(1, categoryMapper.upsertLww(Category.builder()
                .id(categoryId).accountBookId(bookA).transactionType(TransactionType.EXPENSE)
                .name("A分类").iconKey("food").sortOrder(0).isArchived(false).createdAt(t1).updatedAt(t1).build()));
        assertEquals(0, categoryMapper.upsertLww(Category.builder()
                .id(categoryId).accountBookId(bookB).transactionType(TransactionType.EXPENSE)
                .name("劫持分类").iconKey("food").sortOrder(9).isArchived(false).createdAt(t1).updatedAt(t2).build()));
        Category category = categoryMapper.selectOneById(categoryId);
        assertEquals(bookA, category.getAccountBookId());
        assertEquals("A分类", category.getName());
        assertEquals(t1.toInstant(), category.getUpdatedAt().toInstant());

        UUID paymentMethodId = UuidV7Utils.nextId();
        assertEquals(1, paymentMethodMapper.upsertLww(PaymentMethod.builder()
                .id(paymentMethodId).accountBookId(bookA).name("A支付方式").iconKey("cash")
                .sortOrder(0).isArchived(false).createdAt(t1).updatedAt(t1).build()));
        assertEquals(0, paymentMethodMapper.upsertLww(PaymentMethod.builder()
                .id(paymentMethodId).accountBookId(bookB).name("劫持支付方式").iconKey("cash")
                .sortOrder(9).isArchived(false).createdAt(t1).updatedAt(t2).build()));
        assertEquals("A支付方式", paymentMethodMapper.selectOneById(paymentMethodId).getName());

        UUID importBatchId = UuidV7Utils.nextId();
        assertEquals(1, importBatchMapper.upsertLww(ImportBatch.builder()
                .id(importBatchId).accountBookId(bookA).source(BillSource.IMPORT_XIAOMI)
                .fileName("a.csv").importedCount(1).skippedCount(0).createdAt(t1).updatedAt(t1).build()));
        assertEquals(0, importBatchMapper.upsertLww(ImportBatch.builder()
                .id(importBatchId).accountBookId(bookB).source(BillSource.IMPORT_GENERIC)
                .fileName("hack.csv").importedCount(9).skippedCount(9).createdAt(t1).updatedAt(t2).build()));
        assertEquals("a.csv", importBatchMapper.selectOneById(importBatchId).getFileName());

        UUID billId = UuidV7Utils.nextId();
        OffsetDateTime occurredAt = base.minusDays(1);
        assertEquals(1, billMapper.upsertLww(Bill.builder()
                .id(billId).accountBookId(bookA).transactionType(TransactionType.EXPENSE)
                .amountCents(100L).occurredAt(occurredAt).source(BillSource.MANUAL)
                .createdAt(t1).updatedAt(t1).build()));
        assertEquals(0, billMapper.upsertLww(Bill.builder()
                .id(billId).accountBookId(bookB).transactionType(TransactionType.EXPENSE)
                .amountCents(999L).occurredAt(occurredAt).source(BillSource.MANUAL)
                .createdAt(t1).updatedAt(t2).build()));
        Bill bill = billMapper.selectOneById(billId);
        assertEquals(bookA, bill.getAccountBookId());
        assertEquals(100L, bill.getAmountCents());

        UUID assetId = createMediaAsset(bookA, t1);
        UUID attachmentId = UuidV7Utils.nextId();
        assertEquals(1, billAttachmentMapper.upsertLww(BillAttachment.builder()
                .id(attachmentId).accountBookId(bookA).billId(billId).assetId(assetId)
                .sortOrder(0).createdAt(t1).updatedAt(t1).build()));
        assertEquals(0, billAttachmentMapper.upsertLww(BillAttachment.builder()
                .id(attachmentId).accountBookId(bookB).billId(billId).assetId(assetId)
                .sortOrder(9).createdAt(t1).updatedAt(t2).build()));
        BillAttachment attachment = billAttachmentMapper.selectOneById(attachmentId);
        assertEquals(bookA, attachment.getAccountBookId());
        assertEquals(0, attachment.getSortOrder());
        assertNotNull(billAttachmentMapper.listByAccountBookId(bookA));
        assertTrue(billAttachmentMapper.listByAccountBookId(bookB).isEmpty());
    }

    /**
     * 验证导入批次原子撤销软删关联未删账单、回写 rolled_back_at 且后续写入不会清空撤销标记
     */
    @Test
    void shouldRollbackImportBatchAndPreserveRolledBackAt() {
        OffsetDateTime base = nowMicros();
        UUID bookId = createBook("撤销账本", base.minusHours(1));
        OffsetDateTime t1 = base.minusMinutes(30);
        OffsetDateTime t2 = base.minusMinutes(20);
        OffsetDateTime t3 = base.minusMinutes(10);
        OffsetDateTime t4 = base.minusMinutes(5);
        OffsetDateTime t5 = base;
        UUID batchId = UuidV7Utils.nextId();
        UUID operatorUserId = UuidV7Utils.nextId();

        assertEquals(1, importBatchMapper.upsertLww(ImportBatch.builder()
                .id(batchId).accountBookId(bookId).source(BillSource.IMPORT_XIAOMI)
                .fileName("import.csv").importedCount(3).skippedCount(0)
                .createdAt(t1).updatedAt(t1).build()));

        UUID bill1Id = UuidV7Utils.nextId();
        UUID bill2Id = UuidV7Utils.nextId();
        UUID bill3Id = UuidV7Utils.nextId();
        OffsetDateTime occurredAt = base.minusDays(1);
        assertEquals(1, billMapper.upsertLww(Bill.builder()
                .id(bill1Id).accountBookId(bookId).transactionType(TransactionType.EXPENSE)
                .amountCents(100L).occurredAt(occurredAt).source(BillSource.IMPORT_XIAOMI)
                .importBatchId(batchId).createdAt(t1).updatedAt(t1).build()));
        assertEquals(1, billMapper.upsertLww(Bill.builder()
                .id(bill2Id).accountBookId(bookId).transactionType(TransactionType.EXPENSE)
                .amountCents(200L).occurredAt(occurredAt).source(BillSource.IMPORT_XIAOMI)
                .importBatchId(batchId).createdAt(t1).updatedAt(t5).build()));
        assertEquals(1, billMapper.upsertLww(Bill.builder()
                .id(bill3Id).accountBookId(bookId).transactionType(TransactionType.EXPENSE)
                .amountCents(300L).occurredAt(occurredAt).source(BillSource.IMPORT_XIAOMI)
                .importBatchId(batchId).createdAt(t1).updatedAt(t1).build()));
        assertEquals(1, billMapper.upsertLww(Bill.builder()
                .id(bill3Id).accountBookId(bookId).transactionType(TransactionType.EXPENSE)
                .amountCents(300L).occurredAt(occurredAt).source(BillSource.IMPORT_XIAOMI)
                .importBatchId(batchId).createdAt(t1).updatedAt(t2).deletedAt(t2).build()));

        assertEquals(2, billMapper.softDeleteByImportBatch(bookId, batchId, operatorUserId, t3, t3));
        Bill bill1 = billMapper.selectOneById(bill1Id);
        assertEquals(t3.toInstant(), bill1.getDeletedAt().toInstant());
        assertEquals(t3.toInstant(), bill1.getUpdatedAt().toInstant());
        assertEquals(operatorUserId, bill1.getUpdatedByUserId());
        Bill bill2 = billMapper.selectOneById(bill2Id);
        assertEquals(t3.toInstant(), bill2.getDeletedAt().toInstant());
        assertEquals(t5.toInstant(), bill2.getUpdatedAt().toInstant(), "撤销应通过 GREATEST 保留更晚的 updated_at");
        assertEquals(operatorUserId, bill2.getUpdatedByUserId());
        Bill bill3 = billMapper.selectOneById(bill3Id);
        assertEquals(t2.toInstant(), bill3.getDeletedAt().toInstant());
        assertEquals(t2.toInstant(), bill3.getUpdatedAt().toInstant());
        assertNull(bill3.getUpdatedByUserId());

        assertEquals(1, importBatchMapper.markRolledBack(bookId, batchId, t3, t3));
        ImportBatch rolledBack = importBatchMapper.selectOneById(batchId);
        assertEquals(t3.toInstant(), rolledBack.getRolledBackAt().toInstant());
        assertEquals(t3.toInstant(), rolledBack.getUpdatedAt().toInstant());

        assertEquals(0, importBatchMapper.upsertLww(ImportBatch.builder()
                .id(batchId).accountBookId(bookId).source(BillSource.IMPORT_XIAOMI)
                .fileName("stale.csv").importedCount(1).skippedCount(1)
                .createdAt(t1).updatedAt(base.minusMinutes(40)).rolledBackAt(null).build()));
        rolledBack = importBatchMapper.selectOneById(batchId);
        assertEquals("import.csv", rolledBack.getFileName());
        assertEquals(t3.toInstant(), rolledBack.getRolledBackAt().toInstant());

        assertEquals(1, importBatchMapper.upsertLww(ImportBatch.builder()
                .id(batchId).accountBookId(bookId).source(BillSource.IMPORT_SHARK)
                .fileName("renamed.csv").importedCount(5).skippedCount(1)
                .createdAt(t1).updatedAt(t4).rolledBackAt(null).build()));
        rolledBack = importBatchMapper.selectOneById(batchId);
        assertEquals("renamed.csv", rolledBack.getFileName());
        assertEquals(5, rolledBack.getImportedCount());
        assertEquals(t4.toInstant(), rolledBack.getUpdatedAt().toInstant());
        assertEquals(t3.toInstant(), rolledBack.getRolledBackAt().toInstant(), "已撤销批次不可被后续写入清空 rolled_back_at");
    }

    /**
     * 验证客户端操作幂等表首次写入返回 1、相同用户与操作 ID 重复写入返回 0
     */
    @Test
    void shouldInsertClientOperationIdempotently() {
        OffsetDateTime now = nowMicros();
        UUID firstUserId = UuidV7Utils.nextId();
        UUID secondUserId = UuidV7Utils.nextId();
        createdUserIds.add(firstUserId);
        createdUserIds.add(secondUserId);
        UUID firstBookId = UuidV7Utils.nextId();
        String clientOpId = "client-op-001";

        assertEquals(1, syncClientOperationMapper.insertIfAbsent(SyncClientOperation.builder()
                .userId(firstUserId).clientOpId(clientOpId).accountBookId(firstBookId)
                .status("accepted").createdAt(now).build()));
        assertEquals(0, syncClientOperationMapper.insertIfAbsent(SyncClientOperation.builder()
                .userId(firstUserId).clientOpId(clientOpId).accountBookId(UuidV7Utils.nextId())
                .status("accepted").createdAt(now.plusSeconds(1)).build()));
        assertEquals(1, syncClientOperationMapper.insertIfAbsent(SyncClientOperation.builder()
                .userId(firstUserId).clientOpId("client-op-002").accountBookId(firstBookId)
                .status("accepted").createdAt(now).build()));
        assertEquals(1, syncClientOperationMapper.insertIfAbsent(SyncClientOperation.builder()
                .userId(secondUserId).clientOpId(clientOpId).accountBookId(firstBookId)
                .status("accepted").createdAt(now).build()));

        List<SyncClientOperation> firstUserOperations = syncClientOperationMapper.selectListByQuery(QueryWrapper.create()
                .eq("user_id", firstUserId)
                .eq("client_op_id", clientOpId));
        assertEquals(1, firstUserOperations.size());
        assertEquals(firstBookId, firstUserOperations.get(0).getAccountBookId());
    }

    /**
     * 验证游标首次初始化、原子分配区间、水位单调推进与增量事件按 seq 升序分页查询
     */
    @Test
    void shouldInitAdvanceCursorAndQueryDeltaEvents() throws SQLException {
        OffsetDateTime now = nowMicros();
        UUID bookId = createBook("游标事件账本", now);

        assertEquals(1, cursorMapper.initCursorIfAbsent(bookId, now));
        assertEquals(0, cursorMapper.initCursorIfAbsent(bookId, now.plusSeconds(1)));
        assertEquals(3L, cursorMapper.allocateSeqRange(bookId, 3L, now));
        assertEquals(5L, cursorMapper.allocateSeqRange(bookId, 2L, now));

        AccountBookEventCursor cursor = cursorMapper.selectOneById(bookId);
        assertEquals(5L, cursor.getNextSeq());
        assertEquals(0L, cursor.getMinAvailableSeq());

        assertEquals(1, cursorMapper.advanceMinAvailableSeq(bookId, 3L, now));
        assertEquals(1, cursorMapper.advanceMinAvailableSeq(bookId, 1L, now));
        cursor = cursorMapper.selectOneById(bookId);
        assertEquals(3L, cursor.getMinAvailableSeq(), "最小可用序号水位只允许单调推进");

        try (Connection connection = dataSource.getConnection();
             PreparedStatement ps = connection.prepareStatement("""
                     INSERT INTO account_book_events (account_book_id, seq, entity_type, entity_id, op_type,
                                                      payload_json, client_op_id, operator_user_id, created_at)
                     VALUES (?, ?, 'bill', ?, 'UPSERT', '{}', ?, ?, ?)
                     """)) {
            connection.setAutoCommit(true);
            for (long seq = 1; seq <= 3; seq++) {
                ps.setObject(1, bookId);
                ps.setLong(2, seq);
                ps.setObject(3, UuidV7Utils.nextId());
                ps.setString(4, "event-op-" + seq);
                ps.setObject(5, UuidV7Utils.nextId());
                ps.setTimestamp(6, Timestamp.from(now.toInstant()));
                ps.addBatch();
            }
            ps.executeBatch();
        }

        List<AccountBookEvent> deltaAfterOne = eventMapper.listDeltaEvents(bookId, 1L, 10);
        assertEquals(2, deltaAfterOne.size());
        assertEquals(2L, deltaAfterOne.get(0).getSeq());
        assertEquals(3L, deltaAfterOne.get(1).getSeq());
        assertEquals(SyncEntityType.BILL, deltaAfterOne.get(0).getEntityType());
        assertEquals(SyncOpType.UPSERT, deltaAfterOne.get(0).getOpType());

        List<AccountBookEvent> firstPage = eventMapper.listDeltaEvents(bookId, 0L, 2);
        assertEquals(2, firstPage.size());
        assertEquals(1L, firstPage.get(0).getSeq());
        assertEquals(2L, firstPage.get(1).getSeq());
    }

    /**
     * 验证 16 线程并发分配账本事件序号时区间严格两两不相交且完整覆盖 1..total
     */
    @Test
    void shouldAllocateSeqRangeAtomicallyUnderConcurrency() throws Exception {
        OffsetDateTime now = nowMicros();
        UUID bookId = createBook("并发游标账本", now);
        assertEquals(1, cursorMapper.initCursorIfAbsent(bookId, now));

        int threadCount = 16;
        int allocationsPerThread = 10;
        ExecutorService executor = Executors.newFixedThreadPool(threadCount);
        CountDownLatch ready = new CountDownLatch(threadCount);
        CountDownLatch start = new CountDownLatch(1);
        List<Future<List<SeqAllocation>>> futures = new ArrayList<>();
        try {
            for (int threadIndex = 0; threadIndex < threadCount; threadIndex++) {
                final int workerIndex = threadIndex;
                Callable<List<SeqAllocation>> task = () -> {
                    ready.countDown();
                    start.await();
                    List<SeqAllocation> allocations = new ArrayList<>();
                    for (int i = 0; i < allocationsPerThread; i++) {
                        long delta = ((workerIndex + i) % 4) + 1;
                        Long endSeq = cursorMapper.allocateSeqRange(bookId, delta, now);
                        if (endSeq == null) {
                            throw new IllegalStateException("游标已初始化但分配区间返回 null");
                        }
                        allocations.add(new SeqAllocation(delta, endSeq));
                    }
                    return allocations;
                };
                futures.add(executor.submit(task));
            }
            assertTrue(ready.await(10, TimeUnit.SECONDS), "并发工作线程应在超时前全部就绪");
            start.countDown();

            List<SeqAllocation> allAllocations = new ArrayList<>();
            for (Future<List<SeqAllocation>> future : futures) {
                allAllocations.addAll(future.get(60, TimeUnit.SECONDS));
            }
            assertEquals(threadCount * allocationsPerThread, allAllocations.size());

            long total = 0L;
            for (SeqAllocation allocation : allAllocations) {
                total += allocation.delta();
            }
            assertEquals(total, cursorMapper.selectOneById(bookId).getNextSeq(), "最终 next_seq 应精确等于所有 delta 之和");

            boolean[] covered = new boolean[(int) total + 1];
            for (SeqAllocation allocation : allAllocations) {
                long startSeq = allocation.endSeq() - allocation.delta() + 1;
                assertTrue(startSeq >= 1, "分配区间下界应从 1 开始");
                for (long seq = startSeq; seq <= allocation.endSeq(); seq++) {
                    assertFalse(covered[(int) seq], "分配的序号区间不应重叠: " + seq);
                    covered[(int) seq] = true;
                }
            }
            for (int seq = 1; seq <= total; seq++) {
                assertTrue(covered[seq], "分配的序号区间应完整覆盖 1..total，缺失: " + seq);
            }
        } finally {
            executor.shutdownNow();
        }
    }

    /**
     * 验证多线程并发混合随机时间戳写入同一账单与同月预算时最终落库一定为最大时间戳对应版本
     */
    @Test
    void shouldConvergeOnMaxTimestampUnderConcurrentLwwUpserts() throws Exception {
        OffsetDateTime base = nowMicros();
        UUID bookId = createBook("并发LWW账本", base);
        UUID billId = UuidV7Utils.nextId();
        OffsetDateTime occurredAt = base.minusDays(1);
        String scopeKey = "2026-12";
        int threadCount = 16;
        int writesPerThread = 5;
        int totalWrites = threadCount * writesPerThread;

        UUID[] writers = new UUID[totalWrites];
        for (int i = 0; i < totalWrites; i++) {
            writers[i] = UuidV7Utils.nextId();
        }
        List<Integer> shuffledIndices = new ArrayList<>();
        for (int i = 0; i < totalWrites; i++) {
            shuffledIndices.add(i);
        }
        Collections.shuffle(shuffledIndices, new Random(20261215L));

        ExecutorService executor = Executors.newFixedThreadPool(threadCount);
        CountDownLatch ready = new CountDownLatch(threadCount);
        CountDownLatch start = new CountDownLatch(1);
        List<Future<Void>> futures = new ArrayList<>();
        try {
            for (int threadIndex = 0; threadIndex < threadCount; threadIndex++) {
                final int workerIndex = threadIndex;
                Callable<Void> task = () -> {
                    ready.countDown();
                    start.await();
                    for (int i = 0; i < writesPerThread; i++) {
                        int writeIndex = shuffledIndices.get(workerIndex * writesPerThread + i);
                        OffsetDateTime writeTimestamp = base.plusSeconds(1).plusSeconds(writeIndex);
                        Bill bill = Bill.builder()
                                .id(billId)
                                .accountBookId(bookId)
                                .transactionType(TransactionType.EXPENSE)
                                .amountCents(1000L + writeIndex)
                                .occurredAt(occurredAt)
                                .merchant("merchant-" + writeIndex)
                                .remark("remark-" + writeIndex)
                                .source(BillSource.MANUAL)
                                .updatedByUserId(writers[writeIndex])
                                .createdAt(base.minusDays(2))
                                .updatedAt(writeTimestamp)
                                .build();
                        billMapper.upsertLww(bill);

                        Budget budget = Budget.builder()
                                .id(UuidV7Utils.nextId())
                                .accountBookId(bookId)
                                .budgetScopeKey(scopeKey)
                                .amountCents(9000L + writeIndex)
                                .updatedByUserId(writers[writeIndex])
                                .createdAt(base.minusDays(2))
                                .updatedAt(writeTimestamp)
                                .build();
                        budgetMapper.upsertLwwReturning(budget);
                    }
                    return null;
                };
                futures.add(executor.submit(task));
            }
            assertTrue(ready.await(10, TimeUnit.SECONDS), "并发工作线程应在超时前全部就绪");
            start.countDown();
            for (Future<Void> future : futures) {
                future.get(120, TimeUnit.SECONDS);
            }
        } finally {
            executor.shutdownNow();
        }

        int maxIndex = totalWrites - 1;
        OffsetDateTime maxTimestamp = base.plusSeconds(1).plusSeconds(maxIndex);
        Bill finalBill = billMapper.selectOneById(billId);
        assertEquals(maxTimestamp.toInstant(), finalBill.getUpdatedAt().toInstant(), "并发 LWW 后账单应保留最大时间戳版本");
        assertEquals(1000L + maxIndex, finalBill.getAmountCents());
        assertEquals("merchant-" + maxIndex, finalBill.getMerchant());
        assertEquals("remark-" + maxIndex, finalBill.getRemark());
        assertEquals(writers[maxIndex], finalBill.getUpdatedByUserId());
        assertEquals(occurredAt.toInstant(), finalBill.getOccurredAt().toInstant());

        Budget finalBudget = budgetMapper.findByBookAndScope(bookId, scopeKey);
        assertNotNull(finalBudget);
        assertEquals(maxTimestamp.toInstant(), finalBudget.getUpdatedAt().toInstant(), "并发 LWW 后预算应保留最大时间戳版本");
        assertEquals(9000L + maxIndex, finalBudget.getAmountCents());
        assertEquals(writers[maxIndex], finalBudget.getUpdatedByUserId());
        assertEquals(1, budgetMapper.listByAccountBookId(bookId).size(), "并发同月预算应收敛为单行");
    }

    /**
     * 获取当前 UTC 微秒精度时间
     *
     * @return 截断到微秒的 UTC 时间
     */
    private static OffsetDateTime nowMicros() {
        return OffsetDateTime.now(ZoneOffset.UTC).truncatedTo(ChronoUnit.MICROS);
    }

    /**
     * 使用账本 Mapper 创建一个基础测试账本并登记清理
     *
     * @param name 账本名称
     * @param timestamp 创建与更新时间
     * @return 新账本 ID
     */
    private UUID createBook(String name, OffsetDateTime timestamp) {
        UUID bookId = UuidV7Utils.nextId();
        createdBookIds.add(bookId);
        int inserted = accountBookMapper.upsertLww(AccountBook.builder()
                .id(bookId)
                .name(name)
                .type(BookType.PERSONAL)
                .ownerUserId(UuidV7Utils.nextId())
                .sortOrder(0)
                .createdAt(timestamp)
                .updatedAt(timestamp)
                .build());
        assertEquals(1, inserted);
        return bookId;
    }

    /**
     * 写入账单附件测试所需的媒体资源占位记录
     *
     * @param bookId 所属账本 ID
     * @param timestamp 创建时间
     * @return 新媒体资源 ID
     */
    private UUID createMediaAsset(UUID bookId, OffsetDateTime timestamp) {
        UUID assetId = UuidV7Utils.nextId();
        try (Connection connection = dataSource.getConnection();
             PreparedStatement ps = connection.prepareStatement("""
                     INSERT INTO media_assets (id, owner_user_id, account_book_id, usage_type, sha256, storage_key,
                                               mime_type, size_bytes, created_at)
                     VALUES (?, ?, ?, 'bill_attachment', ?, ?, 'image/webp', 1024, ?)
                     """)) {
            connection.setAutoCommit(true);
            ps.setObject(1, assetId);
            ps.setObject(2, UuidV7Utils.nextId());
            ps.setObject(3, bookId);
            ps.setString(4, "b".repeat(64));
            ps.setString(5, "bill_attachment/2026-12/" + assetId + ".webp");
            ps.setTimestamp(6, Timestamp.from(timestamp.toInstant()));
            assertEquals(1, ps.executeUpdate());
        } catch (SQLException ex) {
            throw new IllegalStateException("写入测试媒体资源失败", ex);
        }
        return assetId;
    }

    /**
     * 按 UUID 列表执行清理 SQL
     *
     * @param connection 数据库连接
     * @param sql 含单个 UUID 数组参数的 SQL
     * @param ids 待处理 ID 列表
     */
    private void deleteByUuidList(Connection connection, String sql, List<UUID> ids) throws SQLException {
        if (ids.isEmpty()) {
            return;
        }
        try (PreparedStatement ps = connection.prepareStatement(sql)) {
            ps.setArray(1, connection.createArrayOf("uuid", ids.toArray(new UUID[0])));
            ps.executeUpdate();
        }
    }

    /**
     * 单次并发游标分配的区间摘要
     *
     * @param delta 申请分配的连续序号数量
     * @param endSeq 分配区间上界
     */
    private record SeqAllocation(long delta, long endSeq) {
    }
}
