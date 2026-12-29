import 'dart:async';
import 'dart:io';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:jujian_core/jujian_core.dart';
import 'package:jujian_store/jujian_store.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pasteboard/pasteboard.dart';
import 'package:path/path.dart' as p;
import 'package:url_launcher/url_launcher.dart';

import '../image_fetch.dart';
import '../services.dart';
import '../strings/common.dart';
import '../strings/images.dart';
import '../widgets/common.dart';

/// 读出剪贴板里的图片；没有图片时返回空。
final clipboardImageProvider = Provider<Future<Uint8List?> Function()>(
  (ref) => () async {
    final image = await Pasteboard.image;
    if (image != null) return image;
    // 复制的是图片文件时，取第一个。
    for (final path in await Pasteboard.files()) {
      final bytes = await File(path).readAsBytes();
      if (sniffImage(bytes) != null) return bytes;
    }
    return null;
  },
);

/// 把几个文件作为自己加的图片加到房源上，不是图片的跳过。
Future<void> addImageFiles(
  BuildContext context,
  WidgetRef ref,
  String listingId,
  List<String> paths,
) async {
  final services = ref.read(servicesProvider);
  var added = 0;
  var skipped = 0;
  for (final path in paths) {
    try {
      final file = File(path);
      if (await file.length() > imageSizeLimit) {
        skipped++;
        continue;
      }
      final bytes = await file.readAsBytes();
      final ext = sniffImage(bytes);
      if (ext == null) {
        skipped++;
        continue;
      }
      services.data.addBytes(
        services.workbench,
        bytes,
        name: '${p.basenameWithoutExtension(path)}$ext',
        ownerEntity: EntityType.listing,
        ownerId: listingId,
      );
      added++;
    } on FileSystemException {
      skipped++;
    } on StoreException catch (e) {
      if (context.mounted) showMessage(context, S.failed(e.message));
      return;
    }
  }
  if (added > 0) unawaited(services.images.hashMissing(listingId));
  if (!context.mounted) return;
  if (skipped > 0) {
    showMessage(context, SImages.notImages(skipped));
  } else if (added > 0) {
    showMessage(context, SImages.added(added));
  }
}

/// 把剪贴板里的图片加到房源上。
Future<void> pasteImage(
  BuildContext context,
  WidgetRef ref,
  String listingId,
) async {
  final services = ref.read(servicesProvider);
  Uint8List? bytes;
  try {
    bytes = await ref.read(clipboardImageProvider)();
  } on Object {
    bytes = null;
  }
  if (!context.mounted) return;
  final ext = bytes == null ? null : sniffImage(bytes);
  if (bytes == null || ext == null || bytes.length > imageSizeLimit) {
    showMessage(context, SImages.clipboardEmpty);
    return;
  }
  final data = bytes;
  final ok = runAction(
    context,
    () => services.data.addBytes(
      services.workbench,
      data,
      name: '${SImages.pastedName}$ext',
      ownerEntity: EntityType.listing,
      ownerId: listingId,
    ),
  );
  if (ok) unawaited(services.images.hashMissing(listingId));
  if (ok && context.mounted) showMessage(context, SImages.added(1));
}

/// 包住房源详情页：把图片拖进来或按 Ctrl+V 粘贴截图，都加到这套房源上。
class ImageDropArea extends ConsumerStatefulWidget {
  const ImageDropArea({
    super.key,
    required this.listingId,
    required this.child,
  });

  final String listingId;
  final Widget child;

  @override
  ConsumerState<ImageDropArea> createState() => _ImageDropAreaState();
}

class _ImageDropAreaState extends ConsumerState<ImageDropArea> {
  var _dragging = false;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    void paste() => pasteImage(context, ref, widget.listingId);
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyV, control: true): paste,
        const SingleActivator(LogicalKeyboardKey.keyV, meta: true): paste,
      },
      child: Focus(
        autofocus: true,
        child: DropTarget(
          onDragEntered: (_) => setState(() => _dragging = true),
          onDragExited: (_) => setState(() => _dragging = false),
          onDragDone: (details) {
            setState(() => _dragging = false);
            // 页面上盖着弹窗时不接收。
            if (ModalRoute.of(context)?.isCurrent == false) return;
            addImageFiles(context, ref, widget.listingId, [
              for (final f in details.files) f.path,
            ]);
          },
          child: Stack(
            children: [
              widget.child,
              if (_dragging)
                Positioned.fill(
                  child: IgnorePointer(
                    child: Container(
                      margin: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: scheme.primaryContainer.withValues(alpha: 0.85),
                        border: Border.all(color: scheme.primary, width: 2),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        SImages.dropHint,
                        style: TextStyle(
                          fontSize: 18,
                          color: scheme.onPrimaryContainer,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 一张图片的来历，例如“示例平台 上的图片”“自己加的 · 12-20 看房”。
String imageOrigin(ListingBundle bundle, Attachment a) {
  if (a.ownerEntity == EntityType.sourceRecord.code) {
    for (final s in bundle.sources) {
      if (s.id == a.ownerId && s.platform != null) {
        return SImages.fromPlatformNamed(s.platform!);
      }
    }
    return SImages.fromPlatform;
  }
  if (a.ownerEntity == EntityType.viewing.code) {
    for (final v in bundle.viewings) {
      if (v.id == a.ownerId) return SImages.fromViewing(_viewingDate(v));
    }
  }
  return SImages.fromOwn;
}

String _viewingDate(Viewing v) {
  final t = v.visitedAt ?? v.scheduledAt;
  return t == null ? SImages.viewingUndated : formatLocalDate(t);
}

/// 一张图片的时间：平台上的取来源记录的收集时间，自己加的取添加的时间。
DateTime imageTime(ListingBundle bundle, Attachment a) {
  if (a.ownerEntity == EntityType.sourceRecord.code) {
    for (final s in bundle.sources) {
      if (s.id == a.ownerId) return s.capturedAt;
    }
  }
  return a.createdAt;
}

/// 显示一张已保存的图片，铺满给定的大小。
class StoredImage extends ConsumerWidget {
  const StoredImage({
    super.key,
    required this.attachment,
    this.width,
    this.height,
    this.cacheWidth = 480,
    this.fit = BoxFit.cover,
  });

  final Attachment attachment;
  final double? width;
  final double? height;
  final int? cacheWidth;
  final BoxFit fit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final file = ref.read(servicesProvider).data.fileOf(attachment);
    final broken = Container(
      width: width,
      height: height,
      color: scheme.surfaceContainerHighest,
      alignment: Alignment.center,
      child: Icon(
        file == null ? Icons.cloud_off_outlined : Icons.broken_image_outlined,
        color: scheme.onSurfaceVariant,
      ),
    );
    if (file == null) return broken;
    return Image.file(
      file,
      width: width,
      height: height,
      fit: fit,
      cacheWidth: cacheWidth,
      gaplessPlayback: true,
      errorBuilder: (_, _, _) => broken,
    );
  }
}

/// 房源的封面缩略图；没有图片时什么都不显示。
class CoverThumb extends StatelessWidget {
  const CoverThumb({
    super.key,
    required this.bundle,
    required this.width,
    required this.height,
    this.radius = 6,
  });

  final ListingBundle bundle;
  final double width;
  final double height;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final cover = bundle.cover;
    if (cover == null) return const SizedBox.shrink();
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: StoredImage(attachment: cover, width: width, height: height),
    );
  }
}

/// 详情页的“图片”区块。
class ImagesSection extends ConsumerWidget {
  const ImagesSection({super.key, required this.bundle});

  final ListingBundle bundle;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final services = ref.read(servicesProvider);
    final listingId = bundle.listing.id;
    final images = bundle.images;
    final cover = bundle.cover;
    final platform = images
        .where((a) => a.ownerEntity == EntityType.sourceRecord.code)
        .length;
    final unsaved = images.any((a) => !a.isSaved);

    Future<void> retry() async {
      final n = await services.images.saveMissing(listingId);
      if (context.mounted) showMessage(context, SImages.retried(n));
    }

    return SectionCard(
      title: SImages.title,
      subtitle: images.isEmpty
          ? null
          : SImages.counts(platform, images.length - platform),
      actions: [
        TextButton.icon(
          icon: const Icon(Icons.content_paste, size: 16),
          label: Text(SImages.paste),
          onPressed: () => pasteImage(context, ref, listingId),
        ),
        TextButton.icon(
          icon: const Icon(Icons.add_photo_alternate_outlined, size: 16),
          label: Text(SImages.add),
          onPressed: () async {
            final files = await openFiles(
              acceptedTypeGroups: [
                XTypeGroup(
                  label: SImages.pickLabel,
                  extensions: ['jpg', 'jpeg', 'png', 'gif', 'webp', 'bmp'],
                ),
              ],
            );
            if (files.isEmpty || !context.mounted) return;
            await addImageFiles(context, ref, listingId, [
              for (final f in files) f.path,
            ]);
          },
        ),
      ],
      child: images.isEmpty
          ? Text(
              SImages.empty,
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    for (var i = 0; i < images.length; i++)
                      _Tile(
                        bundle: bundle,
                        attachment: images[i],
                        isCover: images[i].id == cover?.id,
                        onTap: () => showImageViewer(
                          context,
                          listingId: listingId,
                          initialId: images[i].id,
                        ),
                      ),
                  ],
                ),
                if (unsaved)
                  ValueListenableBuilder(
                    valueListenable: services.images.busy,
                    builder: (context, busy, _) => Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: busy.contains(listingId)
                          ? Text(
                              SImages.saving,
                              style: theme.textTheme.bodySmall,
                            )
                          : Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    SImages.someNotSaved,
                                    style: theme.textTheme.bodySmall,
                                  ),
                                ),
                                TextButton(
                                  onPressed: retry,
                                  child: Text(SImages.retry),
                                ),
                              ],
                            ),
                    ),
                  ),
              ],
            ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({
    required this.bundle,
    required this.attachment,
    required this.isCover,
    required this.onTap,
  });

  final ListingBundle bundle;
  final Attachment attachment;
  final bool isCover;
  final VoidCallback onTap;

  static const double _width = 148;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final a = attachment;
    Widget badge(String text, {Color? color, Color? onColor}) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(
        color: color ?? Colors.black.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        text,
        style: TextStyle(fontSize: 11, color: onColor ?? Colors.white),
      ),
    );

    return SizedBox(
      width: _width,
      child: TapArea(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: Stack(
                children: [
                  StoredImage(attachment: a, width: _width, height: 104),
                  Positioned(
                    left: 4,
                    top: 4,
                    right: 4,
                    child: Wrap(
                      spacing: 4,
                      runSpacing: 4,
                      children: [
                        if (isCover)
                          badge(
                            SImages.cover,
                            color: scheme.primary,
                            onColor: scheme.onPrimary,
                          ),
                        if (a.room != null) badge(a.room!.label),
                        if (!a.isSaved)
                          badge(
                            SImages.notSaved,
                            color: scheme.errorContainer,
                            onColor: scheme.onErrorContainer,
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 3),
            Text(
              '${imageOrigin(bundle, a)} · '
              '${formatLocalDate(imageTime(bundle, a))}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            if (a.caption != null)
              Text(
                a.caption!,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall,
              ),
          ],
        ),
      ),
    );
  }
}

/// 放大逐张查看房源的图片，并在旁边改说明、房间、封面和关联的看房记录。
Future<void> showImageViewer(
  BuildContext context, {
  required String listingId,
  required String initialId,
}) => showDialog<void>(
  context: context,
  builder: (_) => _Viewer(listingId: listingId, initialId: initialId),
);

class _Viewer extends ConsumerStatefulWidget {
  const _Viewer({required this.listingId, required this.initialId});

  final String listingId;
  final String initialId;

  @override
  ConsumerState<_Viewer> createState() => _ViewerState();
}

class _ViewerState extends ConsumerState<_Viewer> {
  late String _currentId = widget.initialId;

  @override
  Widget build(BuildContext context) {
    ref.watch(revisionProvider);
    final services = ref.read(servicesProvider);
    final wb = services.workbench;
    final bundle = wb.bundle(widget.listingId);
    final images = bundle?.images ?? const <Attachment>[];
    if (bundle == null || images.isEmpty) {
      // 最后一张被删掉后关掉窗口。
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) Navigator.of(context).maybePop();
      });
      return const SizedBox.shrink();
    }
    var index = images.indexWhere((a) => a.id == _currentId);
    if (index < 0) index = 0;
    final a = images[index];
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isCover = bundle.cover?.id == a.id;
    final own = a.ownerEntity != EntityType.sourceRecord.code;
    final file = services.data.fileOf(a);

    void go(int delta) =>
        setState(() => _currentId = images[(index + delta) % images.length].id);

    Widget row(String label, Widget child) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 2),
          child,
        ],
      ),
    );

    final side = SizedBox(
      width: 280,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            row(SImages.from, Text(imageOrigin(bundle, a))),
            row(SImages.time, Text(formatLocalTime(imageTime(bundle, a)))),
            if (!a.isSaved)
              row(
                SImages.notSaved,
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(SImages.notSavedHint),
                    TextButton(
                      onPressed: () async {
                        final n = await services.images.saveMissing(
                          widget.listingId,
                        );
                        if (context.mounted) {
                          showMessage(context, SImages.retried(n));
                        }
                      },
                      child: Text(SImages.retry),
                    ),
                  ],
                ),
              ),
            if (a.sourceUrl != null)
              row(
                SImages.sourceUrl,
                SelectableText(
                  a.sourceUrl!,
                  style: theme.textTheme.bodySmall,
                  maxLines: 3,
                ),
              ),
            row(
              SImages.room,
              DropdownButton<String?>(
                isDense: true,
                value: a.room?.code,
                items: [
                  DropdownMenuItem(child: Text(SImages.roomNone)),
                  for (final r in ImageRoom.values)
                    DropdownMenuItem(value: r.code, child: Text(r.label)),
                ],
                onChanged: (code) => runAction(
                  context,
                  () => wb.updateImage(a.id, {'room': code}),
                ),
              ),
            ),
            row(
              SImages.caption,
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (a.caption != null) SelectableText(a.caption!),
                  TextButton(
                    onPressed: () async {
                      final text = await promptText(
                        context,
                        title: SImages.caption,
                        initial: a.caption ?? '',
                        maxLines: 3,
                        allowEmpty: true,
                      );
                      if (text == null || !context.mounted) return;
                      runAction(
                        context,
                        () => wb.updateImage(a.id, {'caption': text}),
                      );
                    },
                    child: Text(SImages.captionEdit),
                  ),
                ],
              ),
            ),
            if (own && bundle.viewings.isNotEmpty)
              row(
                SImages.viewing,
                DropdownButton<String?>(
                  isDense: true,
                  value: a.ownerEntity == EntityType.viewing.code
                      ? a.ownerId
                      : null,
                  items: [
                    DropdownMenuItem(child: Text(SImages.viewingNone)),
                    for (final v in bundle.viewings)
                      DropdownMenuItem(
                        value: v.id,
                        child: Text(_viewingDate(v)),
                      ),
                  ],
                  onChanged: (id) =>
                      runAction(context, () => wb.setImageViewing(a.id, id)),
                ),
              ),
            const Divider(),
            if (a.isSaved)
              TextButton.icon(
                icon: Icon(isCover ? Icons.star : Icons.star_border, size: 18),
                label: Text(
                  a.isCover
                      ? SImages.unsetCover
                      : (isCover ? SImages.cover : SImages.setCover),
                ),
                onPressed: !a.isCover && isCover && images.length == 1
                    ? null
                    : () => runAction(
                        context,
                        () => wb.setCover(a.id, cover: !a.isCover),
                      ),
              ),
            if (file != null)
              TextButton.icon(
                icon: const Icon(Icons.open_in_new, size: 18),
                label: Text(SImages.openFile),
                onPressed: () => launchUrl(Uri.file(file.path)),
              ),
            TextButton.icon(
              icon: const Icon(Icons.delete_outline, size: 18),
              label: Text(S.delete),
              onPressed: () async {
                if (await confirmDialog(
                      context,
                      title: S.delete,
                      message: S.deleteConfirm(SImages.imageWord),
                      confirmLabel: S.delete,
                    ) &&
                    context.mounted) {
                  final next = images.length > 1
                      ? images[(index + 1) % images.length].id
                      : a.id;
                  if (runAction(context, () => wb.deleteAttachment(a.id))) {
                    setState(() => _currentId = next);
                  }
                }
              },
            ),
          ],
        ),
      ),
    );

    return Dialog(
      insetPadding: const EdgeInsets.all(32),
      clipBehavior: Clip.antiAlias,
      child: CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.arrowLeft): () => go(-1),
          const SingleActivator(LogicalKeyboardKey.arrowRight): () => go(1),
        },
        child: Focus(
          autofocus: true,
          child: SizedBox(
            width: 1200,
            height: 800,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${bundle.listing.title} · '
                          '${SImages.position(index + 1, images.length)}',
                          style: theme.textTheme.titleMedium,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      IconButton(
                        tooltip: SImages.previous,
                        icon: const Icon(Icons.chevron_left),
                        onPressed: images.length > 1 ? () => go(-1) : null,
                      ),
                      IconButton(
                        tooltip: SImages.next,
                        icon: const Icon(Icons.chevron_right),
                        onPressed: images.length > 1 ? () => go(1) : null,
                      ),
                      IconButton(
                        tooltip: S.close,
                        icon: const Icon(Icons.close),
                        onPressed: () => Navigator.pop(context),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                Expanded(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: ColoredBox(
                          color: Colors.black,
                          child: a.isSaved
                              ? InteractiveViewer(
                                  maxScale: 6,
                                  child: Center(
                                    child: StoredImage(
                                      key: ValueKey(a.id),
                                      attachment: a,
                                      cacheWidth: null,
                                      fit: BoxFit.contain,
                                    ),
                                  ),
                                )
                              : Center(
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.cloud_off_outlined,
                                        color: Colors.white70,
                                        size: 40,
                                      ),
                                      SizedBox(height: 8),
                                      Text(
                                        SImages.notSaved,
                                        style: TextStyle(color: Colors.white70),
                                      ),
                                    ],
                                  ),
                                ),
                        ),
                      ),
                      const VerticalDivider(width: 1),
                      side,
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
