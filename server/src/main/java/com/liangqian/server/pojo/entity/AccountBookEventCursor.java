package com.liangqian.server.pojo.entity;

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
 * 账本事件游标表实体（对应表 {@code account_book_event_cursor}）
 * <p>
 * 每个账本一行，通过行级锁或原子更新递增 {@code nextSeq} 分配严格连续的事件水位；
 * 客户端游标低于 {@code minAvailableSeq} 时自动降级全量 Snapshot。
 */
@Data
@Builder
@NoArgsConstructor
@AllArgsConstructor
@Table("account_book_event_cursor")
public class AccountBookEventCursor {

    /**
     * 账本 ID（主键）
     */
    @Id(keyType = KeyType.None)
    private UUID accountBookId;

    /**
     * 下一个待分配事件序号
     */
    private Long nextSeq;

    /**
     * 最小可用事件序号（用于 Snapshot 降级判断）
     */
    private Long minAvailableSeq;

    /**
     * 最后更新时间（UTC）
     */
    private OffsetDateTime updatedAt;
}
