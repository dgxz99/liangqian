package com.liangqian.server.pojo.enums;

import com.fasterxml.jackson.annotation.JsonCreator;
import com.fasterxml.jackson.annotation.JsonValue;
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
     * 获取数据库与同步协议中使用的操作类型值
     *
     * @return 协议字符串值
     */
    @Override
    @JsonValue
    public String getDbValue() {
        return dbValue;
    }

    /**
     * 兼容枚举名与数据库值的大小写不敏感反序列化解析
     *
     * @param raw 请求 JSON 中的操作类型字符串
     * @return 对应同步操作类型枚举
     */
    @JsonCreator(mode = JsonCreator.Mode.DELEGATING)
    public static SyncOpType fromJson(String raw) {
        if (raw == null) {
            return null;
        }
        String normalized = raw.strip();
        if (normalized.isEmpty()) {
            throw new IllegalArgumentException("同步操作类型不能为空");
        }
        for (SyncOpType item : values()) {
            if (item.dbValue.equalsIgnoreCase(normalized) || item.name().equalsIgnoreCase(normalized)) {
                return item;
            }
        }
        throw new IllegalArgumentException("未知的同步操作类型: " + raw);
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
