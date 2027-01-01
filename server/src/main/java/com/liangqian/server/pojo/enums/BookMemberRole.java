package com.liangqian.server.pojo.enums;

import lombok.Getter;

/**
 * 共享账本成员权限角色枚举（对应 {@code account_book_members.role} 与 {@code account_book_invites.role}）
 */
@Getter
public enum BookMemberRole implements DbEnum {

    /**
     * 账本所有者
     */
    OWNER("owner", "所有者"),

    /**
     * 账本管理员
     */
    ADMIN("admin", "管理员"),

    /**
     * 普通协作成员
     */
    MEMBER("member", "普通成员");

    private final String dbValue;
    private final String label;

    BookMemberRole(String dbValue, String label) {
        this.dbValue = dbValue;
        this.label = label;
    }

    /**
     * 按数据库存储值反查枚举
     *
     * @param value 数据库字符串值
     * @return 对应枚举实例
     */
    public static BookMemberRole fromDb(String value) {
        for (BookMemberRole item : values()) {
            if (item.dbValue.equals(value)) {
                return item;
            }
        }
        throw new IllegalArgumentException("未知的 BookMemberRole 数据库值: " + value);
    }
}
