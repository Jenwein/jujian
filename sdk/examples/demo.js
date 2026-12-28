// ==JujianSource==
// @id          com.example.demo
// @name        示例数据源
// @version     1.0.0
// @protocol    1
// @author      居见
// @description 返回虚构房源，不访问网络，用于演示数据源协议的全部函数
// @cities      310000, 110000
// @domains     example.com
// @match       https://example.com/listing/*
// @login       none
// @interval    1000
// ==/JujianSource==

// 这份脚本演示数据源的写法。真实的数据源在 search 和 detail 里用
// jujian.http 或 jujian.browser 访问平台，再把平台的字段换成居见的标准字段；
// 这里用下面这份虚构的数据代替平台。

const DISTRICTS = {
  "310000": [
    { value: "310115", label: "浦东新区" },
    { value: "310104", label: "徐汇区" },
  ],
  "110000": [
    { value: "110105", label: "朝阳区" },
    { value: "110108", label: "海淀区" },
  ],
};

// “平台”上的房源。字段名是这个虚构平台自己的，不是居见的。
const PLATFORM_LISTINGS = [
  { id: "1001", city: "310000", area: "310115", estate: "明月新村", rooms: "2室1厅1卫", size: 78, rentYuan: 6500, type: "整租", face: "南", storey: "5/6", lift: false, depositMonths: 1, payMonths: 3, tags: ["空调", "洗衣机", "冰箱"], poster: { name: "张先生", kind: "中介", shop: "明月路门店" }, posted: "2026-12-18 10:30", text: "明月新村两室一厅，南北通透，近地铁。" },
  { id: "1002", city: "310000", area: "310115", estate: "明月新村", rooms: "1室1厅1卫", size: 45, rentYuan: 4800, type: "整租", face: "东", storey: "3/6", lift: false, depositMonths: 1, payMonths: 1, tags: ["空调", "热水器"], poster: { name: "李女士", kind: "房东" }, posted: "2026-12-20 09:00", text: "房东直租，一室一厅，押一付一。" },
  { id: "1003", city: "310000", area: "310115", estate: "滨江花苑", rooms: "3室2厅2卫", size: 120, rentYuan: 12000, type: "整租", face: "南", storey: "12/18", lift: true, depositMonths: 2, payMonths: 3, tags: ["空调", "洗衣机", "冰箱", "燃气灶"], poster: { name: "王经理", kind: "中介", shop: "滨江门店" }, posted: "2026-12-15 14:20", text: "滨江花苑三室两厅，电梯房，带车位。" },
  { id: "1004", city: "310000", area: "310104", estate: "梧桐里", rooms: "3室1厅1卫", size: 18, rentYuan: 3200, type: "合租", face: "南", storey: "2/5", lift: false, depositMonths: 1, payMonths: 3, tags: ["空调", "洗衣机"], poster: { name: "小陈", kind: "二房东" }, posted: "2026-12-21 20:10", text: "梧桐里合租主卧，朝南带阳台，室友两人。" },
  { id: "1005", city: "310000", area: "310104", estate: "梧桐里", rooms: "2室1厅1卫", size: 62, rentYuan: 7200, type: "整租", face: "西", storey: "4/5", lift: false, depositMonths: 1, payMonths: 3, tags: ["空调", "冰箱"], poster: { name: "赵先生", kind: "中介", shop: "梧桐路门店" }, posted: "2026-12-10 11:00", text: "梧桐里两室，老洋房改造。", removed: true },
  { id: "1006", city: "310000", area: "310104", estate: "青年公寓徐汇店", rooms: "1室0厅1卫", size: 28, rentYuan: 4200, type: "公寓", face: "北", storey: "8/15", lift: true, depositMonths: 1, payMonths: 1, tags: ["空调", "洗衣机", "冰箱", "宽带"], poster: { name: "管家小周", kind: "公寓" }, posted: "2026-12-22 08:00", text: "品牌公寓单间，拎包入住，含宽带。" },
  { id: "1007", city: "310000", area: "310115", estate: "滨江花苑", rooms: "2室2厅1卫", size: 92, rentYuan: 9800, type: "整租", face: "南", storey: "9/18", lift: true, depositMonths: 1, payMonths: 3, tags: ["空调", "洗衣机"], poster: { name: "王经理", kind: "中介", shop: "滨江门店" }, posted: "2026-12-19 16:45", text: "滨江花苑两室两厅，江景。" },
  { id: "2001", city: "110000", area: "110105", estate: "望京东园", rooms: "2室1厅1卫", size: 85, rentYuan: 8800, type: "整租", face: "南", storey: "10/24", lift: true, depositMonths: 1, payMonths: 3, tags: ["空调", "暖气", "洗衣机"], poster: { name: "刘先生", kind: "中介", shop: "望京门店" }, posted: "2026-12-17 13:00", text: "望京东园两居，集中供暖。" },
  { id: "2002", city: "110000", area: "110108", estate: "学院路小区", rooms: "3室1厅1卫", size: 15, rentYuan: 2900, type: "合租", face: "北", storey: "3/6", lift: false, depositMonths: 1, payMonths: 3, tags: ["暖气", "洗衣机"], poster: { name: "小孙", kind: "转租" }, posted: "2026-12-21 22:30", text: "学院路合租次卧，转租到明年六月。" },
];

const PAGE_SIZE = 5;

// 平台的写法到居见标准取值的对照。
const RENTAL_TYPES = { "整租": "whole", "合租": "shared_room", "公寓": "apartment_unit" };
const ORIENTATIONS = { "东": "e", "南": "s", "西": "w", "北": "n" };
const FACILITIES = { "空调": "ac", "洗衣机": "washer", "冰箱": "fridge", "热水器": "water_heater", "燃气灶": "gas_stove", "宽带": "broadband", "暖气": "heating" };
const LANDLORDS = { "房东": "owner", "中介": "agent", "二房东": "sublessor", "公寓": "brand", "转租": "sublet" };
const ROLES = { "房东": "owner", "中介": "agent", "二房东": "sublessor", "公寓": "steward", "转租": "subletter" };

function listingUrl(id) {
  return "https://example.com/listing/" + id;
}

// 把平台的一条房源换成居见的房源草稿。
// full 为假时只给列表页上有的字段，详情页的字段留给 detail。
function toDraft(item, full) {
  const rooms = /(\d+)室(\d+)厅(\d+)卫/.exec(item.rooms);
  const draft = {
    ref: { itemId: item.id, url: listingUrl(item.id) },
    title: item.estate + " " + item.rooms,
    rental_type: RENTAL_TYPES[item.type],
    community: { name: item.estate, district_code: item.area, city_code: item.city },
    bedrooms: Number(rooms[1]),
    living_rooms: Number(rooms[2]),
    bathrooms: Number(rooms[3]),
    lease: { monthly_rent: item.rentYuan * 100 }, // 金额一律换算成分
    published_at: jujian.util.parseDate(item.posted),
  };
  // 合租时平台给的面积是房间的，整套的面积平台没有给，就不填。
  if (draft.rental_type === "whole") {
    draft.area_sqm = item.size;
  } else {
    draft.room_area_sqm = item.size;
  }
  if (!full) return draft;

  const [floor, totalFloors] = item.storey.split("/").map(Number);
  draft.floor = floor;
  draft.total_floors = totalFloors;
  draft.elevator = item.lift;
  draft.orientation = ORIENTATIONS[item.face];
  draft.landlord_type = LANDLORDS[item.poster.kind];
  // 对照表里没有的设施略过，不猜。
  draft.facilities = item.tags.map((t) => FACILITIES[t]).filter(Boolean);
  draft.lease.deposit_amount = item.rentYuan * 100 * item.depositMonths;
  draft.lease.pay_cycle_months = item.payMonths;
  draft.publisher = { name: item.poster.name, role: ROLES[item.poster.kind] };
  if (item.poster.shop) draft.publisher.company = item.poster.shop;
  draft.images = [1, 2, 3].map((n) => "https://example.com/img/" + item.id + "-" + n + ".jpg");
  draft.raw_text = item.text;
  draft.raw = item; // 平台的原始数据原样保留
  return draft;
}

function findItem(ref) {
  let id = ref.itemId;
  if (!id && ref.url) {
    const m = /\/listing\/(\d+)/.exec(ref.url);
    id = m ? m[1] : null;
  }
  return PLATFORM_LISTINGS.find((item) => item.id === id) || null;
}

jujian.register({
  // 本数据源在这个城市支持哪些搜索条件。
  async capabilities(city) {
    return {
      filters: {
        keyword: true,
        district: { options: DISTRICTS[city] || [] },
        rent: { min: true, max: true },
        rental_type: { options: ["whole", "shared_room", "apartment_unit"] },
        bedrooms: { options: [1, 2, 3] },
      },
      sorts: ["default", "rent_asc", "rent_desc", "newest"],
      pageSize: PAGE_SIZE,
    };
  },

  // 按条件搜索，返回一页候选。
  async search(query, page) {
    jujian.log("搜索", query, "第", page, "页");
    let items = PLATFORM_LISTINGS.filter((item) => item.city === query.city && !item.removed);
    if (query.keyword) {
      items = items.filter((item) => (item.estate + item.text).includes(query.keyword));
    }
    if (query.district) {
      items = items.filter((item) => query.district.includes(item.area));
    }
    if (query.rent) {
      // query.rent 的单位是分。
      const { min, max } = query.rent;
      items = items.filter((item) => {
        const rent = item.rentYuan * 100;
        return (min === undefined || rent >= min) && (max === undefined || rent <= max);
      });
    }
    if (query.rental_type) {
      items = items.filter((item) => query.rental_type.includes(RENTAL_TYPES[item.type]));
    }
    if (query.bedrooms) {
      items = items.filter((item) => query.bedrooms.includes(Number(item.rooms[0])));
    }
    if (query.sort === "rent_asc") items.sort((a, b) => a.rentYuan - b.rentYuan);
    if (query.sort === "rent_desc") items.sort((a, b) => b.rentYuan - a.rentYuan);
    if (query.sort === "newest") items.sort((a, b) => b.posted.localeCompare(a.posted));

    const start = (page - 1) * PAGE_SIZE;
    // 记下最近搜过几次，演示 jujian.storage 的用法。
    jujian.storage.set("searchCount", (jujian.storage.get("searchCount") || 0) + 1);
    return {
      items: items.slice(start, start + PAGE_SIZE).map((item) => toDraft(item, false)),
      hasMore: start + PAGE_SIZE < items.length,
      total: items.length,
    };
  },

  // 读取一条房源的完整信息。
  async detail(ref) {
    const item = findItem(ref);
    if (!item || item.removed) {
      throw new jujian.Error("NOT_FOUND", "这套房源已经下架");
    }
    return toDraft(item, true);
  },

  // 把用户粘贴的链接解析成房源；认不出的链接返回 null。
  async resolveUrl(url) {
    const item = findItem({ url });
    if (!item) return null;
    if (item.removed) throw new jujian.Error("NOT_FOUND", "这套房源已经下架");
    return toDraft(item, true);
  },

  // 检查一条房源是否还在出租。
  async checkAvailability(ref) {
    const item = findItem(ref);
    if (!item) return { state: "unknown" };
    return { state: item.removed ? "gone" : "available" };
  },

  // 当前是否已登录。本数据源不需要登录，这里只演示返回值的形式。
  async checkLogin() {
    return { loggedIn: false };
  },
});
