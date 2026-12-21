/// 把平台上的图片下载保存到本地。
///
/// 只下载房源草稿和来源记录里给出的图片网址；下载到的内容只当作图片
/// 保存和显示。
library;

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:jujian_core/jujian_core.dart';
import 'package:jujian_store/jujian_store.dart';

/// 单张图片的大小上限。
const imageSizeLimit = 15 * 1024 * 1024;

/// 至多跟随几次跳转。
const _redirectLimit = 3;

/// 按文件开头的特征判断是哪种图片，返回带点的扩展名；不是图片时返回空。
String? sniffImage(List<int> bytes) {
  bool starts(List<int> magic, [int offset = 0]) {
    if (bytes.length < offset + magic.length) return false;
    for (var i = 0; i < magic.length; i++) {
      if (bytes[offset + i] != magic[i]) return false;
    }
    return true;
  }

  if (starts(const [0xFF, 0xD8, 0xFF])) return '.jpg';
  if (starts(const [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])) {
    return '.png';
  }
  if (starts(const [0x47, 0x49, 0x46, 0x38])) return '.gif';
  if (starts(const [0x52, 0x49, 0x46, 0x46]) &&
      starts(const [0x57, 0x45, 0x42, 0x50], 8)) {
    return '.webp';
  }
  if (starts(const [0x42, 0x4D])) return '.bmp';
  return null;
}

/// 地址是不是公网地址。本机、内网、链路本地和组播地址都不是。
bool isPublicAddress(InternetAddress address) {
  if (address.isLoopback || address.isLinkLocal || address.isMulticast) {
    return false;
  }
  final b = address.rawAddress;
  if (address.type == InternetAddressType.IPv4) {
    if (b[0] == 0 || b[0] == 10 || b[0] == 127) return false;
    if (b[0] == 172 && b[1] >= 16 && b[1] <= 31) return false;
    if (b[0] == 192 && b[1] == 168) return false;
    if (b[0] == 169 && b[1] == 254) return false;
    if (b[0] == 100 && b[1] >= 64 && b[1] <= 127) return false;
    return b[0] < 224;
  }
  if (address.type == InternetAddressType.IPv6) {
    if (b.every((x) => x == 0)) return false;
    // 唯一本地地址 fc00::/7。
    if ((b[0] & 0xFE) == 0xFC) return false;
    // 映射成 IPv6 的 IPv4 地址按 IPv4 的规则看。
    final mapped =
        b.take(10).every((x) => x == 0) && b[10] == 0xFF && b[11] == 0xFF;
    if (mapped) {
      return isPublicAddress(
        InternetAddress.fromRawAddress(Uint8List.fromList(b.sublist(12))),
      );
    }
    return true;
  }
  return false;
}

/// 取回一个网址的内容；取不到、太大或不该访问时返回空。
typedef ImageFetch = Future<List<int>?> Function(Uri url);

Future<bool> _allowed(Uri url) async {
  if (url.scheme != 'http' && url.scheme != 'https') return false;
  if (url.host.isEmpty) return false;
  try {
    final addresses = await InternetAddress.lookup(url.host);
    return addresses.isNotEmpty && addresses.every(isPublicAddress);
  } on SocketException {
    return false;
  }
}

/// 用 HTTP 取回图片内容。
Future<List<int>?> fetchImageOverHttp(Uri url) async {
  final client = HttpClient()
    ..connectionTimeout = const Duration(seconds: 10)
    ..userAgent = 'jujian';
  try {
    var current = url;
    for (var hop = 0; hop <= _redirectLimit; hop++) {
      if (!await _allowed(current)) return null;
      final request = await client.getUrl(current)
        ..followRedirects = false
        ..headers.set(HttpHeaders.acceptHeader, 'image/*');
      final response = await request.close().timeout(
        const Duration(seconds: 20),
      );
      if (response.isRedirect) {
        final location = response.headers.value(HttpHeaders.locationHeader);
        await response.drain<void>();
        if (location == null) return null;
        current = current.resolve(location);
        continue;
      }
      if (response.statusCode != HttpStatus.ok ||
          response.contentLength > imageSizeLimit) {
        await response.drain<void>();
        return null;
      }
      final bytes = BytesBuilder(copy: false);
      await for (final chunk in response.timeout(const Duration(seconds: 20))) {
        bytes.add(chunk);
        if (bytes.length > imageSizeLimit) return null;
      }
      return bytes.takeBytes();
    }
    return null;
  } on Object {
    return null;
  } finally {
    client.close(force: true);
  }
}

/// 把房源里只有网址的图片保存到本地。
class ImageSaver {
  ImageSaver(this._workbench, this._data, {ImageFetch? fetch})
    : _fetch = fetch ?? fetchImageOverHttp;

  final Workbench _workbench;
  final DataDirectory _data;
  final ImageFetch _fetch;

  /// 正在保存图片的房源。
  final ValueNotifier<Set<String>> busy = ValueNotifier(const {});
  var _disposed = false;

  void _setBusy(String listingId, bool on) {
    if (_disposed) return;
    busy.value = on
        ? {...busy.value, listingId}
        : ({...busy.value}..remove(listingId));
  }

  /// 保存 [listingId] 名下还没有保存到本地的图片，返回这次保存了几张。
  /// 同一套房源同时只进行一轮。
  Future<int> saveMissing(String listingId) async {
    if (busy.value.contains(listingId)) return 0;
    final pending = [
      for (final a
          in _workbench.bundle(listingId)?.images ?? const <Attachment>[])
        if (!a.isSaved && a.sourceUrl != null) a,
    ];
    if (pending.isEmpty) return 0;
    _setBusy(listingId, true);
    final saved = <String, Map<String, Object?>>{};
    try {
      for (final a in pending) {
        final url = Uri.tryParse(a.sourceUrl!);
        if (url == null) continue;
        final bytes = await _fetch(url);
        if (bytes == null || bytes.length > imageSizeLimit) continue;
        final ext = sniffImage(bytes);
        if (ext == null) continue;
        try {
          saved[a.id] = _data.storeBytes(bytes, ext);
        } on FileSystemException {
          continue;
        }
      }
      if (saved.isNotEmpty && !_disposed) {
        try {
          _workbench.saveImageFiles(saved);
        } on StoreException {
          return 0;
        }
      }
      return saved.length;
    } finally {
      _setBusy(listingId, false);
    }
  }

  void dispose() {
    _disposed = true;
    busy.dispose();
  }
}
