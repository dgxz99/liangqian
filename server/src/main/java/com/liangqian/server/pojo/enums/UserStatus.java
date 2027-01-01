package com.liangqian.server.pojo.enums;

import lombok.Getter;

/**
 * 账号状态枚举（对应 {@code users.status}）
 */
@Getter
public enum UserStatus implements DbEnum {

    /**
     * 正常可用账号
     */
    ACTIVE("active", "正常"),

    /**
     * 已注销账号（昵称脱敏、邮箱释放、令牌立即失效）
     */
    CANCELLED("cancelled", "已注销");

    private final String dbValue;
    private final String label;

    UserStatus(String dbValue, String label) {
        this.dbValue = dbValue;
        this.label = label;
    }

    /**
     * 按数据库存储值反查枚举
     *
     * @param value 数据库字符串值
     * @return 对应枚举实例
     */
    public static UserStatus fromDb(String value) {
        for (UserStatus item : values()) {
            if (item.dbValue.equals(value)) {
                return item;
            }
        }
        throw new IllegalArgumentException("未知的 UserStatus 数据库值: " + value);
    }
}
