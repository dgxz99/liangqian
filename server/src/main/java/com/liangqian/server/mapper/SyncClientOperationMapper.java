package com.liangqian.server.mapper;

import com.liangqian.server.pojo.entity.SyncClientOperation;
import com.mybatisflex.core.BaseMapper;
import org.apache.ibatis.annotations.Insert;
import org.apache.ibatis.annotations.Mapper;
import org.apache.ibatis.annotations.Param;

/**
 * 客户端操作幂等表 Mapper
 * <p>
 * 采用 {@code (user_id, client_op_id)} 联合主键原子去重，首次受理返回 1，幂等重复返回 0。
 */
@Mapper
public interface SyncClientOperationMapper extends BaseMapper<SyncClientOperation> {

    /**
     * 幂等写入客户端操作受理记录
     *
     * @param entity 待写入的客户端幂等操作记录
     * @return 1 表示首次受理写入成功，0 表示相同用户与客户端操作 ID 已存在
     */
    @Insert("""
            INSERT INTO sync_client_operations (user_id, client_op_id, account_book_id, status, created_at)
            VALUES (
                #{entity.userId},
                #{entity.clientOpId},
                #{entity.accountBookId},
                #{entity.status},
                #{entity.createdAt}
            )
            ON CONFLICT (user_id, client_op_id) DO NOTHING
            """)
    int insertIfAbsent(@Param("entity") SyncClientOperation entity);
}
