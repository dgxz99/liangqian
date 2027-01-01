package com.liangqian.server.pojo.enums;

/**
 * 数据库枚举值契约：枚举实例通过 {@link #getDbValue()} 与数据库字符串值一一对应。
 * <p>
 * 配合 MyBatis-Flex 的自定义枚举类型处理器，确保 Java 枚举常量名与数据库存储值解耦，
 * 并与 Flutter 客户端 {@code app/lib/models/enums.dart} 中的 {@code dbValue} 保持 100% 一致。
 */
public interface DbEnum {

    /**
     * 获取该枚举在数据库与同步协议中使用的精确字符串值
     *
     * @return 数据库存储值
     */
    String getDbValue();
}
