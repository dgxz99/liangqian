package com.liangqian.server.service.impl;

import com.liangqian.server.config.EmailProperties;
import com.liangqian.server.exception.BizException;
import com.liangqian.server.pojo.enums.EmailCodePurpose;
import com.liangqian.server.pojo.enums.ErrorCode;
import com.liangqian.server.utils.MaskUtils;
import jakarta.mail.BodyPart;
import jakarta.mail.Multipart;
import jakarta.mail.Session;
import jakarta.mail.internet.InternetAddress;
import jakarta.mail.internet.MimeMessage;
import lombok.Data;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.ArgumentCaptor;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;
import org.springframework.mail.MailSendException;
import org.springframework.mail.javamail.JavaMailSender;

import java.io.InputStream;
import java.nio.charset.StandardCharsets;
import java.util.ArrayList;
import java.util.List;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertInstanceOf;
import static org.junit.jupiter.api.Assertions.assertNotNull;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.doThrow;
import static org.mockito.Mockito.lenient;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

/**
 * {@link SmtpEmailSender} 单元测试
 * <p>
 * 通过 Mockito 模拟 {@link JavaMailSender} 并返回真实 {@link MimeMessage}，
 * 解析发出的 MIME 结构验证主题、发件人、收件人、纯文本兜底、HTML 卡片正文、
 * CID 内嵌 Logo 附件、高危不可逆提示以及发信异常包装。
 */
@ExtendWith(MockitoExtension.class)
class SmtpEmailSenderTest {

    /**
     * 模拟的 Spring 邮件发送器
     */
    @Mock
    private JavaMailSender mailSender;

    /**
     * 被测 SMTP 发信实现
     */
    private SmtpEmailSender smtpEmailSender;

    /**
     * 初始化邮件配置、MIME 消息桩与被测 SMTP 发信实现
     */
    @BeforeEach
    void setUp() {
        EmailProperties emailProperties = new EmailProperties();
        emailProperties.setMode("smtp");
        emailProperties.setFrom("no-reply@test.local");
        lenient().when(mailSender.createMimeMessage()).thenAnswer(invocation -> new MimeMessage((Session) null));
        smtpEmailSender = new SmtpEmailSender(mailSender, emailProperties);
    }

    /**
     * 验证发送 LOGIN 场景验证码邮件时的 MIME 主题、收发人、双正文、CID Logo 与普通安全提示
     *
     * @throws Exception 解析 MIME 消息失败时抛出
     */
    @Test
    void shouldSendHtmlVerificationCodeMailWithInlineLogo() throws Exception {
        smtpEmailSender.sendVerificationCode("user@example.com", EmailCodePurpose.LOGIN, "123456", 300L);

        MimeMessage message = captureSentMimeMessage();
        assertEquals(EmailCodePurpose.LOGIN.getSubject(), message.getSubject());
        assertEquals("两钱 LIANGQIAN", ((InternetAddress) message.getFrom()[0]).getPersonal());
        assertEquals("no-reply@test.local", ((InternetAddress) message.getFrom()[0]).getAddress());
        assertEquals("user@example.com", ((InternetAddress) message.getRecipients(MimeMessage.RecipientType.TO)[0]).getAddress());

        MimeParts parts = collectMimeParts(message);
        assertNotNull(parts.getPlainText(), "邮件应包含纯文本兜底正文");
        assertTrue(parts.getPlainText().contains("123456"), "纯文本正文应包含验证码");
        assertTrue(parts.getPlainText().contains("5 分钟"), "纯文本正文应包含有效分钟数");
        assertTrue(parts.getPlainText().contains(EmailCodePurpose.LOGIN.getSafetyTip()), "纯文本正文应包含安全提示");

        assertNotNull(parts.getHtmlText(), "邮件应包含 HTML 正文");
        assertTrue(parts.getHtmlText().contains(EmailCodePurpose.LOGIN.getTitle()), "HTML 应包含场景标题");
        assertTrue(parts.getHtmlText().contains(EmailCodePurpose.LOGIN.getActionDesc()), "HTML 应包含场景引导语");
        assertTrue(parts.getHtmlText().contains("123456"), "HTML 应包含渲染后的验证码");
        assertTrue(parts.getHtmlText().contains("5"), "HTML 应包含有效分钟数");
        assertTrue(parts.getHtmlText().contains("cid:brand-logo"), "HTML 应引用 CID 内嵌 Logo");
        assertTrue(parts.getHtmlText().contains(EmailCodePurpose.LOGIN.getSafetyTip()), "HTML 应包含常规安全提示");
        assertFalse(parts.getHtmlText().contains("#FEF3C7"), "常规场景不应渲染高危警告框");
        assertFalse(parts.getHtmlText().contains("{{"), "HTML 占位符应全部被替换");

        assertEquals(1, parts.getInlineImages().size(), "应内嵌 1 个品牌 Logo 图片附件");
        MimePartInfo logo = parts.getInlineImages().getFirst();
        assertEquals("<brand-logo>", logo.contentId(), "内嵌 Logo 的 Content-ID 应为 brand-logo");
        assertTrue(logo.contentType().startsWith("image/png"), "内嵌 Logo 应为 PNG 图片");
        assertTrue(logo.bytes().length > 0, "内嵌 Logo 内容不应为空");
        assertTrue(logo.disposition() != null && logo.disposition().toLowerCase().contains("inline"), "Logo 应以 inline 方式内嵌");
    }

    /**
     * 验证 DELETE_ACCOUNT 场景渲染不可逆高危提示与高亮警告框
     *
     * @throws Exception 解析 MIME 消息失败时抛出
     */
    @Test
    void shouldRenderHighRiskWarningForDeleteAccount() throws Exception {
        smtpEmailSender.sendVerificationCode("user@example.com", EmailCodePurpose.DELETE_ACCOUNT, "654321", 300L);

        MimeMessage message = captureSentMimeMessage();
        assertEquals(EmailCodePurpose.DELETE_ACCOUNT.getSubject(), message.getSubject());

        MimeParts parts = collectMimeParts(message);
        assertNotNull(parts.getHtmlText());
        assertTrue(parts.getHtmlText().contains("654321"), "HTML 应包含渲染后的验证码");
        assertTrue(parts.getHtmlText().contains("注销操作不可逆，账号注销后将立即失效且无法恢复，请务必确认系本人操作。"), "HTML 应包含不可逆高危提示");
        assertTrue(parts.getHtmlText().contains("#FEF3C7"), "高危场景应渲染高亮警告框");
        assertFalse(parts.getHtmlText().contains("{{"), "HTML 占位符应全部被替换");
        assertEquals(1, parts.getInlineImages().size(), "高危场景同样应内嵌品牌 Logo");
    }

    /**
     * 验证发信异常被包装为 INTERNAL_ERROR 业务异常并保留根因
     */
    @Test
    void shouldWrapMailSendExceptionIntoBizException() {
        doThrow(new MailSendException("smtp down")).when(mailSender).send(any(MimeMessage.class));

        BizException exception = assertThrows(BizException.class, () -> smtpEmailSender.sendVerificationCode("user@example.com", EmailCodePurpose.LOGIN, "123456", 300L));
        assertEquals(ErrorCode.INTERNAL_ERROR, exception.getErrorCode());
        assertEquals("验证码邮件发送失败，请稍后重试", exception.getMessage());
        assertInstanceOf(MailSendException.class, exception.getCause());
    }

    /**
     * 验证日志脱敏邮箱仅保留本地部分前两位与域名，非法输入统一脱敏为掩码
     */
    @Test
    void shouldMaskEmailForProductionLogs() {
        assertEquals("ab***@example.com", MaskUtils.maskEmail("abc@example.com"));
        assertEquals("a***@example.com", MaskUtils.maskEmail("a@example.com"));
        assertEquals("***", MaskUtils.maskEmail("invalid-email"));
        assertEquals("***", MaskUtils.maskEmail(null));
    }

    /**
     * 捕获并校验实际发送的 MIME 消息
     *
     * @return 实际发送的 MIME 消息
     */
    private MimeMessage captureSentMimeMessage() throws Exception {
        ArgumentCaptor<MimeMessage> captor = ArgumentCaptor.forClass(MimeMessage.class);
        verify(mailSender).send(captor.capture());
        MimeMessage message = captor.getValue();
        assertNotNull(message);
        message.saveChanges();
        return message;
    }

    /**
     * 递归收集 MIME 消息中的所有文本与内嵌图片部件
     *
     * @param message 已发送的 MIME 消息
     * @return 汇总后的 MIME 部件信息
     * @throws Exception 解析消息内容失败时抛出
     */
    private MimeParts collectMimeParts(MimeMessage message) throws Exception {
        MimeParts parts = new MimeParts();
        collectFromContent(message.getContent(), parts);
        return parts;
    }

    /**
     * 递归遍历 Multipart 或单个部件内容
     *
     * @param content MIME 内容
     * @param parts 收集结果
     * @throws Exception 解析部件内容失败时抛出
     */
    private void collectFromContent(Object content, MimeParts parts) throws Exception {
        if (content instanceof Multipart multipart) {
            for (int i = 0; i < multipart.getCount(); i++) {
                BodyPart bodyPart = multipart.getBodyPart(i);
                collectFromPart(bodyPart, parts);
            }
        } else if (content instanceof String text) {
            parts.setPlainText(text);
        }
    }

    /**
     * 解析单个 MIME 部件并按内容类型归类
     *
     * @param bodyPart MIME 部件
     * @param parts 收集结果
     * @throws Exception 解析部件失败时抛出
     */
    private void collectFromPart(BodyPart bodyPart, MimeParts parts) throws Exception {
        String contentType = bodyPart.getContentType();
        Object content = bodyPart.getContent();
        if (content instanceof Multipart nested) {
            collectFromContent(nested, parts);
            return;
        }
        if (contentType.toLowerCase().startsWith("text/plain")) {
            parts.setPlainText(extractText(content));
            return;
        }
        if (contentType.toLowerCase().startsWith("text/html")) {
            parts.setHtmlText(extractText(content));
            return;
        }
        if (contentType.toLowerCase().startsWith("image/")) {
            byte[] bytes;
            try (InputStream inputStream = bodyPart.getInputStream()) {
                bytes = inputStream.readAllBytes();
            }
            String[] contentIdHeaders = bodyPart.getHeader("Content-ID");
            String contentId = contentIdHeaders != null && contentIdHeaders.length > 0 ? contentIdHeaders[0] : null;
            parts.getInlineImages().add(new MimePartInfo(
                    contentType,
                    contentId,
                    bodyPart.getDisposition(),
                    bytes));
        }
    }

    /**
     * 从部件内容中提取文本
     *
     * @param content 部件内容
     * @return 文本字符串
     */
    private String extractText(Object content) {
        if (content instanceof String text) {
            return text;
        }
        if (content instanceof InputStream inputStream) {
            try (InputStream stream = inputStream) {
                return new String(stream.readAllBytes(), StandardCharsets.UTF_8);
            } catch (Exception ex) {
                throw new IllegalStateException("读取邮件文本内容失败", ex);
            }
        }
        return String.valueOf(content);
    }

    /**
     * 收集到的 MIME 部件汇总
     */
    @Data
    private static final class MimeParts {

        /**
         * 纯文本兜底正文
         */
        private String plainText;

        /**
         * HTML 卡片正文
         */
        private String htmlText;

        /**
         * 内嵌图片附件列表
         */
        private final List<MimePartInfo> inlineImages = new ArrayList<>();
    }

    /**
     * 单个 MIME 图片部件信息
     *
     * @param contentType 部件内容类型
     * @param contentId 部件 Content-ID
     * @param disposition 部件处置方式
     * @param bytes 部件原始字节
     */
    private record MimePartInfo(String contentType, String contentId, String disposition, byte[] bytes) {
    }
}
