package com.liangqian.server.pojo.enums;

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
