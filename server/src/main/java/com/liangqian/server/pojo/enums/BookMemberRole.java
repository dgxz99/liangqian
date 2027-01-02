package com.liangqian.server.pojo.enums;

import com.fasterxml.jackson.annotation.JsonCreator;
import com.fasterxml.jackson.annotation.JsonValue;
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
     * 获取数据库与同步协议中使用的成员角色值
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
     * @param raw 请求 JSON 中的成员角色字符串
     * @return 对应成员角色枚举
     */
    @JsonCreator(mode = JsonCreator.Mode.DELEGATING)
    public static BookMemberRole fromJson(String raw) {
        if (raw == null) {
            return null;
        }
        String normalized = raw.strip();
        if (normalized.isEmpty()) {
            throw new IllegalArgumentException("成员角色不能为空");
        }
        for (BookMemberRole item : values()) {
            if (item.dbValue.equalsIgnoreCase(normalized) || item.name().equalsIgnoreCase(normalized)) {
                return item;
            }
        }
        throw new IllegalArgumentException("未知的成员角色: " + raw);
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
