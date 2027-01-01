package com.liangqian.server.utils;

import com.liangqian.server.exception.BizException;
import com.liangqian.server.pojo.enums.ErrorCode;

import java.util.Locale;
import java.util.regex.Pattern;

/**
 * 服务端输入清洗与 Unicode 码点硬校验工具
 * <p>
 * 逐项镜像客户端 {@code app/lib/utils/input_limits.dart} 与认证模型的硬规则：
 * 长度统一按 Unicode 码点（code point）计量与截断，绝不切断 UTF-16 代理对；
 * 单行文本替换换行制表符并剔除控制字符，多行文本归一化换行并剔除非换行控制字符；
 * 密码严禁静默 trim，按可见 ASCII 正则原样校验。
 */
public final class InputSanitizer {

    /**
     * 邮箱最大长度（码点）
     */
    public static final int EMAIL_MAX = 254;

    /**
     * 密码最小长度
     */
    public static final int PASSWORD_MIN = 8;

    /**
     * 密码最大长度
     */
    public static final int PASSWORD_MAX = 32;

    /**
     * 邮箱验证码长度
     */
    public static final int EMAIL_CODE_LENGTH = 6;

    /**
     * 金额业务硬上限（分），即 ¥999,999,999.99
     */
    public static final long MAX_AMOUNT_CENTS = 99_999_999_999L;

    /**
     * 用户昵称硬上限（码点）
     */
    public static final int NICKNAME_MAX = 64;

    /**
     * 个人简介硬上限（码点）
     */
    public static final int BIO_MAX = 200;

    /**
     * 账本名称硬上限（码点）
     */
    public static final int BOOK_NAME_MAX = 128;

    /**
     * 账本描述硬上限（码点）
     */
    public static final int BOOK_DESCRIPTION_MAX = 512;

    /**
     * 分类名称硬上限（码点）
     */
    public static final int CATEGORY_NAME_MAX = 64;

    /**
     * 支付方式名称硬上限（码点）
     */
    public static final int PAYMENT_METHOD_NAME_MAX = 64;

    /**
     * 账单商户 / 交易方硬上限（码点）
     */
    public static final int BILL_MERCHANT_MAX = 128;

    /**
     * 账单备注硬上限（码点）
     */
    public static final int BILL_REMARK_MAX = 512;

    /**
     * 账单外部单号硬上限（码点）
     */
    public static final int BILL_EXTERNAL_REF_MAX = 128;

    /**
     * 导入文件名硬上限（码点）
     */
    public static final int IMPORT_FILE_NAME_MAX = 255;

    /**
     * 标准邮箱格式正则（与客户端 AuthSession.isValidEmail 保持一致）
     */
    private static final Pattern EMAIL_PATTERN = Pattern.compile(
            "^[A-Za-z0-9._%+\\-]+@[A-Za-z0-9.\\-]+\\.[A-Za-z]{2,}$");

    /**
     * 密码可见 ASCII 正则（8~32 位，不含空格、换行、控制字符与全角字符）
     */
    private static final Pattern PASSWORD_ASCII_PATTERN = Pattern.compile("^[\\x21-\\x7E]{8,32}$");

    /**
     * 密码字母与数字检测正则
     */
    private static final Pattern LETTER_PATTERN = Pattern.compile("[A-Za-z]");
    private static final Pattern DIGIT_PATTERN = Pattern.compile("[0-9]");

    /**
     * 邮箱验证码 6 位纯数字正则
     */
    private static final Pattern EMAIL_CODE_PATTERN = Pattern.compile("^\\d{6}$");

    /**
     * 单行文本中的换行与制表符正则
     */
    private static final Pattern SINGLE_LINE_WHITESPACE_PATTERN = Pattern.compile("[\\r\\n\\t]+");

    /**
     * 单行文本控制字符正则
     */
    private static final Pattern SINGLE_LINE_CONTROL_PATTERN = Pattern.compile("[\\x00-\\x1F\\x7F]");

    /**
     * 多行文本非换行控制字符正则（保留换行符 \n）
     */
    private static final Pattern MULTILINE_CONTROL_PATTERN = Pattern.compile("[\\x00-\\x09\\x0B\\x0C\\x0E-\\x1F\\x7F]");

    /**
     * 密码校验失败提示（与客户端 error 文案一致）
     */
    private static final String PASSWORD_RULE_ERROR = "密码需为 8~32 位可见英文/数字/符号（不含空格），且同时包含字母与数字";

    /**
     * 禁止实例化工具类
     */
    private InputSanitizer() {
    }

    /**
     * 归一化并校验邮箱
     * <p>
     * 去除首尾空白后转小写，禁止包含任何空白字符，校验长度不超过 254 码点且符合标准邮箱格式。
     *
     * @param raw 原始邮箱输入
     * @return 归一化后的小写邮箱
     * @throws BizException 邮箱为空、超长、含空白符或格式非法时抛出
     */
    public static String normalizeAndValidateEmail(String raw) {
        if (raw == null) {
            throw new BizException(ErrorCode.VALIDATION_ERROR, "邮箱不能为空");
        }
        String trimmed = raw.strip();
        if (trimmed.isEmpty()) {
            throw new BizException(ErrorCode.VALIDATION_ERROR, "邮箱不能为空");
        }
        if (codePointLength(trimmed) > EMAIL_MAX) {
            throw new BizException(ErrorCode.VALIDATION_ERROR, "邮箱长度不能超过 " + EMAIL_MAX + " 个字符");
        }
        if (containsWhitespace(trimmed)) {
            throw new BizException(ErrorCode.VALIDATION_ERROR, "邮箱不能包含空白字符");
        }
        String normalized = trimmed.toLowerCase(Locale.ROOT);
        if (!EMAIL_PATTERN.matcher(normalized).matches()) {
            throw new BizException(ErrorCode.VALIDATION_ERROR, "邮箱格式不正确");
        }
        return normalized;
    }

    /**
     * 校验登录密码
     * <p>
     * 严禁静默 trim 密码，原样校验 8~32 位可见 ASCII 字符，且同时包含至少 1 个字母与 1 个数字。
     *
     * @param password 原始密码
     * @throws BizException 密码为空或不满足强度规则时抛出
     */
    public static void validatePassword(String password) {
        if (password == null || !PASSWORD_ASCII_PATTERN.matcher(password).matches()) {
            throw new BizException(ErrorCode.VALIDATION_ERROR, PASSWORD_RULE_ERROR);
        }
        boolean hasLetter = LETTER_PATTERN.matcher(password).find();
        boolean hasDigit = DIGIT_PATTERN.matcher(password).find();
        if (!hasLetter || !hasDigit) {
            throw new BizException(ErrorCode.VALIDATION_ERROR, PASSWORD_RULE_ERROR);
        }
    }

    /**
     * 校验 6 位纯数字邮箱验证码
     * <p>
     * 不对输入做 trim，任何空白字符或非 6 位纯数字均视为非法。
     *
     * @param raw 原始验证码输入
     * @throws BizException 验证码为空或格式非法时抛出
     */
    public static void validateEmailCode(String raw) {
        if (raw == null || !EMAIL_CODE_PATTERN.matcher(raw).matches()) {
            throw new BizException(ErrorCode.VALIDATION_ERROR, "邮箱验证码需为 6 位纯数字");
        }
    }

    /**
     * 校验整数分金额业务边界
     *
     * @param amountCents 金额（分）
     * @throws BizException 金额为空或不在 {@code [1, 99_999_999_999]} 区间时抛出
     */
    public static void validateAmountCents(Long amountCents) {
        if (amountCents == null || amountCents < 1L || amountCents > MAX_AMOUNT_CENTS) {
            throw new BizException(ErrorCode.VALIDATION_ERROR,
                    "金额必须介于 0.01 元至 999,999,999.99 元之间");
        }
    }

    /**
     * 统计字符串的 Unicode 码点数量
     *
     * @param value 字符串，可为 null
     * @return Unicode 码点数量，null 或空串返回 0
     */
    public static int codePointLength(String value) {
        if (value == null || value.isEmpty()) {
            return 0;
        }
        return value.codePointCount(0, value.length());
    }

    /**
     * 按 Unicode 码点安全截断字符串
     * <p>
     * 使用 {@link String#offsetByCodePoints(int, int)} 定位截断下标，保证不会切断 UTF-16 代理对。
     *
     * @param value 原始字符串，可为 null
     * @param maxCodePoints 最大码点数，小于等于 0 时返回空串
     * @return 截断后的字符串
     */
    public static String clampCodePoints(String value, int maxCodePoints) {
        if (value == null || value.isEmpty() || maxCodePoints <= 0) {
            return "";
        }
        if (codePointLength(value) <= maxCodePoints) {
            return value;
        }
        int endIndex = value.offsetByCodePoints(0, maxCodePoints);
        return value.substring(0, endIndex);
    }

    /**
     * 清洗并校验单行文本（昵称、账本名、分类名、支付方式、商户、外部单号、文件名等）
     * <p>
     * 清洗规则镜像客户端：连续换行 / 制表符替换为单个空格，剔除全部控制字符并去除首尾空白；
     * 清洗后超过码点硬上限或必填字段为空时抛业务异常。非必填字段清洗后为空返回 null。
     *
     * @param raw 原始文本，可为 null
     * @param maxCodePoints 码点硬上限，必须大于 0
     * @param required 是否必填
     * @param fieldLabel 字段中文名称，用于错误提示
     * @return 清洗后的单行文本；非必填且为空时返回 null
     * @throws BizException 超码点硬上限或必填为空时抛出
     */
    public static String sanitizeSingleLine(String raw, int maxCodePoints, boolean required, String fieldLabel) {
        ensureMaxCodePoints(maxCodePoints);
        String cleaned = raw == null ? "" : raw;
        if (!cleaned.isEmpty()) {
            cleaned = SINGLE_LINE_WHITESPACE_PATTERN.matcher(cleaned).replaceAll(" ");
            cleaned = SINGLE_LINE_CONTROL_PATTERN.matcher(cleaned).replaceAll("");
            cleaned = cleaned.strip();
        }
        return finalizeSanitized(cleaned, maxCodePoints, required, fieldLabel);
    }

    /**
     * 清洗并校验多行文本（个人简介、账本描述、账单备注等）
     * <p>
     * 清洗规则镜像客户端：统一 CRLF / CR 为 LF，剔除非换行控制字符并去除首尾空白；
     * 清洗后超过码点硬上限或必填字段为空时抛业务异常。非必填字段清洗后为空返回 null。
     *
     * @param raw 原始文本，可为 null
     * @param maxCodePoints 码点硬上限，必须大于 0
     * @param required 是否必填
     * @param fieldLabel 字段中文名称，用于错误提示
     * @return 清洗后的多行文本；非必填且为空时返回 null
     * @throws BizException 超码点硬上限或必填为空时抛出
     */
    public static String sanitizeMultiline(String raw, int maxCodePoints, boolean required, String fieldLabel) {
        ensureMaxCodePoints(maxCodePoints);
        String cleaned = raw == null ? "" : raw;
        if (!cleaned.isEmpty()) {
            cleaned = cleaned.replace("\r\n", "\n").replace('\r', '\n');
            cleaned = MULTILINE_CONTROL_PATTERN.matcher(cleaned).replaceAll("");
            cleaned = cleaned.strip();
        }
        return finalizeSanitized(cleaned, maxCodePoints, required, fieldLabel);
    }

    /**
     * 校验码点硬上限配置合法
     *
     * @param maxCodePoints 码点硬上限
     */
    private static void ensureMaxCodePoints(int maxCodePoints) {
        if (maxCodePoints <= 0) {
            throw new IllegalArgumentException("maxCodePoints 必须大于 0");
        }
    }

    /**
     * 校验清洗结果是否为空与是否超码点硬上限
     *
     * @param cleaned 清洗后的文本
     * @param maxCodePoints 码点硬上限
     * @param required 是否必填
     * @param fieldLabel 字段中文名称
     * @return 校验通过的文本；非必填且为空时返回 null
     */
    private static String finalizeSanitized(String cleaned, int maxCodePoints, boolean required, String fieldLabel) {
        String label = fieldLabel == null || fieldLabel.isBlank() ? "输入内容" : fieldLabel;
        if (cleaned.isEmpty()) {
            if (required) {
                throw new BizException(ErrorCode.VALIDATION_ERROR, label + "不能为空");
            }
            return null;
        }
        if (codePointLength(cleaned) > maxCodePoints) {
            throw new BizException(ErrorCode.VALIDATION_ERROR,
                    label + "长度不能超过 " + maxCodePoints + " 个字符");
        }
        return cleaned;
    }

    /**
     * 判断字符串是否包含空白字符
     *
     * @param value 待检测字符串
     * @return 存在空白字符时返回 true
     */
    private static boolean containsWhitespace(String value) {
        return value.codePoints().anyMatch(cp -> Character.isWhitespace(cp) || Character.isSpaceChar(cp));
    }
}
