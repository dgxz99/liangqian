package com.liangqian.server.pojo.enums;

import com.fasterxml.jackson.annotation.JsonCreator;
import com.fasterxml.jackson.annotation.JsonValue;
import lombok.Getter;

/**
 * 账单录入来源枚举（对应 {@code bills.source} 与 {@code import_batches.source}）
 */
@Getter
public enum BillSource implements DbEnum {

    /**
     * 手动记账
     */
    MANUAL("manual", "手动记账"),

    /**
     * 小米钱包导入
     */
    IMPORT_XIAOMI("import_xiaomi", "小米钱包"),

    /**
     * 鲨鱼记账导入
     */
    IMPORT_SHARK("import_shark", "鲨鱼记账"),

    /**
     * 通用表格导入
     */
    IMPORT_GENERIC("import_generic", "通用表格"),

    /**
     * 自动记账
     */
    AUTO_CAPTURE("auto_capture", "自动记账"),

    /**
     * 识图记账
     */
    OCR("ocr", "识图记账");

    private final String dbValue;
    private final String label;

    BillSource(String dbValue, String label) {
        this.dbValue = dbValue;
        this.label = label;
    }

    /**
     * 获取数据库与同步协议中使用的账单来源值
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
     * @param raw 请求 JSON 中的账单来源字符串
     * @return 对应账单来源枚举
     */
    @JsonCreator(mode = JsonCreator.Mode.DELEGATING)
    public static BillSource fromJson(String raw) {
        if (raw == null) {
            return null;
        }
        String normalized = raw.strip();
        if (normalized.isEmpty()) {
            throw new IllegalArgumentException("账单来源不能为空");
        }
        for (BillSource item : values()) {
            if (item.dbValue.equalsIgnoreCase(normalized) || item.name().equalsIgnoreCase(normalized)) {
                return item;
            }
        }
        throw new IllegalArgumentException("未知的账单来源: " + raw);
    }

    /**
     * 按数据库存储值反查枚举
     *
     * @param value 数据库字符串值
     * @return 对应枚举实例
     */
    public static BillSource fromDb(String value) {
        for (BillSource item : values()) {
            if (item.dbValue.equals(value)) {
                return item;
            }
        }
        throw new IllegalArgumentException("未知的 BillSource 数据库值: " + value);
    }
}
