import 'dart:io';
import 'dart:ui' as ui;

import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../data/database/app_database.dart';
import '../models/enums.dart';
import '../utils/app_clock.dart';
import '../utils/format_utils.dart';
import '../utils/id_generator.dart';

/// 移动端账单通用图片选图、压缩、SHA-256 去重落盘与沙盒解析服务（任务 5.2）。
///
/// 压缩策略：长边限制最大 1600px、质量 82%、优先 `image/webp`（不支持时回退 `image/jpeg`），
/// 统一存入应用沙盒 `media/bills/<yyyy-MM>/<sha256>.<ext>` 并写入 `media_assets` 表，
/// 为第二批云端媒体秒传与两阶段同步做好无缝准备。
class LocalMediaService {
  LocalMediaService({
    required this.db,
    required this.idGenerator,
    required this.clock,
    ImagePicker? picker,
    Future<Directory> Function()? documentsDirProvider,
  }) : _picker = picker ?? ImagePicker(),
       _documentsDirProvider =
           documentsDirProvider ?? getApplicationDocumentsDirectory;

  static const int maxLongEdge = 1600;
  static const int maxAttachmentsPerBill = 9;

  final AppDatabase db;
  final IdGenerator idGenerator;
  final AppClock clock;
  final ImagePicker _picker;
  final Future<Directory> Function() _documentsDirProvider;

  /// 从系统相册（支持多选）或相机选取账单图片，压缩落盘并入库 `media_assets`。
  Future<List<MediaAssetRow>> pickAndSaveBillImages({
    required String accountBookId,
    required ImageSource source,
    int maxCount = maxAttachmentsPerBill,
  }) async {
    if (maxCount <= 0) return const [];

    final pickedFiles = <XFile>[];
    if (source == ImageSource.gallery) {
      if (maxCount == 1) {
        final single = await _picker.pickImage(
          source: ImageSource.gallery,
          maxWidth: maxLongEdge.toDouble(),
          maxHeight: maxLongEdge.toDouble(),
          imageQuality: 85,
        );
        if (single != null) pickedFiles.add(single);
      } else {
        final multi = await _picker.pickMultiImage(
          maxWidth: maxLongEdge.toDouble(),
          maxHeight: maxLongEdge.toDouble(),
          imageQuality: 85,
          limit: maxCount,
        );
        pickedFiles.addAll(multi.take(maxCount));
      }
    } else {
      final shot = await _picker.pickImage(
        source: ImageSource.camera,
        maxWidth: maxLongEdge.toDouble(),
        maxHeight: maxLongEdge.toDouble(),
        imageQuality: 85,
      );
      if (shot != null) pickedFiles.add(shot);
    }

    final saved = <MediaAssetRow>[];
    for (final file in pickedFiles) {
      final bytes = await file.readAsBytes();
      final row = await saveBillImageBytes(
        accountBookId: accountBookId,
        rawBytes: bytes,
        originalFileName: file.name,
      );
      saved.add(row);
    }
    return saved;
  }

  /// 将原始图片字节压缩、计算 SHA-256 与宽高、写入本地沙盒并落库 `media_assets`。
  ///
  /// 独立暴露此方法便于纯 Dart 单元测试稳定验证压缩/哈希/落库逻辑，无需依赖平台通道。
  Future<MediaAssetRow> saveBillImageBytes({
    required String accountBookId,
    required Uint8List rawBytes,
    String? originalFileName,
    bool skipNativeCompress = false,
  }) async {
    Uint8List finalBytes = rawBytes;
    var ext = 'jpg';
    var mimeType = 'image/jpeg';

    if (!skipNativeCompress) {
      try {
        final compressed = await FlutterImageCompress.compressWithList(
          rawBytes,
          minWidth: maxLongEdge,
          minHeight: maxLongEdge,
          quality: 82,
          format: CompressFormat.webp,
        );
        if (compressed.isNotEmpty) {
          finalBytes = compressed;
          ext = 'webp';
          mimeType = 'image/webp';
        }
      } catch (_) {
        // 模拟器或测试环境无原生压缩通道时优雅回退原图字节
        final origExt = originalFileName == null
            ? ''
            : p.extension(originalFileName).replaceFirst('.', '').toLowerCase();
        if (origExt == 'png') {
          ext = 'png';
          mimeType = 'image/png';
        } else if (origExt == 'webp') {
          ext = 'webp';
          mimeType = 'image/webp';
        }
      }
    } else if (originalFileName != null) {
      final origExt = p
          .extension(originalFileName)
          .replaceFirst('.', '')
          .toLowerCase();
      if (origExt == 'png') {
        ext = 'png';
        mimeType = 'image/png';
      } else if (origExt == 'webp') {
        ext = 'webp';
        mimeType = 'image/webp';
      }
    }

    // 1. 计算内容 SHA-256 摘要（用于本地文件去重与二期云端秒传）
    final hash = sha256.convert(finalBytes).toString();
    final nowLocal = clock.nowUtc().toLocal();
    final monthFolder = DateTimeBoundary.formatMonthKey(
      nowLocal.year,
      nowLocal.month,
    );
    final relativePath = p.join('media', 'bills', monthFolder, '$hash.$ext');

    // 2. 写入应用文档沙盒目录
    final docDir = await _documentsDirProvider();
    final targetFile = File(p.join(docDir.path, relativePath));
    await targetFile.parent.create(recursive: true);
    if (!await targetFile.exists()) {
      await targetFile.writeAsBytes(finalBytes, flush: true);
    }

    // 3. 尝试读取压缩后图片像素宽高（解码失败不影响落库）
    final (width, height) = await _tryReadDimensions(finalBytes);

    // 4. 写入 media_assets 表（upload_status = 'pending'）
    final nowMs = clock.nowUtcMs();
    final assetId = idGenerator.nextId();
    await db
        .into(db.mediaAssets)
        .insert(
          MediaAssetsCompanion.insert(
            id: assetId,
            accountBookId: Value(accountBookId),
            usageType: MediaUsageType.billAttachment.dbValue,
            sha256: hash,
            mimeType: mimeType,
            sizeBytes: finalBytes.length,
            width: Value(width),
            height: Value(height),
            localPath: Value(relativePath),
            uploadStatus: Value(MediaUploadStatus.pending.dbValue),
            createdAt: nowMs,
          ),
        );

    return (db.select(
      db.mediaAssets,
    )..where((t) => t.id.equals(assetId))).getSingle();
  }

  /// 按 `media_assets.localPath` 解析沙盒内的真实本地文件，拦截路径穿越并在缺失时返回 `null`。
  Future<File?> resolveLocalFile(String? relativePath) async {
    if (relativePath == null || relativePath.isEmpty) return null;
    if (p.isAbsolute(relativePath)) return null;
    final docDir = await _documentsDirProvider();
    final baseCanonical = p.canonicalize(docDir.path);
    final resolvedCanonical = p.canonicalize(
      p.join(baseCanonical, relativePath),
    );
    if (!p.isWithin(baseCanonical, resolvedCanonical)) {
      return null;
    }
    final file = File(resolvedCanonical);
    return await file.exists() ? file : null;
  }

  /// 零像素解码读取图片宽高（避免全图解压内存峰值），并在 `finally` 中释放原生缓冲区。
  Future<(int?, int?)> _tryReadDimensions(Uint8List bytes) async {
    ui.ImmutableBuffer? buffer;
    ui.ImageDescriptor? descriptor;
    try {
      buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
      descriptor = await ui.ImageDescriptor.encoded(buffer);
      return (descriptor.width, descriptor.height);
    } catch (_) {
      return (null, null);
    } finally {
      descriptor?.dispose();
      buffer?.dispose();
    }
  }
}
