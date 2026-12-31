import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../data/database/app_database.dart';
import '../models/enums.dart';
import '../utils/app_clock.dart';
import '../utils/id_generator.dart';

/// 账本自定义封面本地选图、压缩与 `media_assets` 落盘服务（对齐 `docs/DESIGN.md` 第 4.7 节）。
///
/// 选图后自动限制最大边 800px 压缩落盘至沙盒 `media/covers/<sha256>.<ext>`，
/// 并写入 `media_assets(usage_type='book_cover', upload_status='pending')`，返回 `assetId`。
class BookCoverService {
  BookCoverService({
    required this.db,
    required this.idGenerator,
    required this.clock,
    ImagePicker? picker,
  }) : _picker = picker ?? ImagePicker();

  final AppDatabase db;
  final IdGenerator idGenerator;
  final AppClock clock;
  final ImagePicker _picker;

  /// 从相册或相机选取一张封面图片，压缩落盘并写入 `media_assets`，取消返回 `null`。
  Future<String?> pickAndSaveCover({required ImageSource source}) async {
    final picked = await _picker.pickImage(
      source: source,
      maxWidth: 1024,
      maxHeight: 1024,
      imageQuality: 85,
    );
    if (picked == null) return null;

    // 1. 读取并压缩图片（优先 WebP，平台不支持时优雅回退 JPEG/原字节）
    final rawBytes = await picked.readAsBytes();
    List<int> compressedBytes = rawBytes;
    var ext = 'jpg';
    var mimeType = 'image/jpeg';

    try {
      final webpBytes = await FlutterImageCompress.compressWithList(
        rawBytes,
        minWidth: 512,
        minHeight: 512,
        quality: 82,
        format: CompressFormat.webp,
      );
      if (webpBytes.isNotEmpty) {
        compressedBytes = webpBytes;
        ext = 'webp';
        mimeType = 'image/webp';
      }
    } catch (_) {
      // 模拟器或无原生编码器环境下回退原图字节，保证功能稳定可用
      final origExt = p
          .extension(picked.path)
          .replaceFirst('.', '')
          .toLowerCase();
      if (origExt == 'png') {
        ext = 'png';
        mimeType = 'image/png';
      }
    }

    // 2. 计算内容 SHA-256 并写入应用沙盒目录 media/covers/
    final hash = sha256.convert(compressedBytes).toString();
    final docDir = await getApplicationDocumentsDirectory();
    final relativePath = p.join('media', 'covers', '$hash.$ext');
    final targetFile = File(p.join(docDir.path, relativePath));
    await targetFile.parent.create(recursive: true);
    if (!await targetFile.exists()) {
      await targetFile.writeAsBytes(compressedBytes, flush: true);
    }

    // 3. 写入 media_assets 元数据（支持第二批云同步上传）
    final now = clock.nowUtcMs();
    final assetId = idGenerator.nextId();
    await db
        .into(db.mediaAssets)
        .insert(
          MediaAssetsCompanion.insert(
            id: assetId,
            usageType: MediaUsageType.bookCover.dbValue,
            mimeType: mimeType,
            sizeBytes: compressedBytes.length,
            sha256: hash,
            localPath: Value(relativePath),
            uploadStatus: Value(MediaUploadStatus.pending.dbValue),
            createdAt: now,
          ),
        );
    return assetId;
  }

  /// 按 `media_assets.id` 解析本地沙盒封面文件，拦截路径穿越并在缺失时返回 `null`。
  Future<File?> resolveCoverFile(String assetId) async {
    final row =
        await (db.select(db.mediaAssets)
              ..where((t) => t.id.equals(assetId) & t.deletedAt.isNull()))
            .getSingleOrNull();
    final relPath = row?.localPath;
    if (relPath == null || relPath.isEmpty || p.isAbsolute(relPath)) {
      return null;
    }

    final docDir = await getApplicationDocumentsDirectory();
    final baseCanonical = p.canonicalize(docDir.path);
    final resolvedCanonical = p.canonicalize(p.join(baseCanonical, relPath));
    if (!p.isWithin(baseCanonical, resolvedCanonical)) {
      return null;
    }
    final file = File(resolvedCanonical);
    return await file.exists() ? file : null;
  }
}
