import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liangqian/data/database/app_database.dart';
import 'package:liangqian/models/bill_models.dart';
import 'package:liangqian/models/enums.dart';
import 'package:liangqian/services/bill_export_service.dart';
import 'package:liangqian/services/import_adapters/bill_import_adapters.dart';
import 'package:liangqian/services/import_adapters/xlsx_table_reader.dart';

/// 构造包含真实小米钱包 6 列格式的 `.xlsx` 二进制字节流用于单测。
Uint8List _buildRealXiaomiXlsxBytes() {
  const sharedStringsXml =
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<sst xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" count="14" uniqueCount="14">'
      '<si><t>账单日期</t></si>'
      '<si><t>记账分类</t></si>'
      '<si><t>分类子类</t></si>'
      '<si><t>收支类型</t></si>'
      '<si><t>备注</t></si>'
      '<si><t>金额</t></si>'
      '<si><t>2026-12-31 12:08:38</t></si>'
      '<si><t>餐饮</t></si>'
      '<si><t>支出</t></si>'
      '<si><t>2026-12-31 12:00:00</t></si>'
      '<si><t>红包</t></si>'
      '<si><t>2026-12-30 21:20:00</t></si>'
      '<si><t>购物</t></si>'
      '<si><t>超市</t></si>'
      '<si><t>盒马外卖</t></si>'
      '<si><t>2026-12-30 20:49:00</t></si>'
      '<si><t>詹记</t></si>'
      '</sst>';

  const sheet1Xml =
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
      '<sheetData>'
      '<row r="1">'
      '<c r="A1" t="s"><v>0</v></c>'
      '<c r="B1" t="s"><v>1</v></c>'
      '<c r="C1" t="s"><v>2</v></c>'
      '<c r="D1" t="s"><v>3</v></c>'
      '<c r="E1" t="s"><v>4</v></c>'
      '<c r="F1" t="s"><v>5</v></c>'
      '</row>'
      // 第 1 条：2026-12-31 12:08:38 | 餐饮 | (空) | 支出 | (空) | 21
      '<row r="2">'
      '<c r="A2" t="s"><v>6</v></c>'
      '<c r="B2" t="s"><v>7</v></c>'
      '<c r="D2" t="s"><v>8</v></c>'
      '<c r="F2"><v>21</v></c>'
      '</row>'
      // 第 2 条：2026-12-31 12:00:00 | 餐饮 | (空) | 支出 | 红包 | 200
      '<row r="3">'
      '<c r="A3" t="s"><v>9</v></c>'
      '<c r="B3" t="s"><v>7</v></c>'
      '<c r="D3" t="s"><v>8</v></c>'
      '<c r="E3" t="s"><v>10</v></c>'
      '<c r="F3"><v>200</v></c>'
      '</row>'
      // 第 3 条：2026-12-30 21:20:00 | 购物 | 超市 | 支出 | 盒马外卖 | 90.57
      '<row r="4">'
      '<c r="A4" t="s"><v>11</v></c>'
      '<c r="B4" t="s"><v>12</v></c>'
      '<c r="C4" t="s"><v>13</v></c>'
      '<c r="D4" t="s"><v>8</v></c>'
      '<c r="E4" t="s"><v>14</v></c>'
      '<c r="F4"><v>90.57</v></c>'
      '</row>'
      // 第 4 条：2026-12-30 20:49:00 | 购物 | (空) | 支出 | 詹记 | 14.5
      '<row r="5">'
      '<c r="A5" t="s"><v>15</v></c>'
      '<c r="B5" t="s"><v>12</v></c>'
      '<c r="D5" t="s"><v>8</v></c>'
      '<c r="E5" t="s"><v>16</v></c>'
      '<c r="F5"><v>14.5</v></c>'
      '</row>'
      '</sheetData></worksheet>';

  final archive = Archive()
    ..addFile(
      ArchiveFile(
        'xl/sharedStrings.xml',
        utf8.encode(sharedStringsXml).length,
        utf8.encode(sharedStringsXml),
      ),
    )
    ..addFile(
      ArchiveFile(
        'xl/worksheets/sheet1.xml',
        utf8.encode(sheet1Xml).length,
        utf8.encode(sheet1Xml),
      ),
    );
  return Uint8List.fromList(ZipEncoder().encode(archive));
}

void main() {
  group('三源第三方 CSV 账单适配器（小米钱包 / 鲨鱼记账 / 通用 CSV）', () {
    test('XiaomiWalletCsvAdapter 支持 UTF-8 BOM、前置说明行、跳过不计收支与防重指纹计算', () {
      const sampleCsv =
          '\uFEFF小米钱包账单明细导出\n'
          '导出时间：2026-12-31\n'
          '交易时间,交易分类,交易对方,商品说明,收/支,金额(元),支付方式,交易单号\n'
          '2026-12-20 12:30:15,餐饮美食,瑞幸咖啡,生椰拿铁,支出,¥18.50,微信零钱,XM20261220001\n'
          '2026-12-21 09:00:00,薪资,某科技公司,12月工资,收入,"12,000.00",招商银行,XM20261221002\n'
          '2026-12-22 10:15:00,理财,余额宝,转入,不计收支,500.00,银行卡,XM20261222003\n'
          '无效时间,餐饮,商户,说明,支出,10.00,微信,XM004\n';

      const adapter = XiaomiWalletCsvAdapter();
      final result = adapter.parse(sampleCsv);

      expect(result.isValid, isTrue);
      expect(result.records.length, 2);
      expect(result.skippedRows, 2); // 1 条不计收支 + 1 条无效时间

      final r1 = result.records[0];
      expect(r1.transactionType, TransactionType.expense);
      expect(r1.amountCents, 1850);
      expect(r1.rawCategoryName, '餐饮美食');
      expect(r1.rawPaymentMethodName, '微信零钱');
      expect(r1.merchant, '瑞幸咖啡');
      expect(r1.remark, '生椰拿铁');
      expect(r1.externalRef, 'XM20261220001');

      final r2 = result.records[1];
      expect(r2.transactionType, TransactionType.income);
      expect(r2.amountCents, 1200000);

      // 同一账本内指纹稳定一致，跨账本自动隔离
      expect(r1.computeDedupHash('book_a'), r1.computeDedupHash('book_a'));
      expect(
        r1.computeDedupHash('book_a'),
        isNot(equals(r1.computeDedupHash('book_b'))),
      );
    });

    test('SharkAccountingCsvAdapter 正确解析鲨鱼记账格式', () {
      const sampleCsv =
          '日期,类型,类别,金额,账户,备注\n'
          '2026/12/18 18:45,支出,零食烟酒,26.8,中信信用卡,下班买水果\n'
          '2026年12月19日 08:20,收入,兼职,300,支付宝,设计稿费\n';

      const adapter = SharkAccountingCsvAdapter();
      final result = adapter.parse(sampleCsv);

      expect(result.isValid, isTrue);
      expect(result.records.length, 2);
      expect(result.records[0].amountCents, 2680);
      expect(result.records[0].rawCategoryName, '零食烟酒');
      expect(result.records[0].rawPaymentMethodName, '中信信用卡');
      expect(result.records[1].transactionType, TransactionType.income);
      expect(result.records[1].amountCents, 30000);
    });

    test('GenericCsvAdapter 兼容英文表头并在格式不匹配或空文件时安全报错', () {
      const englishCsv =
          'date,type,category,amount,payment_method,merchant,note\n'
          '2026-12-25 14:10,expense,Coffee,32.5,WeChat,Starbucks,Latte\n';

      const adapter = GenericCsvAdapter();
      final ok = adapter.parse(englishCsv);
      expect(ok.isValid, isTrue);
      expect(ok.records.single.amountCents, 3250);
      expect(ok.records.single.merchant, 'Starbucks');

      final empty = adapter.parse('   ');
      expect(empty.isValid, isFalse);
      expect(empty.errorMessage, isNotNull);

      final broken = adapter.parse('姓名,电话,地址\n张三,13800000000,北京\n');
      expect(broken.isValid, isFalse);
      expect(broken.errorMessage, isNotNull);
    });

    test('无收支类型列时严格按正负号区分收入与支出，并拒绝 2026-02-31 等非法日期', () {
      const adapter = GenericCsvAdapter();
      const csv = '''
日期,分类,金额,备注
2026-12-01 09:00,工资,+5000.00,月薪入账
2026-12-02 12:30,餐饮,-32.50,午饭
2024-02-29 18:00,餐饮,-18.00,闰年有效日期
2026-02-31 10:00,购物,-99.00,非法日期应跳过
''';
      final result = adapter.parse(csv);
      expect(result.isValid, isTrue);
      expect(result.records.length, 3);
      expect(result.skippedRows, 1);

      expect(result.records[0].transactionType, TransactionType.income);
      expect(result.records[0].amountCents, 500000);
      expect(result.records[1].transactionType, TransactionType.expense);
      expect(result.records[1].amountCents, 3250);
      expect(result.records[2].transactionType, TransactionType.expense);
      expect(result.records[2].amountCents, 1800);
    });

    test('原生解析真实小米钱包 6 列 .xlsx（含空分类子类不偏移、非空子类并入备注与精确整数分）', () {
      final xlsxBytes = _buildRealXiaomiXlsxBytes();
      expect(XlsxTableReader.isXlsxBytes(xlsxBytes), isTrue);

      const adapter = XiaomiWalletCsvAdapter();
      final result = adapter.parseBytes(xlsxBytes, fileName: '小米钱包账单.xlsx');

      expect(result.isValid, isTrue);
      expect(result.records.length, 4);
      expect(result.skippedRows, 0);

      expect(result.records[0].rawCategoryName, '餐饮');
      expect(result.records[0].amountCents, 2100);
      expect(result.records[0].remark, isNull);

      expect(result.records[1].rawCategoryName, '餐饮');
      expect(result.records[1].amountCents, 20000);
      expect(result.records[1].remark, '红包');

      expect(result.records[2].rawCategoryName, '购物');
      expect(result.records[2].amountCents, 9057);
      expect(result.records[2].remark, '超市 · 盒马外卖');

      expect(result.records[3].rawCategoryName, '购物');
      expect(result.records[3].amountCents, 1450);
      expect(result.records[3].remark, '詹记');
    });

    test('BillExportService 导出 .xlsx / .csv 并可由通用表格适配器无损回读', () {
      const exportService = BillExportService();
      final nowMs = DateTime(
        2026,
        12,
        31,
        15,
        20,
      ).toUtc().millisecondsSinceEpoch;
      final sampleItems = [
        BillListItem(
          bill: BillRow(
            id: 'bill_1',
            accountBookId: 'book_1',
            transactionType: 'expense',
            amountCents: 9057,
            occurredAt: nowMs,
            categoryId: 'cat_1',
            paymentMethodId: 'pm_1',
            merchant: '盒马鲜生',
            remark: '超市 · 盒马外卖',
            source: 'manual',
            createdAt: nowMs,
            updatedAt: nowMs,
          ),
          category: CategoryRow(
            id: 'cat_1',
            accountBookId: 'book_1',
            transactionType: 'expense',
            name: '购物',
            iconKey: 'shopping',
            colorKey: 'rose',
            sortOrder: 0,
            isArchived: false,
            createdAt: nowMs,
            updatedAt: nowMs,
          ),
          paymentMethod: PaymentMethodRow(
            id: 'pm_1',
            accountBookId: 'book_1',
            name: '微信',
            iconKey: 'wechat',
            sortOrder: 0,
            isArchived: false,
            createdAt: nowMs,
            updatedAt: nowMs,
          ),
        ),
      ];

      final xlsxBytes = exportService.encodeXlsx(sampleItems);
      expect(XlsxTableReader.isXlsxBytes(xlsxBytes), isTrue);

      final reParsedXlsx = const GenericCsvAdapter().parseBytes(
        xlsxBytes,
        fileName: 'export.xlsx',
      );
      expect(reParsedXlsx.isValid, isTrue);
      expect(reParsedXlsx.records.single.amountCents, 9057);
      expect(reParsedXlsx.records.single.rawCategoryName, '购物');
      expect(reParsedXlsx.records.single.rawPaymentMethodName, '微信');
      expect(reParsedXlsx.records.single.merchant, '盒马鲜生');

      final csvBytes = exportService.encodeCsv(sampleItems);
      final reParsedCsv = const GenericCsvAdapter().parseBytes(
        csvBytes,
        fileName: 'export.csv',
      );
      expect(reParsedCsv.isValid, isTrue);
      expect(reParsedCsv.records.single.amountCents, 9057);
    });
  });
}
