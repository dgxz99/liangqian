package com.liangqian.server.pojo.enums;

import lombok.Getter;

/**
 * 统一同步网关操作类型枚举（对应 {@code account_book_events.op_type}）
 */
@Getter
public enum SyncOpType implements DbEnum {

    /**
     * 全量实体 LWW 写入（新增或更新）
     */
    UPSERT("UPSERT", "写入"),

    /**
     * 软删除墓碑写入
     */
    DELETE("DELETE", "删除"),

    /**
     * 导入批次整批原子撤销
     */
    IMPORT_BATCH_ROLLBACK("IMPORT_BATCH_ROLLBACK", "批次撤销");

    private final String dbValue;
    private final String label;

    SyncOpType(String dbValue, String label) {
        this.dbValue = dbValue;
        this.label = label;
    }

    /**
     * 按数据库存储值反查枚举
     *
     * @param value 数据库字符串值
     * @return 对应枚举实例
     */
    public static SyncOpType fromDb(String value) {
        for (SyncOpType item : values()) {
            if (item.dbValue.equals(value)) {
                return item;
            }
        }
        throw new IllegalArgumentException("未知的 SyncOpType 数据库值: " + value);
    }
}
