package com.liangqian.server.pojo.enums;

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
