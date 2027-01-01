package com.liangqian.server.pojo.enums;

import lombok.Getter;

/**
 * 用户性别枚举（对应 {@code users.gender}）
 */
@Getter
public enum UserGender implements DbEnum {

    /**
     * 保密 / 未设置
     */
    UNSPECIFIED("unspecified", "保密"),

    /**
     * 男
     */
    MALE("male", "男"),

    /**
     * 女
     */
    FEMALE("female", "女");

    private final String dbValue;
    private final String label;

    UserGender(String dbValue, String label) {
        this.dbValue = dbValue;
        this.label = label;
    }

    /**
     * 按数据库存储值反查枚举
     *
     * @param value 数据库字符串值
     * @return 对应枚举实例
     */
    public static UserGender fromDb(String value) {
        for (UserGender item : values()) {
            if (item.dbValue.equals(value)) {
                return item;
            }
        }
        throw new IllegalArgumentException("未知的 UserGender 数据库值: " + value);
    }
}
