package com.liangqian.server.pojo.enums;

import com.fasterxml.jackson.annotation.JsonCreator;
import com.fasterxml.jackson.annotation.JsonValue;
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
     * 获取数据库与同步协议中使用的账本类型值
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
     * @param raw 请求 JSON 中的账本类型字符串
     * @return 对应账本类型枚举
     */
    @JsonCreator(mode = JsonCreator.Mode.DELEGATING)
    public static BookType fromJson(String raw) {
        if (raw == null) {
            return null;
        }
        String normalized = raw.strip();
        if (normalized.isEmpty()) {
            throw new IllegalArgumentException("账本类型不能为空");
        }
        for (BookType item : values()) {
            if (item.dbValue.equalsIgnoreCase(normalized) || item.name().equalsIgnoreCase(normalized)) {
                return item;
            }
        }
        throw new IllegalArgumentException("未知的账本类型: " + raw);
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
