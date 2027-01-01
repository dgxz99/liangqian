# media-object-storage Specification

## Purpose

定义两钱后端统一媒体对象存储抽象、本地安全落盘、基于内容哈希的秒传去重（保留客户端 UUIDv7 `assetId`）以及按账号与账本成员权限的流式鉴权下载行为规范。

## ADDED Requirements

### Requirement: 统一对象存储抽象与安全本地落盘
The backend service SHALL isolate binary media persistence behind an object storage abstraction (`put`, `get`, `delete`, `exists`) where `media_assets` stores only logical `storage_key` values. The default local filesystem implementation MUST block path traversal and write files atomically under the configured root directory.

#### Scenario: 拒绝非法路径穿越存储键
- **WHEN** 存储层收到包含 `..`、绝对路径前缀或越出配置根目录的 `storage_key` 读写请求
- **THEN** 存储层立即拒绝操作并抛出安全异常，不触及配置目录外的任何路径

### Requirement: 基于 SHA-256 的秒传复用与媒体上传校验
The backend service SHALL expose `POST /api/v1/media/instant-uploads` and `POST /api/v1/media` accepting client-generated UUIDv7 `assetId`, `usageType`, optional `accountBookId`, `sha256`, and dimensions. Book-scoped uploads MUST verify active membership; binary uploads MUST validate image MIME allowlist (`image/webp`, `image/jpeg`, `image/png`), size limits, and recomputed `sha256`, reusing existing physical objects while preserving `assetId`.

#### Scenario: 相同内容图片跨设备秒传复用物理文件并保留客户端 assetId
- **WHEN** 服务端已存在相同 `sha256` 的物理图片，客户端携带新生成的 `assetId` 与该 `sha256` 调用 `POST /api/v1/media/instant-uploads`
- **THEN** 服务端无需重传二进制流，直接复用已有 `storage_key` 并以客户端 `assetId` 写入 `media_assets` 返回就绪元数据

#### Scenario: 非法文件类型或篡改哈希上传被拒绝
- **WHEN** 客户端上传非允许 MIME 类型、超过大小限制、或文件内容实测 SHA-256 与声明不符的上传请求
- **THEN** 服务端拒绝持久化该文件与数据库记录，并返回明确的校验错误

### Requirement: 按成员权限流式鉴权下载与 HTTP 缓存协商
The backend service SHALL expose authenticated `GET /api/v1/media/{assetId}` enforcing access control: `book_cover` and `bill_attachment` assets MUST only be readable by `active` members of `account_book_id`, while `avatar` assets MUST be readable by the owner or users sharing a book with the owner. Responses MUST stream bytes with `Content-Type`, `Content-Length`, and `ETag` (`If-None-Match` -> `304`).

#### Scenario: 非账本成员下载账单图片被拒绝
- **WHEN** 未加入目标账本或已被移出的已登录用户请求 `GET /api/v1/media/{assetId}` 访问账单图片或账本封面
- **THEN** 服务端返回 HTTP `403` 禁止访问，不泄露文件内容或存储路径

#### Scenario: 合法成员带 ETag 重复请求命中 304
- **WHEN** 账本有效成员携带匹配的 `If-None-Match` 请求头访问 `GET /api/v1/media/{assetId}`
- **THEN** 服务端返回 HTTP `304 Not Modified` 且不重复传输图片二进制体
