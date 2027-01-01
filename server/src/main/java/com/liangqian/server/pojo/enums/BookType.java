package com.liangqian.server.pojo.enums;

import lombok.Getter;

/**
 * 账本业务类型枚举（对应 {@code account_books.type}）
 */
@Getter
public enum BookType implements DbEnum {

    /**
     * 个人账本
     */
    PERSONAL("personal", "个人账本"),

    /**
     * 多人共享账本
     */
    SHARED("shared", "共享账本");

    private final String dbValue;
    private final String label;

    BookType(String dbValue, String label) {
        this.dbValue = dbValue;
        this.label = label;
    }

    /**
     * 按数据库存储值反查枚举
     *
     * @param value 数据库字符串值
     * @return 对应枚举实例
     */
    public static BookType fromDb(String value) {
        for (BookType item : values()) {
            if (item.dbValue.equals(value)) {
                return item;
            }
        }
        throw new IllegalArgumentException("未知的 BookType 数据库值: " + value);
    }
}
