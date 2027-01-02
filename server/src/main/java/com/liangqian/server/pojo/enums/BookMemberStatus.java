package com.liangqian.server.pojo.enums;

import com.fasterxml.jackson.annotation.JsonCreator;
import com.fasterxml.jackson.annotation.JsonValue;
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
     * 获取数据库与同步协议中使用的成员状态值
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
     * @param raw 请求 JSON 中的成员状态字符串
     * @return 对应成员状态枚举
     */
    @JsonCreator(mode = JsonCreator.Mode.DELEGATING)
    public static BookMemberStatus fromJson(String raw) {
        if (raw == null) {
            return null;
        }
        String normalized = raw.strip();
        if (normalized.isEmpty()) {
            throw new IllegalArgumentException("成员状态不能为空");
        }
        for (BookMemberStatus item : values()) {
            if (item.dbValue.equalsIgnoreCase(normalized) || item.name().equalsIgnoreCase(normalized)) {
                return item;
            }
        }
        throw new IllegalArgumentException("未知的成员状态: " + raw);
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
