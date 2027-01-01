package com.liangqian.server.utils;

/**
 * 日志敏感信息脱敏工具
 * <p>
 * 避免邮箱等个人身份信息在日志中以明文出现，所有脱敏结果仅用于日志输出，不用于业务判断。
 */
public final class MaskUtils {

    /**
     * 禁止实例化工具类
     */
    private MaskUtils() {
    }

    /**
     * 脱敏邮箱地址，保留本地部分前两位与完整域名
     * <p>
     * 例如 {@code abc@example.com} 脱敏为 {@code ab***@example.com}；
     * 空邮箱或结构非法的输入统一返回 {@code ***}。
     *
     * @param email 原始邮箱，可为 null
     * @return 脱敏后的邮箱
     */
    public static String maskEmail(String email) {
        if (email == null || email.isBlank()) {
            return "***";
        }
        int atIndex = email.indexOf('@');
        if (atIndex <= 0) {
            return "***";
        }
        String localPart = email.substring(0, atIndex);
        String domainPart = email.substring(atIndex);
        int keepLength = Math.min(2, localPart.length());
        return localPart.substring(0, keepLength) + "***" + domainPart;
    }
}
