package com.liangqian.server.pojo.enums;

import lombok.Getter;

/**
 * 账本邀请状态枚举（对应 {@code account_book_invites.status}）
 */
@Getter
public enum InviteStatus implements DbEnum {

    /**
     * 待接受
     */
    PENDING("pending", "待接受"),

    /**
     * 已接受
     */
    ACCEPTED("accepted", "已接受"),

    /**
     * 已撤销
     */
    REVOKED("revoked", "已撤销"),

    /**
     * 已过期
     */
    EXPIRED("expired", "已过期");

    private final String dbValue;
    private final String label;

    InviteStatus(String dbValue, String label) {
        this.dbValue = dbValue;
        this.label = label;
    }

    /**
     * 按数据库存储值反查枚举
     *
     * @param value 数据库字符串值
     * @return 对应枚举实例
     */
    public static InviteStatus fromDb(String value) {
        for (InviteStatus item : values()) {
            if (item.dbValue.equals(value)) {
                return item;
            }
        }
        throw new IllegalArgumentException("未知的 InviteStatus 数据库值: " + value);
    }
}
