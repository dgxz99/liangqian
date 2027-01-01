package com.liangqian.server.pojo.enums;

import lombok.Getter;

/**
 * 账本成员移出原因枚举（对应 {@code account_book_members.remove_reason}）
 */
@Getter
public enum MemberRemoveReason implements DbEnum {

    /**
     * 被管理员或所有者移出
     */
    KICKED("kicked", "被移出"),

    /**
     * 成员主动退出
     */
    LEFT("left", "主动退出"),

    /**
     * 用户账号注销
     */
    USER_CANCELLED("user_cancelled", "账号注销");

    private final String dbValue;
    private final String label;

    MemberRemoveReason(String dbValue, String label) {
        this.dbValue = dbValue;
        this.label = label;
    }

    /**
     * 按数据库存储值反查枚举
     *
     * @param value 数据库字符串值
     * @return 对应枚举实例
     */
    public static MemberRemoveReason fromDb(String value) {
        for (MemberRemoveReason item : values()) {
            if (item.dbValue.equals(value)) {
                return item;
            }
        }
        throw new IllegalArgumentException("未知的 MemberRemoveReason 数据库值: " + value);
    }
}
