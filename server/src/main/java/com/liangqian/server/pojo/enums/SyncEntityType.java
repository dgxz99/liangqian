package com.liangqian.server.pojo.enums;

import lombok.Getter;

/**
 * 可同步业务实体类型枚举（对应 {@code account_book_events.entity_type} 与同步协议 {@code entityType}）
 */
@Getter
public enum SyncEntityType implements DbEnum {

    /**
     * 账本
     */
    ACCOUNT_BOOK("account_book", "账本"),

    /**
     * 分类
     */
    CATEGORY("category", "分类"),

    /**
     * 支付方式
     */
    PAYMENT_METHOD("payment_method", "支付方式"),

    /**
     * 账单
     */
    BILL("bill", "账单"),

    /**
     * 月度预算
     */
    BUDGET("budget", "预算"),

    /**
     * 导入批次
     */
    IMPORT_BATCH("import_batch", "导入批次"),

    /**
     * 账单图片附件关联
     */
    BILL_ATTACHMENT("bill_attachment", "账单附件");

    private final String dbValue;
    private final String label;

    SyncEntityType(String dbValue, String label) {
        this.dbValue = dbValue;
        this.label = label;
    }

    /**
     * 按数据库存储值反查枚举
     *
     * @param value 数据库字符串值
     * @return 对应枚举实例
     */
    public static SyncEntityType fromDb(String value) {
        for (SyncEntityType item : values()) {
            if (item.dbValue.equals(value)) {
                return item;
            }
        }
        throw new IllegalArgumentException("未知的 SyncEntityType 数据库值: " + value);
    }
}
