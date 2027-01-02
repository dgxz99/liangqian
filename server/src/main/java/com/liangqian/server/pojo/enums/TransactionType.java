package com.liangqian.server.pojo.enums;

import com.fasterxml.jackson.annotation.JsonCreator;
import com.fasterxml.jackson.annotation.JsonValue;
import lombok.Getter;

/**
 * 收支方向枚举（对应 {@code categories.transaction_type} 与 {@code bills.transaction_type}）
 */
@Getter
public enum TransactionType implements DbEnum {

    /**
     * 支出
     */
    EXPENSE("expense", "支出"),

    /**
     * 收入
     */
    INCOME("income", "收入");

    private final String dbValue;
    private final String label;

    TransactionType(String dbValue, String label) {
        this.dbValue = dbValue;
        this.label = label;
    }

    /**
     * 获取数据库与同步协议中使用的收支方向值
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
     * @param raw 请求 JSON 中的收支方向字符串
     * @return 对应收支方向枚举
     */
    @JsonCreator(mode = JsonCreator.Mode.DELEGATING)
    public static TransactionType fromJson(String raw) {
        if (raw == null) {
            return null;
        }
        String normalized = raw.strip();
        if (normalized.isEmpty()) {
            throw new IllegalArgumentException("收支方向不能为空");
        }
        for (TransactionType item : values()) {
            if (item.dbValue.equalsIgnoreCase(normalized) || item.name().equalsIgnoreCase(normalized)) {
                return item;
            }
        }
        throw new IllegalArgumentException("未知的收支方向: " + raw);
    }

    /**
     * 按数据库存储值反查枚举
     *
     * @param value 数据库字符串值
     * @return 对应枚举实例
     */
    public static TransactionType fromDb(String value) {
        for (TransactionType item : values()) {
            if (item.dbValue.equals(value)) {
                return item;
            }
        }
        throw new IllegalArgumentException("未知的 TransactionType 数据库值: " + value);
    }
}
