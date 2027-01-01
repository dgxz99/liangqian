package com.liangqian.server.pojo.enums;

import lombok.Getter;

/**
 * 共享账本成员状态枚举（对应 {@code account_book_members.status}）
 */
@Getter
public enum BookMemberStatus implements DbEnum {

    /**
     * 有效成员
     */
    ACTIVE("active"),

    /**
     * 已移出或退出（保留记录以追溯历史记账归属）
     */
    REMOVED("removed");

    private final String dbValue;

    BookMemberStatus(String dbValue) {
        this.dbValue = dbValue;
    }

    /**
     * 按数据库存储值反查枚举
     *
     * @param value 数据库字符串值
     * @return 对应枚举实例
     */
    public static BookMemberStatus fromDb(String value) {
        for (BookMemberStatus item : values()) {
            if (item.dbValue.equals(value)) {
                return item;
            }
        }
        throw new IllegalArgumentException("未知的 BookMemberStatus 数据库值: " + value);
    }
}
