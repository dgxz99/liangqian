package com.liangqian.server.utils;

import com.liangqian.server.exception.BizException;
import com.liangqian.server.pojo.enums.ErrorCode;
import org.junit.jupiter.api.Test;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;

/**
 * {@link InputSanitizer} 单元测试
 * <p>
 * 覆盖邮箱归一化与格式校验、密码不静默 trim、验证码格式、金额上下界、
 * Emoji 代理对码点计数与截断、单行 / 多行控制字符清洗及码点硬上限校验。
 */
class InputSanitizerTest {

    /**
     * 验证邮箱 trim、小写归一化以及非法格式拒绝
     */
    @Test
    void shouldNormalizeAndValidateEmail() {
        assertEquals("user.name+tag@example.com",
                InputSanitizer.normalizeAndValidateEmail("  User.Name+Tag@Example.COM  "));

        assertBizValidation(() -> InputSanitizer.normalizeAndValidateEmail(null), "邮箱不能为空");
        assertBizValidation(() -> InputSanitizer.normalizeAndValidateEmail("   "), "邮箱不能为空");
        assertBizValidation(() -> InputSanitizer.normalizeAndValidateEmail("user name@example.com"), "空白");
        assertBizValidation(() -> InputSanitizer.normalizeAndValidateEmail("user@example"), "格式");
        assertBizValidation(() -> InputSanitizer.normalizeAndValidateEmail("user@example.c"), "格式");

        String tooLongLocalPart = "a".repeat(245);
        String tooLongEmail = tooLongLocalPart + "@example.com";
        assertTrue(InputSanitizer.codePointLength(tooLongEmail) > InputSanitizer.EMAIL_MAX);
        assertBizValidation(() -> InputSanitizer.normalizeAndValidateEmail(tooLongEmail), "254");
    }

    /**
     * 验证密码必须为可见 ASCII 且同时包含字母与数字，严禁静默 trim
     */
    @Test
    void shouldValidatePasswordWithoutSilentTrim() {
        InputSanitizer.validatePassword("abcd1234");
        InputSanitizer.validatePassword("Abcd!234");
        InputSanitizer.validatePassword("a1" + "~".repeat(30));

        assertBizValidation(() -> InputSanitizer.validatePassword(null), "密码");
        assertBizValidation(() -> InputSanitizer.validatePassword(" abcd1234 "), "密码");
        assertBizValidation(() -> InputSanitizer.validatePassword("abcd 1234"), "密码");
        assertBizValidation(() -> InputSanitizer.validatePassword("abcd123"), "密码");
        assertBizValidation(() -> InputSanitizer.validatePassword("a1" + "x".repeat(31)), "密码");
        assertBizValidation(() -> InputSanitizer.validatePassword("abcdefgh"), "密码");
        assertBizValidation(() -> InputSanitizer.validatePassword("12345678"), "密码");
        assertBizValidation(() -> InputSanitizer.validatePassword("密码12345678"), "密码");
    }

    /**
     * 验证 6 位纯数字邮箱验证码格式
     */
    @Test
    void shouldValidateEmailCode() {
        InputSanitizer.validateEmailCode("123456");
        InputSanitizer.validateEmailCode("000000");

        assertBizValidation(() -> InputSanitizer.validateEmailCode(null), "6 位");
        assertBizValidation(() -> InputSanitizer.validateEmailCode("12345"), "6 位");
        assertBizValidation(() -> InputSanitizer.validateEmailCode("1234567"), "6 位");
        assertBizValidation(() -> InputSanitizer.validateEmailCode("12a456"), "6 位");
        assertBizValidation(() -> InputSanitizer.validateEmailCode(" 123456"), "6 位");
    }

    /**
     * 验证金额整数分的上下界约束
     */
    @Test
    void shouldValidateAmountCentsBoundaries() {
        InputSanitizer.validateAmountCents(1L);
        InputSanitizer.validateAmountCents(InputSanitizer.MAX_AMOUNT_CENTS);

        assertBizValidation(() -> InputSanitizer.validateAmountCents(null), "金额");
        assertBizValidation(() -> InputSanitizer.validateAmountCents(0L), "金额");
        assertBizValidation(() -> InputSanitizer.validateAmountCents(-1L), "金额");
        assertBizValidation(() -> InputSanitizer.validateAmountCents(InputSanitizer.MAX_AMOUNT_CENTS + 1), "金额");
    }

    /**
     * 验证 Emoji 代理对按 Unicode 码点计数与安全截断
     */
    @Test
    void shouldCountAndClampByUnicodeCodePointsWithoutSplittingSurrogates() {
        String threeEmoji = "😀😀😀";
        assertEquals(6, threeEmoji.length(), "UTF-16 长度应为 6");
        assertEquals(3, InputSanitizer.codePointLength(threeEmoji), "Unicode 码点数应为 3");
        assertEquals(0, InputSanitizer.codePointLength(null));

        assertEquals("😀😀", InputSanitizer.clampCodePoints(threeEmoji, 2));
        assertEquals(2, InputSanitizer.codePointLength(InputSanitizer.clampCodePoints(threeEmoji, 2)));
        assertEquals(threeEmoji, InputSanitizer.clampCodePoints(threeEmoji, 3));
        assertEquals(threeEmoji, InputSanitizer.clampCodePoints(threeEmoji, 10));
        assertEquals("", InputSanitizer.clampCodePoints(threeEmoji, 0));
        assertEquals("", InputSanitizer.clampCodePoints(threeEmoji, -1));
        assertEquals("", InputSanitizer.clampCodePoints(null, 3));

        String clamped = InputSanitizer.clampCodePoints("a😀b", 2);
        assertEquals("a😀", clamped);
        assertTrue(clamped.length() == 3, "截断结果应保留完整代理对");
        assertTrue(!Character.isHighSurrogate(clamped.charAt(clamped.length() - 1)), "末尾不应为孤立高代理");
    }

    /**
     * 验证单行文本清洗：换行制表转空格、剔除控制字符、trim 与码点硬上限
     */
    @Test
    void shouldSanitizeSingleLineAndEnforceCodePointLimit() {
        String cleaned = InputSanitizer.sanitizeSingleLine(
                "  hello\r\n\tworld\u0000\u0007  ", InputSanitizer.NICKNAME_MAX, true, "昵称");
        assertEquals("hello world", cleaned);

        assertEquals("😀😀",
                InputSanitizer.sanitizeSingleLine("😀😀", 2, true, "昵称"));
        assertBizValidation(
                () -> InputSanitizer.sanitizeSingleLine("😀😀😀", 2, true, "昵称"), "昵称长度不能超过 2");
        assertBizValidation(
                () -> InputSanitizer.sanitizeSingleLine("abcd", 3, true, "账本名称"), "账本名称长度不能超过 3");

        assertBizValidation(
                () -> InputSanitizer.sanitizeSingleLine(" \r\n\t\u0000 ", InputSanitizer.NICKNAME_MAX, true, "昵称"),
                "昵称不能为空");
        assertBizValidation(
                () -> InputSanitizer.sanitizeSingleLine(null, InputSanitizer.NICKNAME_MAX, true, "昵称"),
                "昵称不能为空");

        assertNull(InputSanitizer.sanitizeSingleLine(null, InputSanitizer.BILL_MERCHANT_MAX, false, "商户"));
        assertNull(InputSanitizer.sanitizeSingleLine("  \u0001 ", InputSanitizer.BILL_MERCHANT_MAX, false, "商户"));
    }

    /**
     * 验证多行文本清洗：换行归一化、剔除非换行控制字符、trim 与码点硬上限
     */
    @Test
    void shouldSanitizeMultilineAndEnforceCodePointLimit() {
        String cleaned = InputSanitizer.sanitizeMultiline(
                "  line1\r\nline2\rline3\u0001\t  ", InputSanitizer.BILL_REMARK_MAX, true, "账单备注");
        assertEquals("line1\nline2\nline3", cleaned);

        assertEquals("😀😀\n😀",
                InputSanitizer.sanitizeMultiline("😀😀\n😀", 4, true, "账单备注"));
        assertBizValidation(
                () -> InputSanitizer.sanitizeMultiline("😀😀\n😀", 3, true, "账单备注"), "账单备注长度不能超过 3");

        assertBizValidation(
                () -> InputSanitizer.sanitizeMultiline(" \r\n\u0000 ", InputSanitizer.BIO_MAX, true, "个人简介"),
                "个人简介不能为空");
        assertNull(InputSanitizer.sanitizeMultiline(null, InputSanitizer.BIO_MAX, false, "个人简介"));
        assertNull(InputSanitizer.sanitizeMultiline(" \r\n ", InputSanitizer.BIO_MAX, false, "个人简介"));
    }

    /**
     * 断言抛出 VALIDATION_ERROR 业务异常且消息包含期望片段
     *
     * @param executable 被测操作
     * @param expectedMessageFragment 期望消息片段
     */
    private void assertBizValidation(org.junit.jupiter.api.function.Executable executable,
                                     String expectedMessageFragment) {
        BizException exception = assertThrows(BizException.class, executable);
        assertEquals(ErrorCode.VALIDATION_ERROR, exception.getErrorCode());
        assertTrue(exception.getMessage().contains(expectedMessageFragment),
                "期望消息包含 [" + expectedMessageFragment + "]，实际为: " + exception.getMessage());
    }
}
