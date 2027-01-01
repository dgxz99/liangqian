package com.liangqian.server.pojo.enums;

import com.fasterxml.jackson.annotation.JsonCreator;
import com.fasterxml.jackson.annotation.JsonValue;
import lombok.Getter;

/**
 * 邮箱验证码使用场景
 * <p>
 * 每个场景拥有独立的文案、邮件主题与风险等级；验证码缓存按（邮箱 + 场景）隔离，
 * 确保某一场景签发的验证码无法被其他场景复用。
 */
@Getter
public enum EmailCodePurpose implements DbEnum {

    /**
     * 注册账号
     */
    REGISTER(
            "register",
            "【两钱】欢迎注册两钱账号",
            "欢迎注册两钱账号",
            "您好，您正在注册两钱账号。请在应用页面中输入下方 6 位数字验证码：",
            "如非本人操作，请忽略本邮件，并注意保护账号安全。",
            false),

    /**
     * 邮箱验证码登录
     */
    LOGIN(
            "login",
            "【两钱】账号登录验证码",
            "登录两钱账号",
            "您好，您正在使用邮箱验证码登录两钱账号。请在应用页面中输入下方 6 位数字验证码：",
            "如非本人操作，请忽略本邮件，并注意保护账号安全。",
            false),

    /**
     * 忘记密码重置
     */
    RESET_PASSWORD(
            "reset_password",
            "【两钱】重置密码验证码",
            "重置账号密码",
            "您好，您正在重置两钱账号密码。请在应用页面中输入下方 6 位数字验证码：",
            "如非本人操作，请立即检查账号安全并及时修改密码。",
            false),

    /**
     * 已登录状态修改密码
     */
    CHANGE_PASSWORD(
            "change_password",
            "【两钱】修改密码验证码",
            "修改账号密码",
            "您好，您正在修改两钱账号登录密码。请在应用页面中输入下方 6 位数字验证码：",
            "如非本人操作，请立即检查账号安全并及时修改密码。",
            false),

    /**
     * 永久注销账号，属于不可逆高危操作
     */
    DELETE_ACCOUNT(
            "delete_account",
            "【两钱】账号永久注销验证",
            "确认永久注销两钱账号",
            "您好，您正在申请永久注销两钱账号。请在应用页面中输入下方 6 位数字验证码：",
            "注销操作不可逆，账号注销后将立即失效且无法恢复，请务必确认系本人操作。",
            true);

    /**
     * 数据库与同步协议中使用的场景值
     */
    private final String dbValue;

    /**
     * 邮件主题
     */
    private final String subject;

    /**
     * 邮件卡片主标题
     */
    private final String title;

    /**
     * 验证码操作引导语
     */
    private final String actionDesc;

    /**
     * 安全提示文案
     */
    private final String safetyTip;

    /**
     * 是否为不可逆高危操作
     */
    private final boolean highRisk;

    /**
     * 构造验证码场景枚举
     *
     * @param dbValue 数据库与同步协议中使用的场景值
     * @param subject 邮件主题
     * @param title 邮件卡片主标题
     * @param actionDesc 验证码操作引导语
     * @param safetyTip 安全提示文案
     * @param highRisk 是否为不可逆高危操作
     */
    EmailCodePurpose(String dbValue, String subject, String title, String actionDesc, String safetyTip, boolean highRisk) {
        this.dbValue = dbValue;
        this.subject = subject;
        this.title = title;
        this.actionDesc = actionDesc;
        this.safetyTip = safetyTip;
        this.highRisk = highRisk;
    }

    /**
     * 获取数据库与同步协议中使用的场景值
     *
     * @return 场景字符串值
     */
    @Override
    @JsonValue
    public String getDbValue() {
        return dbValue;
    }

    /**
     * 兼容枚举名与数据库值的大小写不敏感反序列化解析
     *
     * @param raw 请求 JSON 中的场景字符串
     * @return 对应验证码场景枚举
     */
    @JsonCreator(mode = JsonCreator.Mode.DELEGATING)
    public static EmailCodePurpose fromJson(String raw) {
        if (raw == null) {
            return null;
        }
        String normalized = raw.strip();
        if (normalized.isEmpty()) {
            throw new IllegalArgumentException("邮箱验证码场景不能为空");
        }
        for (EmailCodePurpose item : values()) {
            if (item.dbValue.equalsIgnoreCase(normalized) || item.name().equalsIgnoreCase(normalized)) {
                return item;
            }
        }
        throw new IllegalArgumentException("未知的邮箱验证码场景: " + raw);
    }
}
