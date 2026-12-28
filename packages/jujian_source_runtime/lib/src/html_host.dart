/// 解析工具：给脚本提供 CSS 选择器查询。节点留在宿主一侧，脚本只拿到编号。
library;

import 'package:html/dom.dart';
import 'package:html/parser.dart' as html;

import 'errors.dart';

/// 一次调用里最多解析的 HTML 总量，字符数。
const htmlParseLimit = 20 * 1024 * 1024;

/// 一次调用里最多保留的节点编号数。
const htmlNodeLimit = 200000;

/// 一次调用期间解析出的文档和查询到的节点。调用结束时整体丢弃。
class HtmlScope {
  final _nodes = <Node>[];
  var _parsed = 0;

  int _keep(Node node) {
    if (_nodes.length >= htmlNodeLimit) {
      throw SourceException(SourceErrorCode.scriptError, '查询到的网页节点太多');
    }
    _nodes.add(node);
    return _nodes.length - 1;
  }

  Node _node(Object? id) {
    if (id is! int || id < 0 || id >= _nodes.length) {
      throw SourceException(SourceErrorCode.scriptError, '网页节点已经失效');
    }
    return _nodes[id];
  }

  /// 解析一段 HTML，返回文档的编号。
  int parse(String text) {
    _parsed += text.length;
    if (_parsed > htmlParseLimit) {
      throw SourceException(SourceErrorCode.scriptError, '解析的网页内容太多');
    }
    return _keep(html.parse(text));
  }

  /// 在节点 [id] 里按 CSS 选择器查找。[all] 为真时返回全部匹配的编号，
  /// 否则返回第一个的编号，没有匹配时返回空。
  Object? query(Object? id, String selector, {required bool all}) {
    final node = _node(id);
    try {
      if (all) {
        final found = switch (node) {
          Document() => node.querySelectorAll(selector),
          Element() => node.querySelectorAll(selector),
          _ => const <Element>[],
        };
        return [for (final e in found) _keep(e)];
      }
      final found = switch (node) {
        Document() => node.querySelector(selector),
        Element() => node.querySelector(selector),
        _ => null,
      };
      return found == null ? null : _keep(found);
    } on SourceException {
      rethrow;
    } on Object catch (e) {
      throw SourceException(
        SourceErrorCode.scriptError,
        '选择器“$selector”的写法不对：$e',
      );
    }
  }

  /// 节点的文字内容，首尾空白去掉。
  String text(Object? id) => (_node(id).text ?? '').trim();

  /// 节点的属性；不是元素或没有这个属性时返回空。
  String? attr(Object? id, String name) {
    final node = _node(id);
    return node is Element ? node.attributes[name] : null;
  }

  /// 节点内部的 HTML。
  String innerHtml(Object? id) {
    final node = _node(id);
    return switch (node) {
      Element() => node.innerHtml,
      Document() => node.outerHtml,
      _ => node.text ?? '',
    };
  }

  /// 丢弃全部节点。
  void clear() {
    _nodes.clear();
    _parsed = 0;
  }
}
