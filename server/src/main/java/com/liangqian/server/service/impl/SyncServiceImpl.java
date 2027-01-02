package com.liangqian.server.service.impl;

import com.liangqian.server.exception.BizException;
import com.liangqian.server.mapper.AccountBookEventCursorMapper;
import com.liangqian.server.mapper.AccountBookEventMapper;
import com.liangqian.server.mapper.AccountBookMapper;
import com.liangqian.server.mapper.AccountBookMemberMapper;
import com.liangqian.server.mapper.BillAttachmentMapper;
import com.liangqian.server.mapper.BillMapper;
import com.liangqian.server.mapper.BudgetMapper;
import com.liangqian.server.mapper.CategoryMapper;
import com.liangqian.server.mapper.ImportBatchMapper;
import com.liangqian.server.mapper.MediaAssetMapper;
import com.liangqian.server.mapper.PaymentMethodMapper;
import com.liangqian.server.mapper.SyncClientOperationMapper;
import com.liangqian.server.pojo.entity.AccountBook;
import com.liangqian.server.pojo.entity.AccountBookEvent;
import com.liangqian.server.pojo.entity.AccountBookEventCursor;
import com.liangqian.server.pojo.entity.AccountBookMember;
import com.liangqian.server.pojo.entity.Bill;
import com.liangqian.server.pojo.entity.BillAttachment;
import com.liangqian.server.pojo.entity.Budget;
import com.liangqian.server.pojo.entity.Category;
import com.liangqian.server.pojo.entity.ImportBatch;
import com.liangqian.server.pojo.entity.MediaAsset;
import com.liangqian.server.pojo.entity.PaymentMethod;
import com.liangqian.server.pojo.entity.SyncClientOperation;
import com.liangqian.server.pojo.enums.BillSource;
import com.liangqian.server.pojo.enums.BookMemberRole;
import com.liangqian.server.pojo.enums.BookMemberStatus;
import com.liangqian.server.pojo.enums.BookType;
import com.liangqian.server.pojo.enums.ErrorCode;
import com.liangqian.server.pojo.enums.SyncEntityType;
import com.liangqian.server.pojo.enums.SyncOpResultStatus;
import com.liangqian.server.pojo.enums.SyncOpType;
import com.liangqian.server.pojo.enums.TransactionType;
import com.liangqian.server.pojo.req.SyncPushOpReq;
import com.liangqian.server.pojo.req.SyncPushReq;
import com.liangqian.server.pojo.resp.SyncPushOpResultResp;
import com.liangqian.server.pojo.resp.SyncPushResp;
import com.liangqian.server.service.SyncService;
import com.liangqian.server.service.event.BookSyncedEvent;
import com.liangqian.server.utils.AuthContextUtils;
import com.liangqian.server.utils.InputSanitizer;
import com.liangqian.server.utils.SyncClockUtils;
import com.liangqian.server.utils.UuidV7Utils;
import lombok.RequiredArgsConstructor;
import lombok.extern.slf4j.Slf4j;
import org.springframework.context.ApplicationEventPublisher;
import org.springframework.stereotype.Service;
import org.springframework.transaction.support.TransactionTemplate;
import tools.jackson.core.JacksonException;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.ObjectMapper;

import java.time.Clock;
import java.time.OffsetDateTime;
import java.time.ZoneOffset;
import java.time.format.DateTimeParseException;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.Comparator;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import java.util.function.Function;
import java.util.regex.Pattern;

/**
 * 统一同步网关服务实现
 * <p>
 * 按 {@code accountBookId} 分桶并在独立事务中处理每个账本的同步操作，桶内按外键依赖拓扑稳定排序；
 * 严格遵循幂等去重、时钟偏移钳制、输入码点硬校验、全实体 LWW 合并、预算业务键收敛与导入批次原子撤销规则；
 * 仅对合法操作写入 {@code sync_client_operations} 并分配连续事件序号，事务内发布 {@link BookSyncedEvent} 供提交后唤醒。
 */
@Slf4j
@Service
@RequiredArgsConstructor
public class SyncServiceImpl implements SyncService {

    /**
     * 预算作用域键合法格式：DEFAULT 或 YYYY-MM
     */
    private static final Pattern BUDGET_SCOPE_PATTERN = Pattern.compile("^(DEFAULT|\\d{4}-(0[1-9]|1[0-2]))$");

    /**
     * 账单防重指纹硬上限（码点），与数据库列宽一致
     */
    private static final int DEDUP_HASH_MAX = 64;

    /**
     * 分类与支付方式语义色板 / 图标标识硬上限（码点）
     */
    private static final int ICON_OR_COLOR_KEY_MAX = 64;

    /**
     * 分类语义色板标识硬上限（码点）
     */
    private static final int COLOR_KEY_MAX = 32;

    private final AccountBookMapper accountBookMapper;
    private final AccountBookMemberMapper accountBookMemberMapper;
    private final AccountBookEventCursorMapper accountBookEventCursorMapper;
    private final AccountBookEventMapper accountBookEventMapper;
    private final SyncClientOperationMapper syncClientOperationMapper;
    private final CategoryMapper categoryMapper;
    private final PaymentMethodMapper paymentMethodMapper;
    private final ImportBatchMapper importBatchMapper;
    private final BillMapper billMapper;
    private final BudgetMapper budgetMapper;
    private final BillAttachmentMapper billAttachmentMapper;
    private final MediaAssetMapper mediaAssetMapper;
    private final TransactionTemplate transactionTemplate;
    private final Clock clock;
    private final ObjectMapper objectMapper;
    private final ApplicationEventPublisher eventPublisher;

    /**
     * 处理批量同步推送请求
     * <p>
     * 先将请求按账本分桶并保留每条操作的原始下标，逐桶独立事务处理，最终按原始输入顺序还原响应列表。
     *
     * @param req 批量同步推送请求体
     * @return 逐条处理结果与各账本最新游标水位
     */
    @Override
    public SyncPushResp push(SyncPushReq req) {
        UUID currentUserId = AuthContextUtils.requireCurrentUserId();
        List<SyncPushOpReq> operations = req.getOperations();
        SyncPushOpResultResp[] slots = new SyncPushOpResultResp[operations.size()];
        Map<UUID, List<IndexedOp>> buckets = new LinkedHashMap<>();
        for (int index = 0; index < operations.size(); index++) {
            SyncPushOpReq op = operations.get(index);
            slots[index] = SyncPushOpResultResp.builder()
                    .clientOpId(op.getClientOpId())
                    .accountBookId(op.getAccountBookId())
                    .entityType(op.getEntityType())
                    .entityId(op.getEntityId())
                    .build();
            buckets.computeIfAbsent(op.getAccountBookId(), key -> new ArrayList<>()).add(new IndexedOp(index, op));
        }

        Map<UUID, Long> bookLatestSeqs = new LinkedHashMap<>();
        for (Map.Entry<UUID, List<IndexedOp>> entry : buckets.entrySet()) {
            processBookBucket(entry.getKey(), entry.getValue(), currentUserId, slots, bookLatestSeqs);
        }

        int appliedCount = 0;
        int duplicateCount = 0;
        int ignoredCount = 0;
        int rejectedCount = 0;
        for (SyncPushOpResultResp slot : slots) {
            switch (slot.getStatus()) {
                case APPLIED -> appliedCount++;
                case DUPLICATE_ACCEPTED -> duplicateCount++;
                case IGNORED_STALE -> ignoredCount++;
                case REJECTED -> rejectedCount++;
            }
        }
        log.info("同步推送批处理完成，userId={}，操作总数={}，涉及账本数={}，成功={}，重复={}，忽略={}，拒绝={}",
                currentUserId, operations.size(), buckets.size(), appliedCount, duplicateCount, ignoredCount, rejectedCount);
        return SyncPushResp.builder()
                .results(Arrays.asList(slots))
                .bookLatestSeqs(bookLatestSeqs)
                .build();
    }

    /**
     * 处理单个账本桶：校验成员权限、识别新账本认领条件并进入独立事务
     *
     * @param bookId 账本 ID
     * @param ops 该账本下的操作集合
     * @param currentUserId 当前操作用户 ID
     * @param slots 全局响应槽位数组（按原始输入下标定位）
     * @param bookLatestSeqs 各账本最新游标水位收集映射
     */
    private void processBookBucket(UUID bookId, List<IndexedOp> ops, UUID currentUserId, SyncPushOpResultResp[] slots, Map<UUID, Long> bookLatestSeqs) {
        AccountBook existingBook = accountBookMapper.selectOneById(bookId);
        if (existingBook == null) {
            IndexedOp claimOp = findClaimOp(bookId, ops, currentUserId);
            if (claimOp == null) {
                for (IndexedOp indexedOp : ops) {
                    fillRejected(slots[indexedOp.index()], ErrorCode.BOOK_ACCESS_REVOKED.getCode(), ErrorCode.BOOK_ACCESS_REVOKED.getDefaultMessage());
                }
                return;
            }
            processBucketInTransaction(bookId, ops, currentUserId, BookMemberRole.OWNER, true, slots, bookLatestSeqs);
            return;
        }

        AccountBookMember member = accountBookMemberMapper.findByBookAndUser(bookId, currentUserId);
        if (member == null || member.getStatus() != BookMemberStatus.ACTIVE) {
            for (IndexedOp indexedOp : ops) {
                SyncPushOpResultResp slot = slots[indexedOp.index()];
                if (syncClientOperationMapper.existsByUserAndClientOpId(currentUserId, indexedOp.op().getClientOpId())) {
                    fillDuplicate(slot);
                } else {
                    fillRejected(slot, ErrorCode.BOOK_ACCESS_REVOKED.getCode(), ErrorCode.BOOK_ACCESS_REVOKED.getDefaultMessage());
                }
            }
            return;
        }
        processBucketInTransaction(bookId, ops, currentUserId, member.getRole(), false, slots, bookLatestSeqs);
    }

    /**
     * 在独立事务中处理单个账本桶的全部操作并分配连续事件序号
     *
     * @param bookId 账本 ID
     * @param ops 该账本下的操作集合
     * @param currentUserId 当前操作用户 ID
     * @param memberRole 当前用户在账本中的角色
     * @param claimedNewBook 是否为本批次新认领账本
     * @param slots 全局响应槽位数组
     * @param bookLatestSeqs 各账本最新游标水位收集映射
     */
    private void processBucketInTransaction(UUID bookId, List<IndexedOp> ops, UUID currentUserId, BookMemberRole memberRole, boolean claimedNewBook, SyncPushOpResultResp[] slots, Map<UUID, Long> bookLatestSeqs) {
        transactionTemplate.execute(status -> {
            OffsetDateTime serverNow = OffsetDateTime.now(clock).withOffsetSameInstant(ZoneOffset.UTC);
            List<IndexedOp> sortedOps = new ArrayList<>(ops);
            sortedOps.sort(Comparator.comparingInt((IndexedOp item) -> operationPriority(item.op(), bookId, claimedNewBook))
                    .thenComparingInt(IndexedOp::index));
            List<PendingEvent> pendingEvents = new ArrayList<>();
            boolean claimedBookReady = !claimedNewBook;
            for (IndexedOp indexedOp : sortedOps) {
                SyncPushOpReq op = indexedOp.op();
                SyncPushOpResultResp slot = slots[indexedOp.index()];
                boolean claimOp = claimedNewBook && isClaimOperation(op, bookId);
                if (claimedNewBook && !claimOp && !claimedBookReady) {
                    fillRejected(slot, ErrorCode.BOOK_ACCESS_REVOKED.getCode(), ErrorCode.BOOK_ACCESS_REVOKED.getDefaultMessage());
                    continue;
                }
                try {
                    processOperation(op, slot, bookId, currentUserId, memberRole, serverNow, pendingEvents);
                } catch (BizException ex) {
                    fillRejected(slot, ex.getErrorCode().getCode(), ex.getMessage());
                }
                if (claimOp) {
                    if (slot.getStatus() == SyncOpResultStatus.APPLIED) {
                        insertOwnerMemberAndInitCursor(bookId, currentUserId, serverNow);
                        claimedBookReady = true;
                    } else {
                        claimedBookReady = accountBookMapper.selectOneById(bookId) != null;
                    }
                }
            }

            int eventCount = pendingEvents.size();
            if (eventCount > 0) {
                Long endSeq = accountBookEventCursorMapper.allocateSeqRange(bookId, eventCount, serverNow);
                if (endSeq == null) {
                    accountBookEventCursorMapper.initCursorIfAbsent(bookId, serverNow);
                    endSeq = accountBookEventCursorMapper.allocateSeqRange(bookId, eventCount, serverNow);
                }
                if (endSeq == null) {
                    throw new IllegalStateException("账本事件游标初始化失败，accountBookId=" + bookId);
                }
                long startSeq = endSeq - eventCount + 1;
                for (int eventIndex = 0; eventIndex < eventCount; eventIndex++) {
                    PendingEvent pending = pendingEvents.get(eventIndex);
                    long seq = startSeq + eventIndex;
                    pending.result().setSeq(seq);
                    AccountBookEvent event = AccountBookEvent.builder()
                            .accountBookId(bookId)
                            .seq(seq)
                            .entityType(pending.entityType())
                            .entityId(pending.entityId())
                            .opType(pending.opType())
                            .payloadJson(pending.payloadJson())
                            .clientOpId(pending.clientOpId())
                            .operatorUserId(currentUserId)
                            .createdAt(serverNow)
                            .build();
                    accountBookEventMapper.insert(event);
                }
                bookLatestSeqs.put(bookId, endSeq);
                eventPublisher.publishEvent(new BookSyncedEvent(bookId, currentUserId, endSeq));
            } else {
                AccountBookEventCursor cursor = accountBookEventCursorMapper.selectOneById(bookId);
                if (cursor != null) {
                    bookLatestSeqs.put(bookId, cursor.getNextSeq());
                }
            }
            return null;
        });
    }

    /**
     * 处理单条同步操作：幂等预检、时钟钳制、权限校验后分派至写入/删除/撤销分支
     *
     * @param op 同步操作请求项
     * @param slot 对应响应槽位
     * @param bookId 目标账本 ID
     * @param userId 当前操作用户 ID
     * @param memberRole 当前用户角色
     * @param serverNow 服务端当前 UTC 时间
     * @param pendingEvents 待写入事件收集列表
     */
    private void processOperation(SyncPushOpReq op, SyncPushOpResultResp slot, UUID bookId, UUID userId, BookMemberRole memberRole,
                                  OffsetDateTime serverNow, List<PendingEvent> pendingEvents) {
        // 步骤 1：幂等预检查，已受理过的操作直接返回重复接受且不参与后续校验与写入
        if (syncClientOperationMapper.existsByUserAndClientOpId(userId, op.getClientOpId())) {
            fillDuplicate(slot);
            return;
        }
        // 步骤 2：客户端更新时间钳制，超前服务端超过容忍阈值时钳制为服务端 UTC
        OffsetDateTime effectiveUpdatedAt = SyncClockUtils.clampUpdatedAt(op.getClientUpdatedAt(), clock).effectiveUpdatedAt();
        // 步骤 3：账本实体一致性与细粒度角色保护及操作组合合法性校验
        if (op.getEntityType() == SyncEntityType.ACCOUNT_BOOK) {
            if (!bookId.equals(op.getEntityId())) {
                throw new BizException(ErrorCode.VALIDATION_ERROR, "账本操作的 entityId 必须与 accountBookId 一致");
            }
            if (op.getOpType() == SyncOpType.UPSERT && memberRole != BookMemberRole.OWNER && memberRole != BookMemberRole.ADMIN) {
                throw new BizException(ErrorCode.FORBIDDEN, "仅账本所有者或管理员可修改账本信息");
            }
            if (op.getOpType() == SyncOpType.DELETE && memberRole != BookMemberRole.OWNER) {
                throw new BizException(ErrorCode.FORBIDDEN, "仅账本所有者可删除账本");
            }
        }
        if (op.getOpType() == SyncOpType.IMPORT_BATCH_ROLLBACK && op.getEntityType() != SyncEntityType.IMPORT_BATCH) {
            throw new BizException(ErrorCode.VALIDATION_ERROR, "IMPORT_BATCH_ROLLBACK 仅允许操作 IMPORT_BATCH 实体");
        }
        if (op.getOpType() == SyncOpType.DELETE && op.getEntityType() == SyncEntityType.IMPORT_BATCH) {
            throw new BizException(ErrorCode.VALIDATION_ERROR, "导入批次不支持 DELETE，请使用 IMPORT_BATCH_ROLLBACK");
        }
        switch (op.getOpType()) {
            case UPSERT -> handleUpsert(op, slot, bookId, userId, effectiveUpdatedAt, serverNow, pendingEvents);
            case DELETE -> handleDelete(op, slot, bookId, userId, effectiveUpdatedAt, serverNow, pendingEvents);
            case IMPORT_BATCH_ROLLBACK -> handleRollback(op, slot, bookId, userId, effectiveUpdatedAt, serverNow, pendingEvents);
        }
    }

    /**
     * 处理 UPSERT 操作：清洗硬校验、幂等写入后执行 LWW 落库并收集事件
     *
     * @param op 同步操作请求项
     * @param slot 对应响应槽位
     * @param bookId 目标账本 ID
     * @param userId 当前操作用户 ID
     * @param effectiveUpdatedAt 钳制后的生效更新时间
     * @param serverNow 服务端当前 UTC 时间
     * @param pendingEvents 待写入事件收集列表
     */
    private void handleUpsert(SyncPushOpReq op, SyncPushOpResultResp slot, UUID bookId, UUID userId, OffsetDateTime effectiveUpdatedAt,
                              OffsetDateTime serverNow, List<PendingEvent> pendingEvents) {
        Object entity = switch (op.getEntityType()) {
            case ACCOUNT_BOOK -> buildAccountBook(op, bookId, userId, effectiveUpdatedAt);
            case CATEGORY -> buildCategory(op, bookId, userId, effectiveUpdatedAt);
            case PAYMENT_METHOD -> buildPaymentMethod(op, bookId, userId, effectiveUpdatedAt);
            case IMPORT_BATCH -> buildImportBatch(op, bookId, userId, effectiveUpdatedAt);
            case BILL -> buildBill(op, bookId, userId, effectiveUpdatedAt);
            case BUDGET -> buildBudget(op, bookId, userId, effectiveUpdatedAt);
            case BILL_ATTACHMENT -> buildBillAttachment(op, bookId, userId, effectiveUpdatedAt);
        };
        if (!acceptClientOperation(userId, op.getClientOpId(), bookId, serverNow)) {
            fillDuplicate(slot);
            return;
        }
        if (op.getEntityType() == SyncEntityType.BUDGET) {
            Budget winningBudget = budgetMapper.upsertLwwReturning((Budget) entity);
            if (winningBudget == null) {
                fillIgnoredStale(slot);
                return;
            }
            slot.setStatus(SyncOpResultStatus.APPLIED);
            slot.setResolvedEntityId(winningBudget.getId());
            pendingEvents.add(new PendingEvent(slot, SyncEntityType.BUDGET, winningBudget.getId(), SyncOpType.UPSERT, op.getClientOpId(), serialize(winningBudget)));
            return;
        }
        int affectedRows = switch (op.getEntityType()) {
            case ACCOUNT_BOOK -> accountBookMapper.upsertLww((AccountBook) entity);
            case CATEGORY -> categoryMapper.upsertLww((Category) entity);
            case PAYMENT_METHOD -> paymentMethodMapper.upsertLww((PaymentMethod) entity);
            case IMPORT_BATCH -> importBatchMapper.upsertLww((ImportBatch) entity);
            case BILL -> billMapper.upsertLww((Bill) entity);
            case BILL_ATTACHMENT -> billAttachmentMapper.upsertLww((BillAttachment) entity);
            case BUDGET -> throw new IllegalStateException("预算分支不应到达普通实体写入流程");
        };
        if (affectedRows == 0) {
            fillIgnoredStale(slot);
            return;
        }
        // 回查落库后的真实实体快照，保证 ownerUserId / type / createdByUserId / createdAt 等不可变列在事件流中零失真
        Object persistedSnapshot = switch (op.getEntityType()) {
            case ACCOUNT_BOOK -> accountBookMapper.selectOneById(op.getEntityId());
            case CATEGORY -> categoryMapper.selectOneById(op.getEntityId());
            case PAYMENT_METHOD -> paymentMethodMapper.selectOneById(op.getEntityId());
            case IMPORT_BATCH -> importBatchMapper.selectOneById(op.getEntityId());
            case BILL -> billMapper.selectOneById(op.getEntityId());
            case BILL_ATTACHMENT -> billAttachmentMapper.selectOneById(op.getEntityId());
            case BUDGET -> throw new IllegalStateException("预算分支不应到达普通实体快照回查");
        };
        slot.setStatus(SyncOpResultStatus.APPLIED);
        slot.setResolvedEntityId(op.getEntityId());
        pendingEvents.add(new PendingEvent(slot, op.getEntityType(), op.getEntityId(), SyncOpType.UPSERT, op.getClientOpId(), serialize(persistedSnapshot != null ? persistedSnapshot : entity)));
    }

    /**
     * 处理 DELETE 操作：按 LWW 安全写入软删除墓碑并序列化删除后的最新快照
     *
     * @param op 同步操作请求项
     * @param slot 对应响应槽位
     * @param bookId 目标账本 ID
     * @param userId 当前操作用户 ID
     * @param effectiveUpdatedAt 钳制后的生效更新时间
     * @param serverNow 服务端当前 UTC 时间
     * @param pendingEvents 待写入事件收集列表
     */
    private void handleDelete(SyncPushOpReq op, SyncPushOpResultResp slot, UUID bookId, UUID userId, OffsetDateTime effectiveUpdatedAt,
                              OffsetDateTime serverNow, List<PendingEvent> pendingEvents) {
        String budgetScopeKey = null;
        if (op.getEntityType() == SyncEntityType.BUDGET) {
            JsonNode payload = op.getPayload();
            if (payload != null && payload.isObject()) {
                String rawScopeKey = readString(payload, "budgetScopeKey");
                if (rawScopeKey != null && !rawScopeKey.isBlank()) {
                    budgetScopeKey = validateBudgetScopeKey(rawScopeKey);
                }
            }
        }
        if (!acceptClientOperation(userId, op.getClientOpId(), bookId, serverNow)) {
            fillDuplicate(slot);
            return;
        }
        if (op.getEntityType() == SyncEntityType.BUDGET) {
            Budget existingById = budgetMapper.selectOneById(op.getEntityId());
            Budget winningBudget;
            if (existingById != null && bookId.equals(existingById.getAccountBookId())) {
                winningBudget = budgetMapper.softDeleteLwwById(bookId, op.getEntityId(), effectiveUpdatedAt, effectiveUpdatedAt);
            } else if (existingById != null) {
                winningBudget = null;
            } else if (budgetScopeKey != null) {
                winningBudget = budgetMapper.softDeleteLwwByScope(bookId, budgetScopeKey, effectiveUpdatedAt, effectiveUpdatedAt);
            } else {
                winningBudget = null;
            }
            if (winningBudget == null) {
                fillIgnoredStale(slot);
                return;
            }
            slot.setStatus(SyncOpResultStatus.APPLIED);
            slot.setResolvedEntityId(winningBudget.getId());
            pendingEvents.add(new PendingEvent(slot, SyncEntityType.BUDGET, winningBudget.getId(), SyncOpType.DELETE, op.getClientOpId(), serialize(winningBudget)));
            return;
        }
        if (op.getEntityType() == SyncEntityType.ACCOUNT_BOOK) {
            if (!bookId.equals(op.getEntityId())) {
                fillIgnoredStale(slot);
                return;
            }
            int affectedRows = accountBookMapper.softDeleteLww(bookId, effectiveUpdatedAt, effectiveUpdatedAt);
            if (affectedRows == 0) {
                fillIgnoredStale(slot);
                return;
            }
            AccountBook deletedBook = accountBookMapper.selectOneById(bookId);
            slot.setStatus(SyncOpResultStatus.APPLIED);
            slot.setResolvedEntityId(bookId);
            pendingEvents.add(new PendingEvent(slot, SyncEntityType.ACCOUNT_BOOK, bookId, SyncOpType.DELETE, op.getClientOpId(), serialize(deletedBook)));
            return;
        }
        UUID entityId = op.getEntityId();
        int affectedRows = switch (op.getEntityType()) {
            case CATEGORY -> categoryMapper.softDeleteLww(entityId, bookId, effectiveUpdatedAt, effectiveUpdatedAt);
            case PAYMENT_METHOD -> paymentMethodMapper.softDeleteLww(entityId, bookId, effectiveUpdatedAt, effectiveUpdatedAt);
            case BILL -> billMapper.softDeleteLww(entityId, bookId, effectiveUpdatedAt, effectiveUpdatedAt);
            case BILL_ATTACHMENT -> billAttachmentMapper.softDeleteLww(entityId, bookId, effectiveUpdatedAt, effectiveUpdatedAt);
            case ACCOUNT_BOOK, BUDGET, IMPORT_BATCH -> throw new IllegalStateException("该实体类型不应到达常规软删除流程");
        };
        if (affectedRows == 0) {
            fillIgnoredStale(slot);
            return;
        }
        Object snapshot = switch (op.getEntityType()) {
            case CATEGORY -> categoryMapper.selectOneById(entityId);
            case PAYMENT_METHOD -> paymentMethodMapper.selectOneById(entityId);
            case BILL -> billMapper.selectOneById(entityId);
            case BILL_ATTACHMENT -> billAttachmentMapper.selectOneById(entityId);
            case ACCOUNT_BOOK, BUDGET, IMPORT_BATCH -> throw new IllegalStateException("该实体类型不应到达常规软删除快照读取");
        };
        slot.setStatus(SyncOpResultStatus.APPLIED);
        slot.setResolvedEntityId(entityId);
        pendingEvents.add(new PendingEvent(slot, op.getEntityType(), entityId, SyncOpType.DELETE, op.getClientOpId(), serialize(snapshot)));
    }

    /**
     * 处理 IMPORT_BATCH_ROLLBACK 操作：同事务原子软删批次账单、回写 rolled_back_at 并追加单条事件
     *
     * @param op 同步操作请求项
     * @param slot 对应响应槽位
     * @param bookId 目标账本 ID
     * @param userId 当前操作用户 ID
     * @param effectiveUpdatedAt 钳制后的生效更新时间
     * @param serverNow 服务端当前 UTC 时间
     * @param pendingEvents 待写入事件收集列表
     */
    private void handleRollback(SyncPushOpReq op, SyncPushOpResultResp slot, UUID bookId, UUID userId, OffsetDateTime effectiveUpdatedAt,
                                OffsetDateTime serverNow, List<PendingEvent> pendingEvents) {
        ImportBatch batch = importBatchMapper.selectOneById(op.getEntityId());
        if (batch == null || !bookId.equals(batch.getAccountBookId())) {
            throw new BizException(ErrorCode.NOT_FOUND, "目标导入批次不存在或不属于当前账本");
        }
        if (!acceptClientOperation(userId, op.getClientOpId(), bookId, serverNow)) {
            fillDuplicate(slot);
            return;
        }
        int affectedBillCount = billMapper.softDeleteByImportBatch(bookId, op.getEntityId(), userId, effectiveUpdatedAt, effectiveUpdatedAt);
        importBatchMapper.markRolledBack(bookId, op.getEntityId(), effectiveUpdatedAt, effectiveUpdatedAt);
        ImportBatch updatedBatch = importBatchMapper.selectOneById(op.getEntityId());
        OffsetDateTime rolledBackAt = updatedBatch != null && updatedBatch.getRolledBackAt() != null ? updatedBatch.getRolledBackAt() : effectiveUpdatedAt;
        Map<String, Object> payloadMap = new LinkedHashMap<>();
        payloadMap.put("batchId", op.getEntityId().toString());
        payloadMap.put("accountBookId", bookId.toString());
        payloadMap.put("rolledBackAt", rolledBackAt.toString());
        payloadMap.put("updatedAt", effectiveUpdatedAt.toString());
        payloadMap.put("affectedBillCount", affectedBillCount);
        slot.setStatus(SyncOpResultStatus.APPLIED);
        slot.setResolvedEntityId(op.getEntityId());
        pendingEvents.add(new PendingEvent(slot, SyncEntityType.IMPORT_BATCH, op.getEntityId(), SyncOpType.IMPORT_BATCH_ROLLBACK, op.getClientOpId(), serialize(payloadMap)));
    }

    /**
     * 幂等写入客户端操作受理记录
     *
     * @param userId 当前操作用户 ID
     * @param clientOpId 客户端操作 ID
     * @param bookId 目标账本 ID
     * @param serverNow 服务端当前 UTC 时间
     * @return 首次受理返回 true，已存在相同幂等键返回 false
     */
    private boolean acceptClientOperation(UUID userId, String clientOpId, UUID bookId, OffsetDateTime serverNow) {
        SyncClientOperation operation = SyncClientOperation.builder()
                .userId(userId)
                .clientOpId(clientOpId)
                .accountBookId(bookId)
                .status("accepted")
                .createdAt(serverNow)
                .build();
        return syncClientOperationMapper.insertIfAbsent(operation) == 1;
    }

    /**
     * 为自动认领的新账本创建所有者活跃成员记录并初始化事件游标
     *
     * @param bookId 新账本 ID
     * @param userId 认领用户 ID
     * @param serverNow 服务端当前 UTC 时间
     */
    private void insertOwnerMemberAndInitCursor(UUID bookId, UUID userId, OffsetDateTime serverNow) {
        AccountBookMember ownerMember = AccountBookMember.builder()
                .id(UuidV7Utils.nextId())
                .accountBookId(bookId)
                .userId(userId)
                .role(BookMemberRole.OWNER)
                .memberNickname(null)
                .status(BookMemberStatus.ACTIVE)
                .joinedAt(serverNow)
                .removeReason(null)
                .updatedAt(serverNow)
                .build();
        accountBookMemberMapper.insert(ownerMember);
        accountBookEventCursorMapper.initCursorIfAbsent(bookId, serverNow);
    }

    /**
     * 在当前账本桶中查找满足自动认领条件的新账本创建操作
     *
     * @param bookId 目标账本 ID
     * @param ops 账本桶内操作集合
     * @param currentUserId 当前操作用户 ID
     * @return 满足认领条件的操作包装，未找到时返回 null
     */
    private IndexedOp findClaimOp(UUID bookId, List<IndexedOp> ops, UUID currentUserId) {
        for (IndexedOp indexedOp : ops) {
            SyncPushOpReq op = indexedOp.op();
            if (!isClaimOperation(op, bookId)) {
                continue;
            }
            JsonNode payload = op.getPayload();
            if (payload != null && payload.isObject()) {
                JsonNode ownerNode = payload.get("ownerUserId");
                if (ownerNode != null && !ownerNode.isNull()) {
                    if (!ownerNode.isString()) {
                        continue;
                    }
                    try {
                        UUID ownerUserId = UUID.fromString(ownerNode.stringValue().strip());
                        if (!currentUserId.equals(ownerUserId)) {
                            continue;
                        }
                    } catch (IllegalArgumentException ex) {
                        continue;
                    }
                }
            }
            return indexedOp;
        }
        return null;
    }

    /**
     * 判断操作是否为新账本认领操作（针对目标账本的 ACCOUNT_BOOK UPSERT）
     *
     * @param op 同步操作请求项
     * @param bookId 目标账本 ID
     * @return 属于新账本认领操作时返回 true
     */
    private boolean isClaimOperation(SyncPushOpReq op, UUID bookId) {
        return op.getEntityType() == SyncEntityType.ACCOUNT_BOOK
                && op.getOpType() == SyncOpType.UPSERT
                && bookId.equals(op.getEntityId());
    }

    /**
     * 计算操作在账本桶内的拓扑排序优先级
     *
     * @param op 同步操作请求项
     * @param bookId 目标账本 ID
     * @param claimedNewBook 是否为本批次新认领账本
     * @return 排序优先级数值，数值越小越先执行
     */
    private int operationPriority(SyncPushOpReq op, UUID bookId, boolean claimedNewBook) {
        if (claimedNewBook && isClaimOperation(op, bookId)) {
            return 0;
        }
        if (op.getOpType() == SyncOpType.IMPORT_BATCH_ROLLBACK) {
            return 4;
        }
        return switch (op.getEntityType()) {
            case ACCOUNT_BOOK -> 1;
            case CATEGORY, PAYMENT_METHOD, IMPORT_BATCH -> 2;
            case BILL, BUDGET -> 3;
            case BILL_ATTACHMENT -> 5;
        };
    }

    /**
     * 解析并校验账本实体载荷（强制所有者与个人账本类型，校验封面媒体访问权限）
     *
     * @param op 同步操作请求项
     * @param bookId 目标账本 ID
     * @param userId 当前操作用户 ID
     * @param effectiveUpdatedAt 生效更新时间
     * @return 构造完成的账本实体
     */
    private AccountBook buildAccountBook(SyncPushOpReq op, UUID bookId, UUID userId, OffsetDateTime effectiveUpdatedAt) {
        JsonNode payload = requireObjectPayload(op);
        String name = InputSanitizer.sanitizeSingleLine(readString(payload, "name"), InputSanitizer.BOOK_NAME_MAX, true, "账本名称");
        String description = InputSanitizer.sanitizeMultiline(readString(payload, "description"), InputSanitizer.BOOK_DESCRIPTION_MAX, false, "账本描述");
        UUID coverAssetId = readUuid(payload, "coverAssetId", "账本封面媒体 ID");
        if (coverAssetId != null) {
            verifyMediaAssetAccessible(coverAssetId, bookId, userId, "账本封面");
        }
        Integer sortOrder = readInteger(payload, "sortOrder", 0);
        OffsetDateTime createdAt = readDateTime(payload, "createdAt", effectiveUpdatedAt);
        OffsetDateTime deletedAt = readDateTime(payload, "deletedAt", null);
        return AccountBook.builder()
                .id(op.getEntityId())
                .name(name)
                .description(description)
                .coverAssetId(coverAssetId)
                .type(BookType.PERSONAL)
                .ownerUserId(userId)
                .sortOrder(sortOrder)
                .createdAt(createdAt)
                .updatedAt(effectiveUpdatedAt)
                .deletedAt(deletedAt)
                .build();
    }

    /**
     * 解析并校验分类实体载荷
     *
     * @param op 同步操作请求项
     * @param bookId 目标账本 ID
     * @param userId 当前操作用户 ID
     * @param effectiveUpdatedAt 生效更新时间
     * @return 构造完成的分类实体
     */
    private Category buildCategory(SyncPushOpReq op, UUID bookId, UUID userId, OffsetDateTime effectiveUpdatedAt) {
        JsonNode payload = requireObjectPayload(op);
        TransactionType transactionType = readEnum(payload, "transactionType", "收支方向", TransactionType::fromJson);
        if (transactionType == null) {
            throw new BizException(ErrorCode.VALIDATION_ERROR, "分类收支方向不能为空");
        }
        String name = InputSanitizer.sanitizeSingleLine(readString(payload, "name"), InputSanitizer.CATEGORY_NAME_MAX, true, "分类名称");
        String iconKey = InputSanitizer.sanitizeSingleLine(readString(payload, "iconKey"), ICON_OR_COLOR_KEY_MAX, true, "分类图标标识");
        String colorKey = InputSanitizer.sanitizeSingleLine(readString(payload, "colorKey"), COLOR_KEY_MAX, false, "分类色板标识");
        Integer sortOrder = readInteger(payload, "sortOrder", 0);
        Boolean isArchived = readBoolean(payload, "isArchived", Boolean.FALSE);
        OffsetDateTime createdAt = readDateTime(payload, "createdAt", effectiveUpdatedAt);
        OffsetDateTime deletedAt = readDateTime(payload, "deletedAt", null);
        return Category.builder()
                .id(op.getEntityId())
                .accountBookId(bookId)
                .transactionType(transactionType)
                .name(name)
                .iconKey(iconKey)
                .colorKey(colorKey)
                .sortOrder(sortOrder)
                .isArchived(isArchived)
                .createdByUserId(userId)
                .createdAt(createdAt)
                .updatedAt(effectiveUpdatedAt)
                .deletedAt(deletedAt)
                .build();
    }

    /**
     * 解析并校验支付方式实体载荷
     *
     * @param op 同步操作请求项
     * @param bookId 目标账本 ID
     * @param userId 当前操作用户 ID
     * @param effectiveUpdatedAt 生效更新时间
     * @return 构造完成的支付方式实体
     */
    private PaymentMethod buildPaymentMethod(SyncPushOpReq op, UUID bookId, UUID userId, OffsetDateTime effectiveUpdatedAt) {
        JsonNode payload = requireObjectPayload(op);
        String name = InputSanitizer.sanitizeSingleLine(readString(payload, "name"), InputSanitizer.PAYMENT_METHOD_NAME_MAX, true, "支付方式名称");
        String iconKey = InputSanitizer.sanitizeSingleLine(readString(payload, "iconKey"), ICON_OR_COLOR_KEY_MAX, true, "支付方式图标标识");
        Integer sortOrder = readInteger(payload, "sortOrder", 0);
        Boolean isArchived = readBoolean(payload, "isArchived", Boolean.FALSE);
        OffsetDateTime createdAt = readDateTime(payload, "createdAt", effectiveUpdatedAt);
        OffsetDateTime deletedAt = readDateTime(payload, "deletedAt", null);
        return PaymentMethod.builder()
                .id(op.getEntityId())
                .accountBookId(bookId)
                .name(name)
                .iconKey(iconKey)
                .sortOrder(sortOrder)
                .isArchived(isArchived)
                .createdByUserId(userId)
                .createdAt(createdAt)
                .updatedAt(effectiveUpdatedAt)
                .deletedAt(deletedAt)
                .build();
    }

    /**
     * 解析并校验导入批次实体载荷
     *
     * @param op 同步操作请求项
     * @param bookId 目标账本 ID
     * @param userId 当前操作用户 ID
     * @param effectiveUpdatedAt 生效更新时间
     * @return 构造完成的导入批次实体
     */
    private ImportBatch buildImportBatch(SyncPushOpReq op, UUID bookId, UUID userId, OffsetDateTime effectiveUpdatedAt) {
        JsonNode payload = requireObjectPayload(op);
        BillSource source = readEnum(payload, "source", "导入来源", BillSource::fromJson);
        if (source == null) {
            throw new BizException(ErrorCode.VALIDATION_ERROR, "导入来源不能为空");
        }
        String fileName = InputSanitizer.sanitizeSingleLine(readString(payload, "fileName"), InputSanitizer.IMPORT_FILE_NAME_MAX, true, "导入文件名");
        Integer importedCount = readInteger(payload, "importedCount", 0);
        Integer skippedCount = readInteger(payload, "skippedCount", 0);
        if (importedCount < 0 || skippedCount < 0) {
            throw new BizException(ErrorCode.VALIDATION_ERROR, "导入成功与跳过条数不能为负数");
        }
        OffsetDateTime createdAt = readDateTime(payload, "createdAt", effectiveUpdatedAt);
        OffsetDateTime rolledBackAt = readDateTime(payload, "rolledBackAt", null);
        return ImportBatch.builder()
                .id(op.getEntityId())
                .accountBookId(bookId)
                .source(source)
                .fileName(fileName)
                .importedCount(importedCount)
                .skippedCount(skippedCount)
                .createdByUserId(userId)
                .createdAt(createdAt)
                .updatedAt(effectiveUpdatedAt)
                .rolledBackAt(rolledBackAt)
                .build();
    }

    /**
     * 解析并校验账单实体载荷
     *
     * @param op 同步操作请求项
     * @param bookId 目标账本 ID
     * @param userId 当前操作用户 ID
     * @param effectiveUpdatedAt 生效更新时间
     * @return 构造完成的账单实体
     */
    private Bill buildBill(SyncPushOpReq op, UUID bookId, UUID userId, OffsetDateTime effectiveUpdatedAt) {
        JsonNode payload = requireObjectPayload(op);
        TransactionType transactionType = readEnum(payload, "transactionType", "收支方向", TransactionType::fromJson);
        if (transactionType == null) {
            throw new BizException(ErrorCode.VALIDATION_ERROR, "账单收支方向不能为空");
        }
        Long amountCents = readLong(payload, "amountCents");
        InputSanitizer.validateAmountCents(amountCents);
        OffsetDateTime occurredAt = readDateTime(payload, "occurredAt", null);
        if (occurredAt == null) {
            throw new BizException(ErrorCode.VALIDATION_ERROR, "账单发生时间不能为空");
        }
        UUID categoryId = readUuid(payload, "categoryId", "分类 ID");
        UUID paymentMethodId = readUuid(payload, "paymentMethodId", "支付方式 ID");
        String merchant = InputSanitizer.sanitizeSingleLine(readString(payload, "merchant"), InputSanitizer.BILL_MERCHANT_MAX, false, "商户名称");
        String remark = InputSanitizer.sanitizeMultiline(readString(payload, "remark"), InputSanitizer.BILL_REMARK_MAX, false, "账单备注");
        BillSource source = readEnum(payload, "source", "账单来源", BillSource::fromJson);
        if (source == null) {
            source = BillSource.MANUAL;
        }
        String externalRef = InputSanitizer.sanitizeSingleLine(readString(payload, "externalRef"), InputSanitizer.BILL_EXTERNAL_REF_MAX, false, "外部单号");
        String dedupHash = InputSanitizer.sanitizeSingleLine(readString(payload, "dedupHash"), DEDUP_HASH_MAX, false, "防重指纹");
        UUID importBatchId = readUuid(payload, "importBatchId", "导入批次 ID");
        OffsetDateTime createdAt = readDateTime(payload, "createdAt", effectiveUpdatedAt);
        OffsetDateTime deletedAt = readDateTime(payload, "deletedAt", null);
        return Bill.builder()
                .id(op.getEntityId())
                .accountBookId(bookId)
                .transactionType(transactionType)
                .amountCents(amountCents)
                .occurredAt(occurredAt)
                .categoryId(categoryId)
                .paymentMethodId(paymentMethodId)
                .merchant(merchant)
                .remark(remark)
                .source(source)
                .externalRef(externalRef)
                .dedupHash(dedupHash)
                .importBatchId(importBatchId)
                .createdByUserId(userId)
                .updatedByUserId(userId)
                .createdAt(createdAt)
                .updatedAt(effectiveUpdatedAt)
                .deletedAt(deletedAt)
                .build();
    }

    /**
     * 解析并校验月度预算实体载荷
     *
     * @param op 同步操作请求项
     * @param bookId 目标账本 ID
     * @param userId 当前操作用户 ID
     * @param effectiveUpdatedAt 生效更新时间
     * @return 构造完成的预算实体
     */
    private Budget buildBudget(SyncPushOpReq op, UUID bookId, UUID userId, OffsetDateTime effectiveUpdatedAt) {
        JsonNode payload = requireObjectPayload(op);
        String budgetScopeKey = validateBudgetScopeKey(readString(payload, "budgetScopeKey"));
        Long amountCents = readLong(payload, "amountCents");
        InputSanitizer.validateAmountCents(amountCents);
        OffsetDateTime createdAt = readDateTime(payload, "createdAt", effectiveUpdatedAt);
        OffsetDateTime deletedAt = readDateTime(payload, "deletedAt", null);
        return Budget.builder()
                .id(op.getEntityId())
                .accountBookId(bookId)
                .budgetScopeKey(budgetScopeKey)
                .amountCents(amountCents)
                .updatedByUserId(userId)
                .createdAt(createdAt)
                .updatedAt(effectiveUpdatedAt)
                .deletedAt(deletedAt)
                .build();
    }

    /**
     * 解析并校验账单附件关联实体载荷（校验账单归属本账本且媒体资源可访问）
     *
     * @param op 同步操作请求项
     * @param bookId 目标账本 ID
     * @param userId 当前操作用户 ID
     * @param effectiveUpdatedAt 生效更新时间
     * @return 构造完成的账单附件关联实体
     */
    private BillAttachment buildBillAttachment(SyncPushOpReq op, UUID bookId, UUID userId, OffsetDateTime effectiveUpdatedAt) {
        JsonNode payload = requireObjectPayload(op);
        UUID billId = readUuid(payload, "billId", "账单 ID");
        if (billId == null) {
            throw new BizException(ErrorCode.VALIDATION_ERROR, "账单附件关联的账单 ID 不能为空");
        }
        Bill targetBill = billMapper.selectOneById(billId);
        if (targetBill == null || !bookId.equals(targetBill.getAccountBookId())) {
            throw new BizException(ErrorCode.FORBIDDEN, "目标账单不存在或不属于当前账本");
        }
        UUID assetId = readUuid(payload, "assetId", "媒体资源 ID");
        if (assetId == null) {
            throw new BizException(ErrorCode.VALIDATION_ERROR, "账单附件关联的媒体资源 ID 不能为空");
        }
        verifyMediaAssetAccessible(assetId, bookId, userId, "账单附件");
        Integer sortOrder = readInteger(payload, "sortOrder", 0);
        OffsetDateTime createdAt = readDateTime(payload, "createdAt", effectiveUpdatedAt);
        OffsetDateTime deletedAt = readDateTime(payload, "deletedAt", null);
        return BillAttachment.builder()
                .id(op.getEntityId())
                .accountBookId(bookId)
                .billId(billId)
                .assetId(assetId)
                .sortOrder(sortOrder)
                .createdAt(createdAt)
                .updatedAt(effectiveUpdatedAt)
                .deletedAt(deletedAt)
                .build();
    }

    /**
     * 校验媒体资源存在未软删且归属当前用户或当前账本，防止跨账号/跨账本越权引用他人媒体
     *
     * @param assetId 媒体资源 ID
     * @param bookId 当前账本 ID
     * @param userId 当前操作用户 ID
     * @param usageLabel 用途中文名称
     */
    private void verifyMediaAssetAccessible(UUID assetId, UUID bookId, UUID userId, String usageLabel) {
        MediaAsset asset = mediaAssetMapper.findActiveById(assetId);
        boolean authorized = asset != null && (userId.equals(asset.getOwnerUserId()) || bookId.equals(asset.getAccountBookId()));
        if (!authorized) {
            log.warn("同步推送引用未授权媒体资源被拒，userId={}，bookId={}，assetId={}", userId, bookId, assetId);
            throw new BizException(ErrorCode.FORBIDDEN, "无权引用该" + usageLabel + "媒体资源");
        }
    }

    /**
     * 校验并归一化预算作用域键
     *
     * @param raw 原始作用域键
     * @return 去除首尾空白后的合法作用域键
     */
    private String validateBudgetScopeKey(String raw) {
        if (raw == null || raw.isBlank()) {
            throw new BizException(ErrorCode.VALIDATION_ERROR, "预算作用域键不能为空");
        }
        String normalized = raw.strip();
        if (!BUDGET_SCOPE_PATTERN.matcher(normalized).matches()) {
            throw new BizException(ErrorCode.VALIDATION_ERROR, "预算作用域键必须为 DEFAULT 或 YYYY-MM");
        }
        return normalized;
    }

    /**
     * 校验同步操作载荷必须为 JSON 对象
     *
     * @param op 同步操作请求项
     * @return JSON 对象载荷节点
     */
    private JsonNode requireObjectPayload(SyncPushOpReq op) {
        JsonNode payload = op.getPayload();
        if (payload == null || !payload.isObject()) {
            throw new BizException(ErrorCode.VALIDATION_ERROR, "同步操作载荷必须为 JSON 对象");
        }
        return payload;
    }

    /**
     * 读取载荷对象中的字符串字段
     *
     * @param payload JSON 对象载荷
     * @param field 字段名
     * @return 字段字符串值，字段缺失或为 null 时返回 null
     */
    private String readString(JsonNode payload, String field) {
        JsonNode node = payload.get(field);
        if (node == null || node.isNull()) {
            return null;
        }
        if (!node.isString()) {
            throw new BizException(ErrorCode.VALIDATION_ERROR, field + " 必须为字符串");
        }
        return node.stringValue();
    }

    /**
     * 读取载荷对象中的 UUID 字段
     *
     * @param payload JSON 对象载荷
     * @param field 字段名
     * @param label 字段中文名称
     * @return 解析后的 UUID，字段缺失或为 null 时返回 null
     */
    private UUID readUuid(JsonNode payload, String field, String label) {
        String raw = readString(payload, field);
        if (raw == null || raw.isBlank()) {
            return null;
        }
        try {
            return UUID.fromString(raw.strip());
        } catch (IllegalArgumentException ex) {
            throw new BizException(ErrorCode.VALIDATION_ERROR, label + " 格式不正确");
        }
    }

    /**
     * 读取载荷对象中的整数字段
     *
     * @param payload JSON 对象载荷
     * @param field 字段名
     * @param defaultValue 字段缺失时的默认值
     * @return 整数值
     */
    private Integer readInteger(JsonNode payload, String field, int defaultValue) {
        JsonNode node = payload.get(field);
        if (node == null || node.isNull()) {
            return defaultValue;
        }
        if (!node.isIntegralNumber() || !node.canConvertToInt()) {
            throw new BizException(ErrorCode.VALIDATION_ERROR, field + " 必须为整数");
        }
        return node.intValue();
    }

    /**
     * 读取载荷对象中的长整数字段
     *
     * @param payload JSON 对象载荷
     * @param field 字段名
     * @return 长整数值，字段缺失或为 null 时返回 null
     */
    private Long readLong(JsonNode payload, String field) {
        JsonNode node = payload.get(field);
        if (node == null || node.isNull()) {
            return null;
        }
        if (!node.isIntegralNumber() || !node.canConvertToLong()) {
            throw new BizException(ErrorCode.VALIDATION_ERROR, "金额必须为整数分");
        }
        return node.longValue();
    }

    /**
     * 读取载荷对象中的布尔字段
     *
     * @param payload JSON 对象载荷
     * @param field 字段名
     * @param defaultValue 字段缺失时的默认值
     * @return 布尔值
     */
    private Boolean readBoolean(JsonNode payload, String field, Boolean defaultValue) {
        JsonNode node = payload.get(field);
        if (node == null || node.isNull()) {
            return defaultValue;
        }
        if (!node.isBoolean()) {
            throw new BizException(ErrorCode.VALIDATION_ERROR, field + " 必须为布尔值");
        }
        return node.booleanValue();
    }

    /**
     * 读取载荷对象中的时间字段
     *
     * @param payload JSON 对象载荷
     * @param field 字段名
     * @param defaultValue 字段缺失时的默认值
     * @return 解析并归一化为 UTC 的时间，字段缺失或为 null 时返回默认值
     */
    private OffsetDateTime readDateTime(JsonNode payload, String field, OffsetDateTime defaultValue) {
        String raw = readString(payload, field);
        if (raw == null || raw.isBlank()) {
            return defaultValue;
        }
        try {
            return OffsetDateTime.parse(raw.strip()).withOffsetSameInstant(ZoneOffset.UTC);
        } catch (DateTimeParseException ex) {
            throw new BizException(ErrorCode.VALIDATION_ERROR, field + " 时间格式不正确");
        }
    }

    /**
     * 读取载荷对象中的枚举字段并统一映射业务异常
     *
     * @param payload JSON 对象载荷
     * @param field 字段名
     * @param label 字段中文名称
     * @param parser 枚举反序列化函数
     * @param <E> 枚举类型
     * @return 枚举值，字段缺失或为空白时返回 null
     */
    private <E> E readEnum(JsonNode payload, String field, String label, Function<String, E> parser) {
        String raw = readString(payload, field);
        if (raw == null || raw.isBlank()) {
            return null;
        }
        try {
            return parser.apply(raw);
        } catch (IllegalArgumentException ex) {
            throw new BizException(ErrorCode.VALIDATION_ERROR, label + " 取值非法");
        }
    }

    /**
     * 将实体或事件载荷序列化为 JSON 字符串
     *
     * @param value 待序列化对象
     * @return JSON 字符串
     */
    private String serialize(Object value) {
        try {
            return objectMapper.writeValueAsString(value);
        } catch (JacksonException ex) {
            throw new BizException(ErrorCode.VALIDATION_ERROR, "同步载荷序列化失败", ex);
        }
    }

    /**
     * 标记响应槽位为幂等重复接受
     *
     * @param slot 响应槽位
     */
    private void fillDuplicate(SyncPushOpResultResp slot) {
        slot.setStatus(SyncOpResultStatus.DUPLICATE_ACCEPTED);
    }

    /**
     * 标记响应槽位为旧时间戳或墓碑忽略
     *
     * @param slot 响应槽位
     */
    private void fillIgnoredStale(SyncPushOpResultResp slot) {
        slot.setStatus(SyncOpResultStatus.IGNORED_STALE);
    }

    /**
     * 标记响应槽位为业务拒绝并写入错误码与提示
     *
     * @param slot 响应槽位
     * @param errorCode 语义错误码
     * @param message 提示信息
     */
    private void fillRejected(SyncPushOpResultResp slot, String errorCode, String message) {
        slot.setStatus(SyncOpResultStatus.REJECTED);
        slot.setErrorCode(errorCode);
        slot.setMessage(message);
    }

    /**
     * 保留原始输入下标与操作请求项的桶内包装
     *
     * @param index 客户端输入下标
     * @param op 同步操作请求项
     */
    private record IndexedOp(int index, SyncPushOpReq op) {
    }

    /**
     * 待写入账本事件流的内存事件描述
     *
     * @param result 对应响应槽位（用于回填 seq）
     * @param entityType 被同步实体类型
     * @param entityId 胜出实体 ID
     * @param opType 操作类型
     * @param clientOpId 客户端幂等操作 ID
     * @param payloadJson 完整事件载荷 JSON
     */
    private record PendingEvent(SyncPushOpResultResp result, SyncEntityType entityType, UUID entityId, SyncOpType opType, String clientOpId, String payloadJson) {
    }
}
