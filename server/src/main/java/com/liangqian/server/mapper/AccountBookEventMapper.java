package com.liangqian.server.mapper;

import com.liangqian.server.pojo.entity.AccountBookEvent;
import com.mybatisflex.core.BaseMapper;
import org.apache.ibatis.annotations.Mapper;
import org.apache.ibatis.annotations.Param;
import org.apache.ibatis.annotations.Select;

import java.util.List;
import java.util.UUID;

/**
 * 账本同步事件表 Mapper
 * <p>
 * 支撑增量拉取按账本与事件序号水位有序分页查询事件流。
 */
@Mapper
public interface AccountBookEventMapper extends BaseMapper<AccountBookEvent> {

    /**
     * 按事件序号水位增量查询账本事件
     *
     * @param accountBookId 账本 ID
     * @param afterSeq 客户端已同步的游标序号，仅返回 {@code seq > afterSeq} 的事件
     * @param limit 最大返回条数
     * @return 按 {@code seq} 严格升序排列的事件列表
     */
    @Select("""
            SELECT *
            FROM account_book_events
            WHERE account_book_id = #{accountBookId}
              AND seq > #{afterSeq}
            ORDER BY seq ASC
            LIMIT #{limit}
            """)
    List<AccountBookEvent> listDeltaEvents(@Param("accountBookId") UUID accountBookId,
                                           @Param("afterSeq") long afterSeq,
                                           @Param("limit") int limit);
}
