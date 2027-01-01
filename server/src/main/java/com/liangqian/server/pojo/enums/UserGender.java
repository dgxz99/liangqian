package com.liangqian.server.pojo.enums;

import com.fasterxml.jackson.annotation.JsonCreator;
import com.fasterxml.jackson.annotation.JsonValue;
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
     * 获取数据库与接口契约中使用的性别值
     *
     * @return 协议字符串值
     */
    @Override
    @JsonValue
    public String getDbValue() {
        return dbValue;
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

    /**
     * 兼容枚举名与数据库值的大小写不敏感反序列化解析
     *
     * @param raw 请求 JSON 中的性别字符串
     * @return 对应用户性别枚举
     */
    @JsonCreator(mode = JsonCreator.Mode.DELEGATING)
    public static UserGender fromJson(String raw) {
        if (raw == null) {
            return null;
        }
        String normalized = raw.strip();
        if (normalized.isEmpty()) {
            throw new IllegalArgumentException("性别不能为空");
        }
        for (UserGender item : values()) {
            if (item.dbValue.equalsIgnoreCase(normalized) || item.name().equalsIgnoreCase(normalized)) {
                return item;
            }
        }
        throw new IllegalArgumentException("未知的性别取值: " + raw);
    }
}
