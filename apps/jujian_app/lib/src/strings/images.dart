/// 房源图片的界面文字。
abstract final class SImages {
  static const title = '图片';
  static String counts(int platform, int own) => [
    if (platform > 0) '平台上的 $platform 张',
    if (own > 0) '自己加的 $own 张',
  ].join(' · ');
  static const empty = '还没有图片。可以选择文件、把图片拖进窗口，或者复制截图后粘贴（Ctrl+V）。';
  static const add = '添加图片';
  static const paste = '粘贴截图';
  static const pickLabel = '图片';
  static const dropHint = '松开鼠标，把图片加到这套房源';
  static String added(int n) => '添加了 $n 张图片';
  static String notImages(int n) => '有 $n 个文件不是图片，没有添加';
  static const clipboardEmpty = '剪贴板里没有图片';
  static const pastedName = '粘贴的截图';

  static const cover = '封面';
  static const setCover = '设为封面';
  static const unsetCover = '取消封面';
  static const notSaved = '未保存到本地';
  static const notSavedHint = '平台上的这张图片没能下载保存，只留下了网址。';
  static const someNotSaved = '平台上有图片没能下载保存，只留下了网址。';
  static const retry = '重新下载';
  static const saving = '正在保存平台上的图片…';
  static String retried(int n) => n > 0 ? '保存了 $n 张图片' : '还是没能保存，网址可能已经失效';
  static const sourceUrl = '原始网址';

  static const fromPlatform = '平台上的图片';
  static String fromPlatformNamed(String platform) => '$platform 上的图片';
  static const fromOwn = '自己加的';
  static String fromViewing(String when) => '自己加的 · $when看房';
  static const viewingUndated = '未定时间的';

  static const from = '来历';
  static const time = '时间';
  static const room = '房间';
  static const roomNone = '没有标注';
  static const caption = '说明';
  static const captionEdit = '写说明';
  static const viewing = '关联看房';
  static const viewingNone = '不关联';
  static const imageWord = '这张图片';
  static const previous = '上一张';
  static const next = '下一张';
  static const openFile = '用系统的看图软件打开';
  static String position(int index, int total) => '$index / $total';
  static const loadFailed = '图片无法显示';

  static const compareRow = '封面图';
}
