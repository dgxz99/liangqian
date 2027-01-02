package com.liangqian.server.pojo.enums;

import com.fasterxml.jackson.annotation.JsonCreator;
import com.fasterxml.jackson.annotation.JsonValue;
import lombok.Getter;

/**
 * 媒体资源用途枚举（对应 {@code media_assets.usage_type}）
 */
@Getter
public enum MediaUsageType implements DbEnum {

    /**
     * 用户头像
     */
    AVATAR("avatar"),

    /**
     * 账本封面
     */
    BOOK_COVER("book_cover"),

    /**
     * 账单图片附件（美食照、商品照、生活照与小票）
     */
    BILL_ATTACHMENT("bill_attachment");

    private final String dbValue;

    MediaUsageType(String dbValue) {
        this.dbValue = dbValue;
    }

    /**
     * 获取数据库与同步协议中使用的媒体用途值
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
     * @param raw 请求 JSON 中的媒体用途字符串
     * @return 对应媒体用途枚举
     */
    @JsonCreator(mode = JsonCreator.Mode.DELEGATING)
    public static MediaUsageType fromJson(String raw) {
        if (raw == null) {
            return null;
        }
        String normalized = raw.strip();
        if (normalized.isEmpty()) {
            throw new IllegalArgumentException("媒体用途不能为空");
        }
        for (MediaUsageType item : values()) {
            if (item.dbValue.equalsIgnoreCase(normalized) || item.name().equalsIgnoreCase(normalized)) {
                return item;
            }
        }
        throw new IllegalArgumentException("未知的媒体用途: " + raw);
    }

    /**
     * 按数据库存储值反查枚举
     *
     * @param value 数据库字符串值
     * @return 对应枚举实例
     */
    public static MediaUsageType fromDb(String value) {
        for (MediaUsageType item : values()) {
            if (item.dbValue.equals(value)) {
                return item;
            }
        }
        throw new IllegalArgumentException("未知的 MediaUsageType 数据库值: " + value);
    }
}
