package com.jianzhang.ledger;

import java.time.LocalDate;

/** Standalone JVM fixtures for both native entry points, only synthetic data. */
public class PaymentTextTest {
    static final LocalDate TODAY = LocalDate.of(2026, 12, 25);

    static PaymentText expect(String input, boolean image, long cents) {
        PaymentText p = PaymentText.parse(input, TODAY, image);
        if ((p == null ? 0 : p.cents) != cents)
            throw new AssertionError(input + " -> " + (p == null ? 0 : p.cents));
        return p;
    }

    public static void main(String[] args) throws Exception {
        for (String path : args) {
            PaymentText image = expect(java.nio.file.Files.readString(java.nio.file.Path.of(path)),true,2850);
            if(!image.shop.equals("示例咖啡") || !image.method.equals("零钱") || !image.date.equals("2026-12-21"))
                throw new AssertionError("Missing OCR fields");
        }
        PaymentText p = expect("支付成功\n￥ 28.50\n商户名称 瑞幸咖啡\n支付方式 招商银行(1234)\n交易时间 2026-12-21 12:30", true, 2850);
        if (!p.shop.equals("瑞幸咖啡") || !p.method.equals("招商银行(1234)") || !p.date.equals("2026-12-21")) throw new AssertionError();
        expect("微信支付\n支付成功，金额 28.50 元\n商家：虚构商店",false,2850);
        expect("支付宝\n您在测试超市消费人民币1,200.05元，余额300.00元",false,120005);
        expect("支付宝\n支付成功，金额28.50，商家：虚构商户",false,2850);
        expect("微信支付\n支付成功\n-9.90",true,990);
        expect("支付宝\n支付成功 18元，余额1000元",false,1800);
        expect("消费提醒\n消费100.00元，可用余额1,200.00元",false,10000);
        expect("消费提醒\n可用余额200元",false,0);
        expect("消费验证码 ￥200.00",false,0);
        expect("交易失败，支付金额：￥100",true,0);
        expect("普通消息 88元",false,0);
        expect("付款成功，金额为0.00元",false,0);
        expect("支付成功\n订单号：202612250000000",true,0);
        expect("优惠 ¥5.00\n实付金额 ¥39.90",true,3990);
        if(!expect("退款成功 8.00元",false,800).type.equals("refund")) throw new AssertionError();
        if(!expect("信用卡还款，支出 90元",false,9000).type.equals("transfer")) throw new AssertionError();
        System.out.println("PaymentText fixtures passed");
    }
}
