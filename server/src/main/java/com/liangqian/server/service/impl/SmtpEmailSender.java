package com.liangqian.server.service.impl;

import com.liangqian.server.config.EmailProperties;
import com.liangqian.server.exception.BizException;
import com.liangqian.server.pojo.enums.EmailCodePurpose;
import com.liangqian.server.pojo.enums.ErrorCode;
import com.liangqian.server.service.EmailSender;
import com.liangqian.server.utils.MaskUtils;
import jakarta.mail.internet.MimeMessage;
import lombok.extern.slf4j.Slf4j;
import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;
import org.springframework.core.io.ClassPathResource;
import org.springframework.mail.javamail.JavaMailSender;
import org.springframework.mail.javamail.MimeMessageHelper;
import org.springframework.stereotype.Component;

import java.io.IOException;
import java.io.InputStream;
import java.nio.charset.StandardCharsets;

/**
 * 生产环境 SMTP 邮箱验证码发信实现
 * <p>
 * 通过 Spring {@link JavaMailSender} 发送同时包含纯文本兜底与品牌 HTML 卡片的验证码邮件，
 * HTML 卡片中的品牌 Logo 以 {@code cid:brand-logo} 内嵌 PNG 形式关联；
 * 日志仅记录脱敏邮箱与场景，严禁输出明文验证码或 SMTP 凭据。
 */
@Slf4j
@Component
@ConditionalOnProperty(prefix = "liangqian.email", name = "mode", havingValue = "smtp")
public class SmtpEmailSender implements EmailSender {

    /**
     * HTML 邮件模板类路径
     */
    private static final String TEMPLATE_CLASSPATH = "mail/verification-code.html";

    /**
     * 品牌 Logo 类路径
     */
    private static final String LOGO_CLASSPATH = "mail/logo-mark.png";

    /**
     * 品牌 Logo 的 Content-ID，与 HTML 模板中的 {@code cid:brand-logo} 对应
     */
    private static final String LOGO_CONTENT_ID = "brand-logo";

    /**
     * 品牌 Logo 的 MIME 类型
     */
    private static final String LOGO_MIME_TYPE = "image/png";

    /**
     * 发件人显示名称
     */
    private static final String FROM_PERSONAL = "两钱 LIANGQIAN";

    /**
     * 高危场景的浅暖红/琥珀色高亮警告框模板
     */
    private static final String SAFETY_BLOCK_HIGH_RISK =
            "<div style=\"padding:14px 16px;background-color:#FEF3C7;border-left:4px solid #F59E0B;border-radius:8px;"
                    + "font-size:13px;line-height:21px;color:#92400E;\">"
                    + "<strong style=\"font-weight:700;\">安全提醒：</strong>%s</div>";

    /**
     * 常规场景的柔和灰色安全提示模板
     */
    private static final String SAFETY_BLOCK_NORMAL =
            "<div style=\"padding:14px 16px;background-color:#F8FAFC;border-left:4px solid #CBD5E1;border-radius:8px;"
                    + "font-size:13px;line-height:21px;color:#64748B;\">%s</div>";

    /**
     * Spring 邮件发送器
     */
    private final JavaMailSender mailSender;

    /**
     * 邮件发信配置
     */
    private final EmailProperties emailProperties;

    /**
     * 预加载到内存的 HTML 邮件模板，避免每次发信重复读盘
     */
    private final String htmlTemplate;

    /**
     * 预加载的品牌 Logo 资源
     */
    private final ClassPathResource logoResource;

    /**
     * 构造 SMTP 发信实现并预加载 HTML 模板与 Logo 资源
     *
     * @param mailSender Spring 邮件发送器
     * @param emailProperties 邮件发信配置
     */
    public SmtpEmailSender(JavaMailSender mailSender, EmailProperties emailProperties) {
        this.mailSender = mailSender;
        this.emailProperties = emailProperties;
        this.htmlTemplate = loadHtmlTemplate();
        this.logoResource = new ClassPathResource(LOGO_CLASSPATH);
    }

    /**
     * 发送指定场景的 HTML 品牌验证码邮件
     * <p>
     * 发信异常统一转换为 {@link ErrorCode#INTERNAL_ERROR} 业务异常，
     * 日志仅记录脱敏邮箱与场景且严禁打印明文验证码。
     *
     * @param toEmail 归一化后的收件邮箱
     * @param purpose 验证码使用场景
     * @param code 6 位纯数字验证码
     * @param ttlSeconds 验证码有效期（秒）
     */
    @Override
    public void sendVerificationCode(String toEmail, EmailCodePurpose purpose, String code, long ttlSeconds) {
        String maskedEmail = MaskUtils.maskEmail(toEmail);
        // 将秒级有效期向上取整为分钟展示文案，至少展示 1 分钟
        long ttlMinutes = Math.max(1L, (ttlSeconds + 59L) / 60L);
        try {
            MimeMessage mimeMessage = mailSender.createMimeMessage();
            MimeMessageHelper helper = new MimeMessageHelper(mimeMessage, MimeMessageHelper.MULTIPART_MODE_MIXED_RELATED, StandardCharsets.UTF_8.name());
            helper.setFrom(emailProperties.getFrom(), FROM_PERSONAL);
            helper.setTo(toEmail);
            helper.setSubject(purpose.getSubject());
            // 同时携带纯文本兜底与 HTML 卡片正文
            helper.setText(buildPlainText(purpose, code, ttlMinutes), buildHtmlText(purpose, code, ttlMinutes));
            // addInline 必须在 setText 之后调用，否则 Spring MimeMessageHelper 会因已确定正文结构而抛异常
            helper.addInline(LOGO_CONTENT_ID, logoResource, LOGO_MIME_TYPE);
            mailSender.send(mimeMessage);
            log.info("验证码邮件发送成功，收件邮箱={}，场景={}", maskedEmail, purpose.name());
        } catch (Exception ex) {
            log.error("验证码邮件发送失败，收件邮箱={}，场景={}", maskedEmail, purpose.name(), ex);
            throw new BizException(ErrorCode.INTERNAL_ERROR, "验证码邮件发送失败，请稍后重试", ex);
        }
    }

    /**
     * 从类路径预加载 HTML 邮件模板
     *
     * @return UTF-8 编码的模板全文
     */
    private String loadHtmlTemplate() {
        ClassPathResource templateResource = new ClassPathResource(TEMPLATE_CLASSPATH);
        try (InputStream inputStream = templateResource.getInputStream()) {
            return new String(inputStream.readAllBytes(), StandardCharsets.UTF_8);
        } catch (IOException ex) {
            throw new IllegalStateException("加载验证码邮件模板失败: " + TEMPLATE_CLASSPATH, ex);
        }
    }

    /**
     * 渲染 HTML 邮件正文
     * <p>
     * 高危场景渲染浅暖红/琥珀色高亮警告框，常规场景渲染柔和灰色安全提示。
     *
     * @param purpose 验证码使用场景
     * @param code 6 位纯数字验证码
     * @param ttlMinutes 有效期（分钟）
     * @return 渲染后的 HTML 正文
     */
    private String buildHtmlText(EmailCodePurpose purpose, String code, long ttlMinutes) {
        String safetyBlock;
        if (purpose.isHighRisk()) {
            safetyBlock = SAFETY_BLOCK_HIGH_RISK.formatted(purpose.getSafetyTip());
        } else {
            safetyBlock = SAFETY_BLOCK_NORMAL.formatted(purpose.getSafetyTip());
        }
        return htmlTemplate
                .replace("{{TITLE}}", purpose.getTitle())
                .replace("{{ACTION_DESC}}", purpose.getActionDesc())
                .replace("{{CODE}}", code)
                .replace("{{TTL_MINUTES}}", String.valueOf(ttlMinutes))
                .replace("{{SAFETY_BLOCK}}", safetyBlock);
    }

    /**
     * 构造纯文本兜底正文
     *
     * @param purpose 验证码使用场景
     * @param code 6 位纯数字验证码
     * @param ttlMinutes 有效期（分钟）
     * @return 纯文本正文
     */
    private String buildPlainText(EmailCodePurpose purpose, String code, long ttlMinutes) {
        return """
                %s

                %s

                验证码：%s
                验证码在 %d 分钟内有效，请勿泄露给他人。

                %s

                两钱 · 两钱烟火，三餐四季
                此邮件由系统自动发送，请勿直接回复。
                """.formatted(purpose.getTitle(), purpose.getActionDesc(), code, ttlMinutes, purpose.getSafetyTip());
    }
}
