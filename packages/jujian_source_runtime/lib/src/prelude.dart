/// 注入脚本环境的开头代码：用宿主函数搭出 `jujian` 对象。
library;

import 'dart:convert';

/// 生成开头代码。[meta] 是 `jujian.source` 的内容。
///
/// 执行前，宿主要先登记 `__jj_sync(name, args)` 和 `__jj_async(name, args)`
/// 两个函数；它们的返回值是 `{v: 结果}` 或 `{e: [代码, 说明]}`。
String buildPrelude(Map<String, Object?> meta) =>
    _prelude.replaceFirst('__JJ_META__', jsonEncode(meta));

const _prelude = r'''
(() => {
  'use strict';
  const hostSync = globalThis.__jj_sync;
  const hostAsync = globalThis.__jj_async;
  delete globalThis.__jj_sync;
  delete globalThis.__jj_async;

  class JujianError extends Error {
    constructor(code, message) {
      super(message === undefined ? String(code) : String(message));
      this.name = 'JujianError';
      this.code = String(code);
    }
  }

  const unwrap = (r) => {
    if (r && r.e) throw new JujianError(r.e[0], r.e[1]);
    return r ? r.v : undefined;
  };
  const sync = (name, ...args) => unwrap(hostSync(name, args));
  const async_ = async (name, ...args) => unwrap(await hostAsync(name, args));
  const isBytes = (v) => v instanceof Uint8Array || v instanceof ArrayBuffer;
  const data = (v) => (isBytes(v) ? v : String(v));
  const plain = (o) => {
    const out = {};
    if (o && typeof o === 'object') {
      for (const k of Object.keys(o)) {
        if (o[k] !== undefined && o[k] !== null) out[k] = String(o[k]);
      }
    }
    return out;
  };

  const node = (id) => (id === null || id === undefined ? null : Object.freeze({
    select: (selector) => node(sync('htmlQuery', id, String(selector), false)),
    selectAll: (selector) => sync('htmlQuery', id, String(selector), true).map(node),
    text: () => sync('htmlRead', id, 'text'),
    html: () => sync('htmlRead', id, 'html'),
    attr: (name) => {
      const v = sync('htmlRead', id, 'attr', String(name));
      return v === undefined ? null : v;
    },
  }));

  const show = (v) => {
    if (typeof v === 'string') return v;
    if (v instanceof Error) return v.name + ': ' + v.message;
    try {
      const s = JSON.stringify(v);
      return s === undefined ? String(v) : s;
    } catch (_) {
      return String(v);
    }
  };

  const request = async (options) => {
    const o = options && typeof options === 'object' ? options : { url: options };
    const type = o.responseType === undefined ? 'text' : String(o.responseType);
    if (type !== 'text' && type !== 'json' && type !== 'bytes') {
      throw new JujianError('UNSUPPORTED', 'responseType 只能是 text、json 或 bytes');
    }
    const call = { url: String(o.url), method: String(o.method || 'GET'), headers: plain(o.headers), bytes: type === 'bytes' };
    if (o.body !== undefined && o.body !== null) call.body = data(o.body);
    if (o.timeout !== undefined) call.timeout = Number(o.timeout);
    const r = await async_('http', call);
    const res = { status: r.status, headers: r.headers, url: r.url };
    if (type === 'bytes') {
      res.data = r.bytes;
    } else if (type === 'json') {
      try {
        res.data = JSON.parse(r.text);
      } catch (_) {
        throw new JujianError('PARSE_ERROR', '响应不是合格的 JSON');
      }
    } else {
      res.data = r.text;
    }
    return res;
  };

  const browserCall = (name) => (options) => {
    const o = {};
    if (options && typeof options === 'object') {
      for (const k of Object.keys(options)) {
        const v = options[k];
        if (v === undefined || v === null) continue;
        o[k] = k === 'headers' || k === 'successWhen' ? plain(v) : (typeof v === 'number' ? v : String(v));
      }
    }
    return async_(name, o);
  };

  const state = { impl: null };
  const names = ['capabilities', 'search', 'detail', 'resolveUrl', 'checkAvailability', 'checkLogin', 'login'];

  const jujian = {
    register(impl) {
      if (state.impl) throw new JujianError('UNSUPPORTED', 'jujian.register 只能调用一次');
      if (!impl || typeof impl !== 'object') {
        throw new JujianError('UNSUPPORTED', 'jujian.register 要传一个包含各函数的对象');
      }
      state.impl = impl;
    },
    Error: JujianError,
    http: Object.freeze({ request }),
    html: Object.freeze({ parse: (text) => node(sync('htmlParse', String(text))) }),
    browser: Object.freeze({
      login: browserCall('browserLogin'),
      fetchPage: browserCall('browserFetchPage'),
      pageRequest: browserCall('browserPageRequest'),
    }),
    storage: Object.freeze({
      get: (key) => {
        const v = sync('storageGet', String(key));
        return v === undefined || v === null ? null : JSON.parse(v);
      },
      set: (key, value) => {
        const text = JSON.stringify(value);
        if (text === undefined) throw new JujianError('UNSUPPORTED', '这个值不能保存');
        sync('storageSet', String(key), text);
      },
      remove: (key) => { sync('storageRemove', String(key)); },
    }),
    log: (...args) => { sync('log', args.map(show).join(' ')); },
    sleep: (ms) => async_('sleep', Number(ms) || 0),
    util: Object.freeze({
      base64: Object.freeze({
        encode: (v) => sync('base64Encode', data(v)),
        decode: (v) => sync('base64Decode', String(v)),
        decodeBytes: (v) => sync('base64DecodeBytes', String(v)),
      }),
      md5: (v) => sync('md5', data(v)),
      sha1: (v) => sync('sha1', data(v)),
      sha256: (v) => sync('sha256', data(v)),
      hmac: (algorithm, key, v) => sync('hmac', String(algorithm), data(key), data(v)),
      urlEncode: (v) => sync('urlEncode', v && typeof v === 'object' ? plain(v) : String(v)),
      parseDate: (v) => {
        const r = sync('parseDate', typeof v === 'number' ? v : String(v));
        return r === undefined ? null : r;
      },
    }),
    source: Object.freeze(__JJ_META__),
  };
  Object.defineProperty(globalThis, 'jujian', { value: Object.freeze(jujian), enumerable: true });

  const failure = (e) => {
    if (e instanceof JujianError) {
      return { ok: false, code: e.code, message: e.message, stack: e.stack || '' };
    }
    if (e instanceof Error) {
      const text = e.name === 'Error' ? e.message : e.name + ': ' + e.message;
      return { ok: false, code: 'SCRIPT_ERROR', message: text, stack: e.stack || '' };
    }
    return { ok: false, code: 'SCRIPT_ERROR', message: show(e), stack: '' };
  };

  Object.defineProperty(globalThis, '__jj_invoke', {
    value: async (name, argsJson) => {
      try {
        const impl = state.impl;
        if (!impl) {
          return JSON.stringify({ ok: false, code: 'SCRIPT_ERROR', message: '脚本没有调用 jujian.register', stack: '' });
        }
        if (typeof impl[name] !== 'function') {
          return JSON.stringify({ ok: false, code: 'UNSUPPORTED', message: '这个数据源没有实现 ' + name, stack: '' });
        }
        const value = await impl[name](...JSON.parse(argsJson));
        return JSON.stringify({ ok: true, value: value === undefined ? null : value });
      } catch (e) {
        return JSON.stringify(failure(e));
      }
    },
  });
  Object.defineProperty(globalThis, '__jj_functions', {
    value: () => JSON.stringify(state.impl ? names.filter((n) => typeof state.impl[n] === 'function') : null),
  });
})();
''';
