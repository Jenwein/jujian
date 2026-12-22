/// 应用数据目录里的文件：附件的保存，以及全部数据的导出和备份导入。
library;

import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:jujian_core/jujian_core.dart';
import 'package:path/path.dart' as p;

import 'store.dart';
import 'workbench.dart';

/// 备份包里存放数据库内容的文件名。
const backupDataFile = 'jujian-backup.json';

/// 当前的备份格式版本。
const backupFormatVersion = 1;

const _mediaTypes = {
  '.jpg': 'image/jpeg',
  '.jpeg': 'image/jpeg',
  '.png': 'image/png',
  '.gif': 'image/gif',
  '.webp': 'image/webp',
  '.bmp': 'image/bmp',
  '.heic': 'image/heic',
  '.pdf': 'application/pdf',
  '.mp3': 'audio/mpeg',
  '.m4a': 'audio/mp4',
  '.wav': 'audio/wav',
  '.mp4': 'video/mp4',
  '.mov': 'video/quicktime',
  '.txt': 'text/plain',
};

/// 应用数据目录。
class DataDirectory {
  DataDirectory(this.root);

  final Directory root;

  File get database => File(p.join(root.path, 'jujian.db'));
  Directory get attachments => Directory(p.join(root.path, 'attachments'));
  Directory get logs => Directory(p.join(root.path, 'logs'));

  void ensure() {
    root.createSync(recursive: true);
    attachments.createSync(recursive: true);
    logs.createSync(recursive: true);
  }

  /// 附件记录里的相对路径对应的文件；文件还没有保存到本地时为空。
  File? fileOf(Attachment attachment) {
    final path = attachment.path;
    if (path == null) return null;
    return File(p.joinAll([root.path, ...path.split('/')]));
  }

  /// 把一段内容存进附件目录，返回要记在附件上的 `path`、`content_hash`
  /// 和 `media_type`。文件按内容哈希分目录存放，内容相同的只存一份。
  /// [extension] 带点，例如 `.jpg`。
  Map<String, Object?> storeBytes(List<int> bytes, String extension) {
    final hash = sha256.convert(bytes).toString();
    final ext = extension.toLowerCase();
    final relative = 'attachments/${hash.substring(0, 2)}/$hash$ext';
    final target = File(p.joinAll([root.path, ...relative.split('/')]));
    if (!target.existsSync()) {
      target.parent.createSync(recursive: true);
      target.writeAsBytesSync(bytes, flush: true);
    }
    return {
      'path': relative,
      'content_hash': hash,
      'media_type': _mediaTypes[ext],
    };
  }

  /// 把一段内容登记为 [ownerEntity] 名下的附件，例如粘贴的截图。
  Attachment addBytes(
    Workbench workbench,
    List<int> bytes, {
    required String name,
    required EntityType ownerEntity,
    required String ownerId,
    String actor = Actor.user,
  }) => workbench.addAttachment({
    'owner_entity': ownerEntity.code,
    'owner_id': ownerId,
    ...storeBytes(bytes, p.extension(name)),
    'original_name': name,
  }, actor: actor).$1;

  /// 把 [source] 复制进附件目录并登记为 [ownerEntity] 名下的附件。
  /// 文件按内容哈希分目录存放，内容相同的文件只存一份。
  Attachment addAttachment(
    Workbench workbench,
    File source, {
    required EntityType ownerEntity,
    required String ownerId,
    String actor = Actor.user,
  }) => addBytes(
    workbench,
    source.readAsBytesSync(),
    name: p.basename(source.path),
    ownerEntity: ownerEntity,
    ownerId: ownerId,
    actor: actor,
  );

  /// 把全部数据和附件导出成一个 zip 文件。
  void exportAll(Store store, File target) {
    final archive = Archive();
    final data = utf8.encode(
      jsonEncode({'jujian_backup': backupFormatVersion, ...store.dump()}),
    );
    archive.addFile(ArchiveFile.bytes(backupDataFile, data));
    if (attachments.existsSync()) {
      for (final f in attachments.listSync(recursive: true)) {
        if (f is! File) continue;
        final name = p
            .relative(f.path, from: root.path)
            .split(p.separator)
            .join('/');
        archive.addFile(ArchiveFile.bytes(name, f.readAsBytesSync()));
      }
    }
    target.parent.createSync(recursive: true);
    target.writeAsBytesSync(ZipEncoder().encodeBytes(archive), flush: true);
  }

  /// 用备份包替换当前的全部数据。备份不合法时不做任何改动。
  void importBackup(Store store, File backup) {
    final Archive archive;
    try {
      archive = ZipDecoder().decodeBytes(backup.readAsBytesSync());
    } on Object {
      throw StoreException(
        tr('这不是居见的备份文件', 'This is not a Jujian backup file'),
      );
    }
    final dataFile = archive.findFile(backupDataFile);
    if (dataFile == null) {
      throw StoreException(
        tr('这不是居见的备份文件', 'This is not a Jujian backup file'),
      );
    }
    final Object? data;
    try {
      data = jsonDecode(utf8.decode(dataFile.readBytes()!));
    } on Object {
      throw StoreException(
        tr('备份文件的内容无法读取', 'The backup file could not be read'),
      );
    }
    if (data is! Map || data['jujian_backup'] != backupFormatVersion) {
      throw StoreException(tr('不支持的备份格式', 'Unsupported backup format'));
    }
    store.restore(data.cast<String, Object?>());
    final base = p.canonicalize(root.path);
    for (final f in archive.files) {
      if (!f.isFile || !f.name.startsWith('attachments/')) continue;
      final target = File(p.joinAll([root.path, ...f.name.split('/')]));
      // 只写到附件目录里面，忽略带有上级路径的条目。
      if (!p.isWithin(base, p.canonicalize(target.path))) continue;
      target.parent.createSync(recursive: true);
      target.writeAsBytesSync(f.readBytes()!, flush: true);
    }
  }
}
