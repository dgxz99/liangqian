import 'dart:io';
import 'dart:typed_data';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';
import 'package:liangqian/data/database/app_database.dart';
import 'package:liangqian/data/repositories/bill_repository.dart';
import 'package:liangqian/data/sync/sync_contracts.dart';
import 'package:liangqian/models/enums.dart';
import 'package:liangqian/services/local_bootstrap_service.dart';
import 'package:liangqian/services/local_media_service.dart';
import 'package:liangqian/services/preferences_service.dart';
import 'package:liangqian/utils/app_clock.dart';
import 'package:liangqian/utils/format_utils.dart';
import 'package:liangqian/utils/id_generator.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _StepClock implements AppClock {
  _StepClock(this._ms);
  int _ms;

  @override
  int nowUtcMs() => _ms += 1000;

  @override
  DateTime nowUtc() => DateTime.fromMillisecondsSinceEpoch(_ms, isUtc: true);
}

void main() {
  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  group('BillRepository 与 LocalMediaService 完整账单闭环', () {
    late AppDatabase db;
    late Directory tempDir;
    late BillRepository billRepo;
    late LocalMediaService mediaService;
    late String bookId;
    late String foodCatId;
    late String salaryCatId;
    late String wechatPayId;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      final sp = await SharedPreferences.getInstance();
      db = AppDatabase.inMemory();
      tempDir = await Directory.systemTemp.createTemp('liangqian_media_test_');
      final clock = _StepClock(
        DateTime.utc(2026, 12, 15, 8, 0).millisecondsSinceEpoch,
      );
      final idGen = UuidV7Generator();
      final prefs = PreferencesService(sp);
      final outbox = SyncOutboxWriter(
        db: db,
        idGenerator: idGen,
        clock: clock,
        syncEngine: const NoopLocalSyncEngine(),
      );

      final bootstrap = LocalBootstrapService(
        db: db,
        preferences: prefs,
        idGenerator: idGen,
        clock: clock,
      );
      bookId = await bootstrap.ensureInitialized();

      final cats = await db.select(db.categories).get();
      foodCatId = cats.firstWhere((c) => c.name == '餐饮').id;
      salaryCatId = cats.firstWhere((c) => c.name == '工资').id;
      final pays = await db.select(db.paymentMethods).get();
      wechatPayId = pays.firstWhere((p) => p.name == '微信').id;

      billRepo = BillRepository(
        db: db,
        idGenerator: idGen,
        clock: clock,
        outboxWriter: outbox,
      );
      mediaService = LocalMediaService(
        db: db,
        idGenerator: idGen,
        clock: clock,
        documentsDirProvider: () async => tempDir,
      );
    });

    tearDown(() async {
      await db.close();
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('账单 CRUD、按月实时汇总、软删除与 3 秒撤销恢复以及最近商户查询', () async {
      final dec10 = DateTime(
        2026,
        12,
        10,
        12,
        30,
      ).toUtc().millisecondsSinceEpoch;
      final dec12 = DateTime(
        2026,
        12,
        12,
        19,
        15,
      ).toUtc().millisecondsSinceEpoch;

      final b1 = await billRepo.createBill(
        accountBookId: bookId,
        transactionType: TransactionType.expense,
        amountCents: 4250,
        occurredAtUtcMs: dec10,
        categoryId: foodCatId,
        paymentMethodId: wechatPayId,
        merchant: '瑞幸咖啡',
        remark: '生椰拿铁少冰',
      );
      await billRepo.createBill(
        accountBookId: bookId,
        transactionType: TransactionType.income,
        amountCents: 800000,
        occurredAtUtcMs: dec12,
        categoryId: salaryCatId,
        paymentMethodId: wechatPayId,
      );

      final monthKey = DateTimeBoundary.formatMonthKey(2026, 12);
      final summary1 = await billRepo
          .watchMonthlyLedger(accountBookId: bookId, monthKey: monthKey)
          .first;
      expect(summary1.totalExpenseCents, 4250);
      expect(summary1.totalIncomeCents, 800000);
      expect(summary1.netBalanceCents, 800000 - 4250);
      expect(summary1.dayGroups.length, 2);
      expect(summary1.dayGroups.first.dateKey, '2026-12-12'); // 降序排列
      expect(summary1.dayGroups.last.items.first.displayTitle, '餐饮 · 瑞幸咖啡');

      // 最近商户快选查询
      final merchants = await billRepo.getRecentMerchants(
        accountBookId: bookId,
      );
      expect(merchants, ['瑞幸咖啡']);

      // 软删除后汇总立即扣减
      await billRepo.softDeleteBill(b1.id);
      final summaryDeleted = await billRepo
          .watchMonthlyLedger(accountBookId: bookId, monthKey: monthKey)
          .first;
      expect(summaryDeleted.totalExpenseCents, 0);
      expect(summaryDeleted.billCount, 1);

      // 撤销恢复后汇总与条目原位还原
      await billRepo.restoreBill(b1.id);
      final summaryRestored = await billRepo
          .watchMonthlyLedger(accountBookId: bookId, monthKey: monthKey)
          .first;
      expect(summaryRestored.totalExpenseCents, 4250);
      expect(summaryRestored.billCount, 2);
    });

    test('本地多图附件落盘、SHA-256 校验、详情关联查询与编辑软删附件', () async {
      final asset1 = await mediaService.saveBillImageBytes(
        accountBookId: bookId,
        rawBytes: Uint8List.fromList([1, 2, 3, 4, 5, 6]),
        originalFileName: 'meal1.jpg',
        skipNativeCompress: true,
      );
      final asset2 = await mediaService.saveBillImageBytes(
        accountBookId: bookId,
        rawBytes: Uint8List.fromList([9, 8, 7, 6, 5, 4]),
        originalFileName: 'meal2.png',
        skipNativeCompress: true,
      );

      expect(asset1.sha256.length, 64);
      expect(asset1.uploadStatus, MediaUploadStatus.pending.dbValue);
      final file1 = await mediaService.resolveLocalFile(asset1.localPath);
      expect(file1, isNotNull);
      expect(await file1!.exists(), isTrue);

      final bill = await billRepo.createBill(
        accountBookId: bookId,
        transactionType: TransactionType.expense,
        amountCents: 6800,
        occurredAtUtcMs: DateTime(
          2026,
          12,
          14,
          18,
          0,
        ).toUtc().millisecondsSinceEpoch,
        categoryId: foodCatId,
        paymentMethodId: wechatPayId,
        attachmentAssetIds: [asset1.id, asset2.id],
      );

      final detail = await billRepo.getBillDetail(bill.id);
      expect(detail, isNotNull);
      expect(detail!.attachments.length, 2);
      expect(detail.item.attachmentCount, 2);

      // 编辑移除第 1 张图片后，仅剩第 2 张，且第 1 张保留软删墓碑
      await billRepo.updateBill(
        billId: bill.id,
        accountBookId: bookId,
        transactionType: TransactionType.expense,
        amountCents: 7200,
        occurredAtUtcMs: bill.occurredAt,
        categoryId: foodCatId,
        paymentMethodId: wechatPayId,
        attachmentAssetIds: [asset2.id],
      );

      final updated = await billRepo.getBillDetail(bill.id);
      expect(updated!.item.bill.amountCents, 7200);
      expect(updated.attachments.length, 1);
      expect(updated.attachments.first.asset.id, asset2.id);

      final allAttRows = await db.select(db.billAttachments).get();
      expect(allAttRows.where((r) => r.deletedAt != null).length, 1);
    });
  });
}
