/// 生成数据源的类型定义 `jujian-source.d.ts`。房源字段取自核心包的字段目录。
library;

import 'package:jujian_core/jujian_core.dart';
import 'package:jujian_source_runtime/jujian_source_runtime.dart';

String _union(Iterable<String> codes) => codes.map((c) => '"$c"').join(' | ');

String _type(FieldSpec spec) => switch (spec.kind) {
  FieldKind.text || FieldKind.longText => 'string',
  FieldKind.integer || FieldKind.money || FieldKind.decimal => 'number',
  FieldKind.yesNo => 'boolean',
  FieldKind.date => 'string',
  FieldKind.coded => _union(spec.values!.map((v) => v.code)),
  FieldKind.codedSet => 'Array<${_union(spec.values!.map((v) => v.code))}>',
  FieldKind.tags => 'string[]',
  FieldKind.otherItems => 'OtherFeeItem[]',
};

String _note(FieldSpec spec) {
  final parts = [
    spec.zhLabel,
    if (spec.zhUnit != null) '单位：${spec.zhUnit}',
    if (spec.kind == FieldKind.money) '单位：分',
    if (spec.kind == FieldKind.date) '写成 2026-12-18',
    if (spec.values != null)
      spec.values!.map((v) => '${v.code} ${v.zhLabel}').join('，'),
  ];
  return parts.join('。');
}

String _fields(EntityType owner) => [
  for (final spec in listingFields)
    if (spec.owner == owner)
      '  /** ${_note(spec)} */\n  ${spec.key}?: ${_type(spec)};',
].join('\n');

/// `jujian-source.d.ts` 的全部内容。
String buildTypeDefinitions() => withLanguage(
  AppLanguage.zh,
  () =>
      '''
// 居见数据源的类型定义。协议版本 $sourceProtocolVersion。
// 本文件由 `jujian-source types` 生成，不要手工修改。
//
// 在数据源脚本的第一行写上
//   /// <reference path="jujian-source.d.ts" />
// 编辑器就能给出补全和检查。

/** 平台上一条房源的指代，itemId 和 url 至少有一个。 */
interface SourceRef {
  itemId?: string;
  url?: string;
}

/** 其他费用里的一项。 */
interface OtherFeeItem {
  name: string;
  /** 单位：分 */
  amount: number;
  cycle: ${_union(FeeCycle.values.map((v) => v.code))};
}

/** 租赁条款。 */
interface LeaseDraft {
${_fields(EntityType.lease)}
}

/** 小区。name 必填。 */
interface CommunityDraft {
  name: string;
  /** 城市的行政区划代码 */
  city_code?: string;
  /** 区县的行政区划代码 */
  district_code?: string;
  district_name?: string;
  business_area?: string;
  address?: string;
  lng?: number;
  lat?: number;
  build_year?: number;
  property_company?: string;
  heating?: ${_union(Heating.values.map((v) => v.code))};
}

/** 发布者。name 必填。 */
interface PublisherDraft {
  name: string;
  role?: ${_union(ContactRole.values.map((v) => v.code))};
  company?: string;
  phone?: string;
  wechat?: string;
  platform_account?: string;
}

/**
 * 房源草稿：数据源返回给居见的一条房源。
 * 平台没有给出的字段一律省略，不猜测、不补默认值。
 */
interface ListingDraft {
  ref: SourceRef;
${_fields(EntityType.listing)}
  lng?: number;
  lat?: number;
  community?: CommunityDraft | string;
  lease?: LeaseDraft;
  publisher?: PublisherDraft;
  /** 平台上图片的网址 */
  images?: string[];
  /** 平台上的发布时间，ISO 8601 */
  published_at?: string;
  /** 平台上的描述原文 */
  raw_text?: string;
  /** 平台返回的原始数据 */
  raw?: unknown;
}

type FilterOption<T> = T | { value: T; label?: string; children?: FilterOption<T>[] };
interface OptionFilter<T = string> { options: FilterOption<T>[] }
interface RangeFilter { min?: boolean; max?: boolean }

/** capabilities 的返回值。取值为 false 或省略表示不支持。 */
interface SourceCapabilities {
  filters: {
    keyword?: boolean;
    district?: OptionFilter | false;
    business_area?: OptionFilter | false;
    subway?: OptionFilter | false;
    rent?: RangeFilter | boolean;
    rental_type?: OptionFilter<${_union(RentalType.values.map((v) => v.code))}> | false;
    bedrooms?: OptionFilter<number> | false;
    area?: RangeFilter | boolean;
    orientation?: OptionFilter<${_union(Orientation.values.map((v) => v.code))}> | false;
    landlord_type?: OptionFilter<${_union(LandlordType.values.map((v) => v.code))}> | false;
  };
  sorts?: SortOrder[];
  pageSize?: number;
}

type SortOrder = ${_union(standardSorts)};

/** search 收到的搜索条件。只包含用户填了的条件。 */
interface SearchQuery {
  /** 城市的行政区划代码 */
  city: string;
  sort: SortOrder;
  keyword?: string;
  district?: string[];
  business_area?: string[];
  subway?: string[];
  /** 月租范围，单位：分 */
  rent?: { min?: number; max?: number };
  rental_type?: string[];
  bedrooms?: number[];
  /** 面积范围，单位：平方米 */
  area?: { min?: number; max?: number };
  orientation?: string[];
  landlord_type?: string[];
}

interface SearchResult {
  items: ListingDraft[];
  hasMore: boolean;
  total?: number;
}

/** 数据源要实现的函数。capabilities、search、detail 必须实现。 */
interface SourceImplementation {
  capabilities(city: string): Promise<SourceCapabilities> | SourceCapabilities;
  search(query: SearchQuery, page: number): Promise<SearchResult> | SearchResult;
  detail(ref: SourceRef): Promise<ListingDraft> | ListingDraft;
  resolveUrl?(url: string): Promise<ListingDraft | null> | ListingDraft | null;
  checkAvailability?(ref: SourceRef): Promise<AvailabilityResult> | AvailabilityResult;
  checkLogin?(): Promise<LoginResult> | LoginResult;
  /** 打开登录窗口让用户登录，返回是否登录成功。 */
  login?(): Promise<boolean> | boolean;
}

interface AvailabilityResult { state: "available" | "gone" | "unknown" }
interface LoginResult { loggedIn: boolean; account?: string }

type SourceErrorCode = ${_union(SourceErrorCode.fromScript)};

interface HttpRequest {
  url: string;
  method?: "GET" | "POST" | "PUT" | "PATCH" | "DELETE" | "HEAD";
  headers?: Record<string, string>;
  body?: string | Uint8Array;
  /** 默认 "text" */
  responseType?: "text" | "json" | "bytes";
  /** 毫秒，默认 15000，最大 60000 */
  timeout?: number;
}

interface HttpResponse<T = any> {
  status: number;
  /** 响应头，名称小写 */
  headers: Record<string, string>;
  data: T;
  /** 跟随跳转之后最终的网址 */
  url: string;
}

/** 网页里的文档或元素。只在当次调用里有效。 */
interface HtmlNode {
  /** 第一个匹配的元素，没有时为 null */
  select(selector: string): HtmlNode | null;
  selectAll(selector: string): HtmlNode[];
  /** 文字内容，首尾空白去掉 */
  text(): string;
  /** 属性的值，没有时为 null */
  attr(name: string): string | null;
  /** 内部的 HTML */
  html(): string;
}

interface SourceInfo {
  id: string;
  name: string;
  version: string;
  protocol: number;
  author?: string;
  description?: string;
  cities: string[];
  domains: string[];
  match: string[];
  login: "none" | "optional" | "required";
  interval: number;
  updateUrl?: string;
}

declare class JujianError extends Error {
  constructor(code: SourceErrorCode, message?: string);
  code: SourceErrorCode;
}

declare const jujian: {
  /** 登记数据源的各个函数，只能调用一次。 */
  register(implementation: SourceImplementation): void;
  Error: typeof JujianError;
  http: {
    /** 只能访问 @domains 声明的域名。 */
    request<T = any>(options: HttpRequest): Promise<HttpResponse<T>>;
  };
  html: {
    parse(html: string): HtmlNode;
  };
  browser: {
    /** 打开登录窗口，用户自己登录。登录成功返回 true，用户关掉窗口返回 false。 */
    login(options: { url: string; successWhen?: { urlMatches: string } }): Promise<boolean>;
    /** 在后台页面里加载网址，返回 evaluate 的结果；没有写 evaluate 时返回页面的 HTML。 */
    fetchPage(options: { url: string; waitFor?: string; evaluate?: string; timeout?: number }): Promise<string>;
    /** 在后台页面的环境里发请求。 */
    pageRequest(options: {
      pageUrl: string;
      url: string;
      method?: string;
      headers?: Record<string, string>;
      body?: string;
      timeout?: number;
    }): Promise<{ status: number; data: string }>;
  };
  /** 本数据源自己的存储，总量上限 1 MB。 */
  storage: {
    get(key: string): any;
    set(key: string, value: unknown): void;
    remove(key: string): void;
  };
  /** 写入调试面板。 */
  log(...values: unknown[]): void;
  /** 等待，一次最长 30 秒。 */
  sleep(ms: number): Promise<void>;
  util: {
    base64: {
      encode(data: string | Uint8Array): string;
      decode(text: string): string;
      decodeBytes(text: string): Uint8Array;
    };
    md5(data: string | Uint8Array): string;
    sha1(data: string | Uint8Array): string;
    sha256(data: string | Uint8Array): string;
    hmac(algorithm: "md5" | "sha1" | "sha256", key: string | Uint8Array, data: string | Uint8Array): string;
    urlEncode(value: string | Record<string, string | number | boolean | null>): string;
    /** 把平台上常见的时间写法换成 ISO 8601 时间，认不出时为 null。 */
    parseDate(value: string | number): string | null;
  };
  /** 本数据源的说明信息。 */
  source: SourceInfo;
};
''',
);
