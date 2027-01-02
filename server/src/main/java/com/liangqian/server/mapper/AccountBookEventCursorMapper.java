package com.liangqian.server.mapper;

import com.liangqian.server.pojo.entity.AccountBookEventCursor;
import com.mybatisflex.core.BaseMapper;
import org.apache.ibatis.annotations.Insert;
import org.apache.ibatis.annotations.Mapper;
import org.apache.ibatis.annotations.Param;
import org.apache.ibatis.annotations.Select;
import org.apache.ibatis.annotations.Update;

import java.time.OffsetDateTime;
import java.util.UUID;

/**
 * 账本事件游标表 Mapper
 * <p>
 * 每个账本一行，通过单条 UPDATE 原子递增分配严格连续的事件序号区间，
 * 并支持推进快照降级水位 {@code min_available_seq}。
 */
@Mapper
public interface AccountBookEventCursorMapper extends BaseMapper<AccountBookEventCursor> {

    /**
     * 初始化账本事件游标（已存在时忽略）
     *
     * @param accountBookId 账本 ID
     * @param updatedAt 创建时间（UTC）
     * @return 1 表示首次创建成功，0 表示游标已存在
     */
    @Insert("""
            INSERT INTO account_book_event_cursor (account_book_id, next_seq, min_available_seq, updated_at)
            VALUES (#{accountBookId}, 0, 0, #{updatedAt})
            ON CONFLICT (account_book_id) DO NOTHING
            """)
    int initCursorIfAbsent(@Param("accountBookId") UUID accountBookId, @Param("updatedAt") OffsetDateTime updatedAt);

    /**
     * 原子分配连续事件序号区间并返回区间上界
     * <p>
     * 调用后 {@code next_seq} 增加 {@code delta}，返回的 endSeq 对应的分配区间为
     * {@code [endSeq - delta + 1, endSeq]}。
     *
     * @param accountBookId 账本 ID
     * @param delta 本次申请分配的连续序号数量，必须大于 0
     * @param updatedAt 更新时间（UTC）
     * @return 分配区间的上界（递增后的 {@code next_seq}），游标不存在时返回 null
     */
    @Select("""
            UPDATE account_book_event_cursor
            SET next_seq = next_seq + #{delta}, updated_at = #{updatedAt}
            WHERE account_book_id = #{accountBookId}
            RETURNING next_seq
            """)
    Long allocateSeqRange(@Param("accountBookId") UUID accountBookId,
                          @Param("delta") long delta,
                          @Param("updatedAt") OffsetDateTime updatedAt);

    /**
     * 单调推进最小可用事件序号水位
     *
     * @param accountBookId 账本 ID
     * @param minAvailableSeq 新的最小可用事件序号
     * @param updatedAt 更新时间（UTC）
     * @return 受影响的游标行数
     */
    @Update("""
            UPDATE account_book_event_cursor
            SET min_available_seq = GREATEST(min_available_seq, #{minAvailableSeq}), updated_at = #{updatedAt}
            WHERE account_book_id = #{accountBookId}
            """)
    int advanceMinAvailableSeq(@Param("accountBookId") UUID accountBookId,
                               @Param("minAvailableSeq") long minAvailableSeq,
                               @Param("updatedAt") OffsetDateTime updatedAt);
}
