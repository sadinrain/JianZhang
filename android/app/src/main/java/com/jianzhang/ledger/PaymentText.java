package com.jianzhang.ledger;

import java.math.BigDecimal;
import java.text.Normalizer;
import java.time.LocalDate;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

/** Extract only the fields needed for a suggestion, never retain the message. */
final class PaymentText {
    private static final String NUMBER = "((?:\\d{1,3}(?:,\\d{3})+|\\d{1,9})(?:\\.\\d{1,2})?)(?!\\d|[.,]\\d)";
    private static final Pattern[] PRICES = {
        Pattern.compile("(?:实付(?:金额)?|实际支付|支付金额|付款金额|消费金额|交易金额|扣款金额|支付成功|成功支付|已支付|消费|支出|付款成功|扣款成功|金额)[:\\s]*[-−]?(?:人民币|¥|CNY)?\\s*" + NUMBER + "(?=元|\\s|$|[，,。;])"),
        Pattern.compile("(?:¥|人民币|CNY)\\s*[-−]?" + NUMBER),
        Pattern.compile("(?<!\\d)(?<!\\d[.,])" + NUMBER + "元"),
        Pattern.compile("(?m)^[-−]?(\\d{1,9}\\.\\d{2})$")
    };
    private static final Pattern DATE = Pattern.compile("(20\\d\\d)[年./-](\\d{1,2})[月./-](\\d{1,2})");
    private static final Pattern SHOP = Pattern.compile(
        "(?:商户(?:全称|名称)?|商家(?:名称)?|收款方|交易对方|商品(?:说明)?|付款给|已向|您在|您向)[:\\s]*([^\\n,;。]{1,40}?)(?=\\n|,|;|。|支付|付款|消费|金额|扣款|¥|$)");
    private static final Pattern METHOD = Pattern.compile(
        "(?:支付方式|付款方式|扣款账户|支付账户)[:\\s]*([^\\n,;。]{1,36})|([\\u4e00-\\u9fa5]{2,6}银行(?:储蓄卡|信用卡|借记卡)?(?:\\(\\d{4}\\))?|零钱通|微信零钱|零钱支付|支付宝余额|余额宝)");

    final long cents;
    final String shop, method, date, type;

    private PaymentText(long cents, String shop, String method, LocalDate date, String type) {
        this.cents = cents;
        this.shop = shop;
        this.method = method;
        this.date = date.toString();
        this.type = type;
    }

    static PaymentText parse(String raw, LocalDate when, boolean screenshot) {
        String text = Normalizer.normalize(raw, Normalizer.Form.NFKC)
            .replaceAll("[\\t \\r\\u00a0]", "").replaceAll("\\n+", "\n").trim();
        if (text.isEmpty() || text.matches("(?s).*(验证码|动态码|支付失败|交易失败|待付款|待支付|支付密码|付款码|交易关闭|支付未成功).*")) return null;
        if (!screenshot && !text.matches("(?s).*(支付成功|付款成功|成功支付|已支付|已付款|消费|支出|扣款|交易提醒|支付凭证|支付通知|退款成功).*")) return null;

        long cents = 0;
        for (Pattern p : PRICES) {
            Matcher match = p.matcher(text);
            while (match.find()) {
                String before = text.substring(Math.max(0, match.start()-7),match.start());
                if (before.matches("(?s).*(?:余额|优惠|立减|原价|折扣|节省|可用额度)[:¥]?$")) continue;
                long value = new BigDecimal(match.group(1).replace(",","")).movePointRight(2).longValueExact();
                if (value > 0 && value <= 99999999999L) {
                    cents = value;
                    break;
                }
            }
            if (cents > 0) break;
        }
        if (cents == 0) return null;
        Matcher date = DATE.matcher(text);
        if (date.find()) {
            try {
                when = LocalDate.of(Integer.parseInt(date.group(1)), Integer.parseInt(date.group(2)), Integer.parseInt(date.group(3)));
            } catch (java.time.DateTimeException ignored) { /* Use capture date. */ }
        }
        Matcher merchant = SHOP.matcher(text);
        String shop = merchant.find() ? merchant.group(1) : "";
        if (shop.isEmpty()) {
            Matcher common = Pattern.compile("瑞幸咖啡|星巴克|美团外卖|饿了么|滴滴出行|京东|淘宝|拼多多|麦当劳|肯德基").matcher(text);
            if (common.find()) shop = common.group();
        }
        Matcher account = METHOD.matcher(text);
        String method = account.find() ? (account.group(1) != null ? account.group(1) : account.group(2)) : "";
        String type = text.contains("退款") ? "refund" :
            text.matches("(?s).*(转账|提现|还款|充值).*") ? "transfer" :
            text.matches("(?s).*(收款成功|收入到账|已收款).*") ? "income" : "expense";
        return new PaymentText(cents, shop, method, when, type);
    }
}
