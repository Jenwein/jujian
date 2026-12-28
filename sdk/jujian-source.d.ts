// 居见数据源的类型定义。协议版本 1。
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
  cycle: "once" | "monthly" | "yearly";
}

/** 租赁条款。 */
interface LeaseDraft {
  /** 可入住日期。写成 2026-12-18 */
  available_from?: string;
  /** 最短租期。单位：个月 */
  min_lease_months?: number;
  /** 可养宠物 */
  pets_allowed?: boolean;
  /** 可办居住证 */
  residence_permit?: boolean;
  /** 月租。单位：分 */
  monthly_rent?: number;
  /** 押金。单位：分 */
  deposit_amount?: number;
  /** 付款周期 */
  pay_cycle_months?: number;
  /** 中介费。单位：分 */
  agent_fee?: number;
  /** 服务费或管理费。单位：元/月。单位：分 */
  service_fee_monthly?: number;
  /** 物业费。单位：元/月。单位：分 */
  property_fee_monthly?: number;
  /** 取暖费。单位：元/年。单位：分 */
  heating_fee_yearly?: number;
  /** 网费。单位：元/月。单位：分 */
  internet_fee_monthly?: number;
  /** 水电性质。residential 民用，commercial 商用 */
  utility_type?: "residential" | "commercial";
  /** 电价。单位：元/度。单位：分 */
  electricity_price?: number;
  /** 水价。单位：元/吨。单位：分 */
  water_price?: number;
  /** 燃气价。单位：元/立方米。单位：分 */
  gas_price?: number;
  /** 其他费用 */
  other_items?: OtherFeeItem[];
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
  heating?: "central" | "self" | "none";
}

/** 发布者。name 必填。 */
interface PublisherDraft {
  name: string;
  role?: "owner" | "agent" | "sublessor" | "steward" | "subletter" | "roommate";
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
  /** 标题 */
  title?: string;
  /** 出租方式。whole 整租，shared_room 合租单间，apartment_unit 集中式公寓单间 */
  rental_type?: "whole" | "shared_room" | "apartment_unit";
  /** 出租方类型。owner 房东个人，agent 中介，sublessor 二房东，brand 品牌公寓，sublet 转租 */
  landlord_type?: "owner" | "agent" | "sublessor" | "brand" | "sublet";
  /** 地址原文 */
  address_text?: string;
  /** 楼栋 */
  building?: string;
  /** 单元 */
  unit?: string;
  /** 房号 */
  room_no?: string;
  /** 最近地铁站 */
  subway_station?: string;
  /** 到地铁站步行。单位：分钟 */
  subway_walk_minutes?: number;
  /** 室 */
  bedrooms?: number;
  /** 厅 */
  living_rooms?: number;
  /** 卫 */
  bathrooms?: number;
  /** 整套面积。单位：平方米 */
  area_sqm?: number;
  /** 所在楼层。单位：层 */
  floor?: number;
  /** 总楼层。单位：层 */
  total_floors?: number;
  /** 电梯 */
  elevator?: boolean;
  /** 朝向。s 南，n 北，e 东，w 西，se 东南，sw 西南，ne 东北，nw 西北，ns 南北通透，ew 东西 */
  orientation?: "s" | "n" | "e" | "w" | "se" | "sw" | "ne" | "nw" | "ns" | "ew";
  /** 装修。rough 毛坯，simple 简装，fine 精装 */
  decoration?: "rough" | "simple" | "fine";
  /** 设施。ac 空调，washer 洗衣机，fridge 冰箱，water_heater 热水器，bed 床，wardrobe 衣柜，desk 书桌，sofa 沙发，tv 电视，broadband 宽带，gas_stove 燃气灶，range_hood 油烟机，microwave 微波炉，heating 暖气 */
  facilities?: Array<"ac" | "washer" | "fridge" | "water_heater" | "bed" | "wardrobe" | "desk" | "sofa" | "tv" | "broadband" | "gas_stove" | "range_hood" | "microwave" | "heating">;
  /** 出租房间面积。单位：平方米 */
  room_area_sqm?: number;
  /** 房间类型。master 主卧，secondary 次卧，partition 隔断间，other 其他 */
  room_kind?: "master" | "secondary" | "partition" | "other";
  /** 独立卫生间 */
  private_bathroom?: boolean;
  /** 独立阳台 */
  private_balcony?: boolean;
  /** 室友人数。单位：人 */
  roommate_count?: number;
  /** 共用卫生间的人数。单位：人 */
  bathroom_share_count?: number;
  /** 室友情况 */
  roommate_notes?: string;
  /** 房屋条件评分。单位：分 */
  condition_rating?: number;
  /** 标签 */
  tags?: string[];
  /** 备注 */
  notes?: string;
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
    rental_type?: OptionFilter<"whole" | "shared_room" | "apartment_unit"> | false;
    bedrooms?: OptionFilter<number> | false;
    area?: RangeFilter | boolean;
    orientation?: OptionFilter<"s" | "n" | "e" | "w" | "se" | "sw" | "ne" | "nw" | "ns" | "ew"> | false;
    landlord_type?: OptionFilter<"owner" | "agent" | "sublessor" | "brand" | "sublet"> | false;
  };
  sorts?: SortOrder[];
  pageSize?: number;
}

type SortOrder = "default" | "rent_asc" | "rent_desc" | "newest";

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

type SourceErrorCode = "NEED_LOGIN" | "NEED_VERIFICATION" | "RATE_LIMITED" | "NOT_FOUND" | "PARSE_ERROR" | "NETWORK" | "UNSUPPORTED";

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
