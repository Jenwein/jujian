import 'package:jujian_core/jujian_core.dart';

/// 房源图片的界面文字。
abstract final class SImages {
  static String get title => tr('图片', 'Images');
  static String counts(int platform, int own) => [
    if (platform > 0) tr('平台上的 $platform 张', '$platform from platforms'),
    if (own > 0) tr('自己加的 $own 张', '$own of my own'),
  ].join(' · ');
  static String get empty => tr(
    '还没有图片。可以选择文件、把图片拖进窗口，或者复制截图后粘贴（Ctrl+V）。',
    'No images yet. Choose files, drag images into the window, or copy a screenshot and paste it (Ctrl+V).',
  );
  static String get add => tr('添加图片', 'Add images');
  static String get paste => tr('粘贴截图', 'Paste screenshot');
  static String get pickLabel => tr('图片', 'Images');
  static String get dropHint =>
      tr('松开鼠标，把图片加到这套房源', 'Drop to add the images to this listing');
  static String added(int n) => tr('添加了 $n 张图片', 'Added $n images');
  static String notImages(int n) =>
      tr('有 $n 个文件不是图片，没有添加', '$n files are not images and were not added');
  static String get clipboardEmpty =>
      tr('剪贴板里没有图片', 'There is no image on the clipboard');
  static String get pastedName => tr('粘贴的截图', 'Pasted screenshot');

  static String get cover => tr('封面', 'Cover');
  static String get setCover => tr('设为封面', 'Set as cover');
  static String get unsetCover => tr('取消封面', 'Remove as cover');
  static String get notSaved => tr('未保存到本地', 'Not saved locally');
  static String get notSavedHint => tr(
    '平台上的这张图片没能下载保存，只留下了网址。',
    'This platform image could not be downloaded; only its link was kept.',
  );
  static String get someNotSaved => tr(
    '平台上有图片没能下载保存，只留下了网址。',
    'Some platform images could not be downloaded; only their links were kept.',
  );
  static String get retry => tr('重新下载', 'Download again');
  static String get saving => tr('正在保存平台上的图片…', 'Saving platform images…');
  static String retried(int n) => n > 0
      ? tr('保存了 $n 张图片', 'Saved $n images')
      : tr(
          '还是没能保存，网址可能已经失效',
          'Still could not be saved; the link may no longer work',
        );
  static String get sourceUrl => tr('原始网址', 'Original link');

  static String get fromPlatform => tr('平台上的图片', 'From a platform');
  static String fromPlatformNamed(String platform) =>
      tr('$platform 上的图片', 'From $platform');
  static String get fromOwn => tr('自己加的', 'My own');
  static String fromViewing(String when) =>
      tr('自己加的 · $when看房', 'My own · viewing $when');
  static String get viewingUndated => tr('未定时间的', 'without a date');

  static String get from => tr('来历', 'Origin');
  static String get time => tr('时间', 'Time');
  static String get room => tr('房间', 'Room');
  static String get roomNone => tr('没有标注', 'Not labelled');
  static String get caption => tr('说明', 'Caption');
  static String get captionEdit => tr('写说明', 'Write a caption');
  static String get viewing => tr('关联看房', 'Linked viewing');
  static String get viewingNone => tr('不关联', 'Not linked');
  static String get imageWord => tr('这张图片', 'this image');
  static String get previous => tr('上一张', 'Previous');
  static String get next => tr('下一张', 'Next');
  static String get openFile => tr('用系统的看图软件打开', 'Open in the system viewer');
  static String position(int index, int total) => '$index / $total';
  static String get loadFailed => tr('图片无法显示', 'The image cannot be shown');

  static String get compareRow => tr('封面图', 'Cover');
}
