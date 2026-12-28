/// 命令行工具 jujian-source 的各个命令。
library;

import 'dart:convert';
import 'dart:io';

import 'package:args/args.dart';
import 'package:jujian_source_runtime/jujian_source_runtime.dart';

import 'types.dart';

const _usage = '''
jujian-source：在居见应用之外运行和调试数据源脚本。

下面 <> 表示必填的参数，[] 表示可选的参数。

  jujian-source check <脚本文件>
      检查说明信息和登记的函数是否合格
  jujian-source capabilities <脚本文件> --city <城市代码>
      输出支持的搜索条件
  jujian-source search <脚本文件> --city <城市代码> [--keyword <关键词>]
        [--rent-min <元>] [--rent-max <元>] [--filter <条件>=<取值>]...
        [--sort <排序方式>] [--page <页码>]
      运行搜索并输出房源草稿和校验结果
  jujian-source detail <脚本文件> <房源链接或编号>
      读取一条房源的详情
  jujian-source resolve <脚本文件> <链接>
      测试链接解析
  jujian-source availability <脚本文件> <房源链接或编号>
      检查一条房源是否还在出租
  jujian-source types
      输出类型定义 jujian-source.d.ts 的内容

--filter 可以写多次；选项类的条件多个取值用逗号隔开，范围类的条件写成
“下限-上限”，其中一边可以不写。

示例：
  jujian-source check demo.js
  jujian-source search demo.js --city 310000 --rent-max 7000
  jujian-source search demo.js --city 310000 --filter bedrooms=1,2 --filter area=50-
  jujian-source resolve demo.js https://example.com/listing/1001

命令行工具不含内置浏览器，用到 jujian.browser 的数据源要在居见应用的调试面板里调试。
''';

class _Fail implements Exception {
  _Fail(this.message);
  final String message;
}

const _pretty = JsonEncoder.withIndent('  ');

/// 执行一次命令，返回退出码：0 成功，1 数据源有问题，64 用法不对。
///
/// [http] 在测试里用来换掉真实的网络。
Future<int> runCli(
  List<String> arguments, {
  required StringSink out,
  required StringSink err,
  HttpTransport? http,
}) async {
  if (arguments.isEmpty ||
      arguments.first == 'help' ||
      arguments.contains('--help') ||
      arguments.contains('-h')) {
    out.write(_usage);
    return arguments.isEmpty ? 64 : 0;
  }
  final command = arguments.first;
  final rest = arguments.sublist(1);
  final parser = ArgParser()
    ..addOption('city')
    ..addOption('keyword')
    ..addOption('rent-min')
    ..addOption('rent-max')
    ..addMultiOption('filter', splitCommas: false)
    ..addOption('sort', defaultsTo: 'default')
    ..addOption('page', defaultsTo: '1');
  try {
    if (command == 'types') {
      out.write(buildTypeDefinitions());
      return 0;
    }
    if (!const {
      'check',
      'capabilities',
      'search',
      'detail',
      'resolve',
      'availability',
    }.contains(command)) {
      throw _Fail('没有 $command 这个命令');
    }
    final ArgResults args;
    try {
      args = parser.parse(rest);
    } on FormatException catch (e) {
      throw _Fail(e.message);
    }
    if (args.rest.isEmpty) throw _Fail('缺少脚本文件');
    final file = File(args.rest.first);
    if (!file.existsSync()) throw _Fail('找不到脚本文件 ${file.path}');
    final String script;
    try {
      script = file.readAsStringSync();
    } on FileSystemException {
      throw _Fail('读不了脚本文件 ${file.path}，它要是 UTF-8 编码的文本');
    }
    return await _run(command, args, script, out, err, http);
  } on _Fail catch (e) {
    err.writeln(e.message);
    err.writeln('运行 jujian-source help 查看用法。');
    return 64;
  }
}

Future<int> _run(
  String command,
  ArgResults args,
  String script,
  StringSink out,
  StringSink err,
  HttpTransport? http,
) async {
  final parsed = parseSourceMeta(script);
  for (final w in parsed.warnings) {
    err.writeln('提醒：$w');
  }
  final meta = parsed.meta;
  if (meta == null) {
    err.writeln('说明信息不合格：');
    for (final e in parsed.errors) {
      err.writeln('  - $e');
    }
    return 1;
  }
  final records = <SourceCallRecord>[];
  final transport = http ?? IoHttpTransport();
  final session = SourceSession(
    meta: meta,
    script: script,
    http: transport,
    storage: MemorySourceStorage(),
    cookies: MemoryCookieStore(),
    onRecord: records.add,
  );
  String target() {
    if (args.rest.length < 2) throw _Fail('缺少房源链接或编号');
    return args.rest[1];
  }

  SourceRef ref() {
    final text = target();
    return text.startsWith('http://') || text.startsWith('https://')
        ? SourceRef(url: text)
        : SourceRef(itemId: text);
  }

  String city() {
    final code = args['city'] as String?;
    if (code == null) throw _Fail('缺少 --city <城市代码>');
    if (!meta.coversCity(code)) {
      err.writeln('提醒：说明信息的 @cities 里没有 $code');
    }
    return code;
  }

  try {
    switch (command) {
      case 'check':
        final functions = await session.functions();
        out.writeln('说明信息合格：${meta.name} ${meta.version}（${meta.id}）');
        out.writeln('会访问的域名：${meta.domains.join('、')}');
        out.writeln('覆盖的城市：${meta.allCities ? '不限' : meta.cities.join('、')}');
        out.writeln('实现的函数：${functions.join('、')}');
        final missing = const {
          'resolveUrl',
          'checkAvailability',
          'checkLogin',
        }.difference(functions);
        if (missing.isNotEmpty) {
          out.writeln('没有实现的可选函数：${missing.join('、')}');
        }
        if (meta.matches.isNotEmpty && !functions.contains('resolveUrl')) {
          err.writeln('提醒：写了 @match 但没有实现 resolveUrl，粘贴链接时解析不了');
        }
        if (meta.login != SourceLogin.none &&
            !functions.contains('checkLogin')) {
          err.writeln('提醒：@login 不是 none 但没有实现 checkLogin，居见显示不了登录状态');
        }
        if (meta.login != SourceLogin.none && !functions.contains('login')) {
          err.writeln('提醒：@login 不是 none 但没有实现 login，用户没有办法登录');
        }
      case 'capabilities':
        final c = await session.capabilities(city());
        out.writeln(_pretty.convert(c.toJson()));
      case 'search':
        final cityCode = city();
        final page = int.tryParse(args['page'] as String);
        if (page == null || page < 1) throw _Fail('--page 要写成从 1 开始的页码');
        final capabilities = await session.capabilities(cityCode);
        final query = buildSearchQuery(
          cityCode: cityCode,
          capabilities: capabilities,
          values: _filters(args, capabilities),
          sort: args['sort'] as String,
        );
        final result = await session.search(query, page);
        out.writeln(
          _pretty.convert({
            'query': query,
            'page': page,
            'hasMore': result.hasMore,
            if (result.total != null) 'total': result.total,
            'items': [for (final d in result.items) _draft(d)],
          }),
        );
      case 'detail':
        out.writeln(_pretty.convert(_draft(await session.detail(ref()))));
      case 'resolve':
        final url = target();
        if (!meta.matchesUrl(url)) {
          err.writeln('提醒：这条链接不符合说明信息里的任何一条 @match，居见不会把它交给这个数据源');
        }
        final d = await session.resolveUrl(url);
        out.writeln(
          d == null ? '脚本认不出这条链接（返回了 null）' : _pretty.convert(_draft(d)),
        );
      case 'availability':
        out.writeln(await session.checkAvailability(ref()));
    }
    _report(records, err);
    return 0;
  } on SourceException catch (e) {
    _report(records, err);
    err.writeln('失败：${e.code} ${e.message}');
    if (e.stack != null && e.stack!.trim().isNotEmpty) {
      err.writeln(e.stack!.trimRight());
    }
    return 1;
  } finally {
    session.close();
    if (http == null) transport.close();
  }
}

Map<String, Object?> _filters(
  ArgResults args,
  SourceCapabilities capabilities,
) {
  final values = <String, Object?>{};
  final keyword = args['keyword'] as String?;
  if (keyword != null) values['keyword'] = keyword;

  int? yuan(String name) {
    final text = args[name] as String?;
    if (text == null) return null;
    final n = num.tryParse(text);
    if (n == null || n < 0) throw _Fail('--$name 要写成以元为单位的数字');
    return (n * 100).round();
  }

  final min = yuan('rent-min'), max = yuan('rent-max');
  if (min != null || max != null) {
    values['rent'] = {'min': ?min, 'max': ?max};
  }
  for (final item in args['filter'] as List<String>) {
    final cut = item.indexOf('=');
    if (cut <= 0) throw _Fail('--filter 要写成 <条件>=<取值>，例如 bedrooms=1,2');
    final key = item.substring(0, cut), text = item.substring(cut + 1);
    final spec = capabilities.filters[key];
    if (spec is RangeFilter) {
      final m = RegExp(r'^(\d+(?:\.\d+)?)?-(\d+(?:\.\d+)?)?$').firstMatch(text);
      if (m == null) throw _Fail('范围类的条件 $key 要写成“下限-上限”，例如 50-90 或 50-');
      values[key] = {
        if (m.group(1) != null) 'min': num.parse(m.group(1)!),
        if (m.group(2) != null) 'max': num.parse(m.group(2)!),
      };
    } else if (spec is OptionFilter) {
      // 选项的取值可能是文字也可能是数字，按数据源给的选项来认。
      final known = _optionValues(spec.options);
      values[key] = [
        for (final part in text.split(','))
          if (part.trim().isNotEmpty)
            known.contains(part.trim())
                ? part.trim()
                : (int.tryParse(part.trim()) ?? part.trim()),
      ];
    } else {
      values[key] = text;
    }
  }
  return values;
}

Set<Object> _optionValues(List<FilterOption> options) => {
  for (final o in options) ...[o.value, ..._optionValues(o.children)],
};

Map<String, Object?> _draft(SourceDraft d) => {
  'ref': d.ref.toJson(),
  'draft': d.draft.toExchange(),
  if (d.publisher != null) 'publisher': d.publisher,
  if (d.dropped.isNotEmpty) 'dropped': d.dropped,
};

void _report(List<SourceCallRecord> records, StringSink err) {
  for (final r in records) {
    err.writeln('[${r.function}] ${r.duration.inMilliseconds} 毫秒');
    for (final log in r.logs) {
      err.writeln('  日志：$log');
    }
    for (final q in r.requests) {
      err.writeln(
        '  请求：${q.method} ${q.url} → '
        '${q.error ?? '${q.status ?? ''} ${q.bytes ?? 0} 字节'} '
        '${q.duration.inMilliseconds} 毫秒',
      );
    }
    for (final d in r.dropped) {
      err.writeln('  丢弃：$d');
    }
  }
}
