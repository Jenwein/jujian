# 居见：数据源协议

数据源让居见能够搜索和读取某个平台的房源。数据源是一个 JavaScript 脚本，由居见内嵌的脚本引擎执行。本文定义脚本的写法、居见提供给脚本的能力，以及运行规则。

协议版本：1。

## 数据源是什么

一个数据源是一个 `.js` 文件，由两部分组成：

- **说明信息**：文件开头的注释块，写明名称、版本、覆盖城市、访问的域名等。
- **脚本正文**：实现几个固定的函数，并通过 `jujian.register` 登记。

数据源做三件事：按条件搜索房源、读取某条房源的详情、把平台字段对应到居见的标准字段（见[房源数据模型](02-data-model.md)）。

## 说明信息

```js
// ==JujianSource==
// @id          com.example.demo
// @name        示例数据源
// @version     1.0.0
// @protocol    1
// @author      某某
// @description 返回虚构房源，用于演示协议
// @cities      310000, 110000
// @domains     example.com, api.example.com
// @match       https://example.com/listing/*
// @login       none
// @interval    1000
// @updateUrl   https://example.com/sources/demo.js
// ==/JujianSource==
```

| 项 | 必填 | 说明 |
|---|---|---|
| `@id` | 是 | 全局唯一标识，反向域名形式，只用小写字母、数字、短横线和下划线 |
| `@name` | 是 | 显示名称 |
| `@version` | 是 | 语义化版本号 |
| `@protocol` | 是 | 协议版本，当前为 1 |
| `@author`、`@description` | 否 | 作者和简介 |
| `@cities` | 是 | 覆盖的城市行政区划代码，逗号分隔；`*` 表示不限 |
| `@domains` | 是 | 脚本会访问的域名，逗号分隔，包含其子域名；只写域名本身，不带协议、端口和通配符 |
| `@match` | 否 | 本数据源能解析的链接模式，可写多行；写完整的 `http` 或 `https` 网址，`*` 为通配符，主机名里不能用 |
| `@login` | 是 | `none` 不需要登录 / `optional` 可选 / `required` 必须 |
| `@interval` | 否 | 两次网络请求之间的最小间隔，毫秒，默认 1000，最小 200；写得更小时按 200 执行 |
| `@updateUrl` | 否 | 检查更新的网址 |

说明信息前面只能有空行和注释。除 `@match` 外每一项只写一次；不认识的项被忽略。脚本文件不超过 2 MB。

## 脚本正文

```js
jujian.register({
  async capabilities(city) { /* 返回支持的搜索条件 */ },
  async search(query, page) { /* 返回一页候选 */ },
  async detail(ref) { /* 返回一条房源的完整信息 */ },
  async resolveUrl(url) { /* 可选：把链接解析成房源 */ },
  async checkAvailability(ref) { /* 可选：检查是否还在出租 */ },
  async checkLogin() { /* 可选：返回当前是否已登录 */ },
  async login() { /* 可选：打开登录窗口让用户登录，返回是否登录成功 */ },
});
```

### `capabilities(city)`

返回本数据源在该城市支持的搜索条件。居见据此生成搜索界面，只显示数据源支持的条件。

```js
return {
  filters: {
    keyword: true,
    district: { options: [{ value: "310115", label: "浦东新区" }] },
    business_area: { options: [/* ... */] },
    subway: { options: [/* 线路和站点 */] },
    rent: { min: true, max: true },
    rental_type: { options: ["whole", "shared_room"] },
    bedrooms: { options: [1, 2, 3] },
    area: { min: true, max: true },
    orientation: false,
    landlord_type: false,
  },
  sorts: ["default", "rent_asc", "rent_desc", "newest"],
  pageSize: 30,
};
```

标准搜索条件：

| 条件 | 含义 |
|---|---|
| `keyword` | 关键词 |
| `district` | 区县 |
| `business_area` | 商圈 |
| `subway` | 地铁线路或站点 |
| `rent` | 月租范围，单位分 |
| `rental_type` | 出租方式 |
| `bedrooms` | 居室数 |
| `area` | 面积范围 |
| `orientation` | 朝向 |
| `landlord_type` | 出租方类型 |

取值为 `false` 或省略表示不支持。

选项可以直接写取值，也可以写成 `{ value, label }`；选项下面可以用 `children` 再带一级选项，例如地铁线路下面的站点。`sorts` 里的排序方式是 `default`、`rent_asc`、`rent_desc`、`newest`。不认识的条件、选项和排序方式被丢弃并在调试面板里报告。

### `search(query, page)`

`query` 包含城市代码、用户填写的搜索条件和排序方式。`page` 从 1 开始。

```js
{
  city: "310000",
  sort: "default",
  keyword: "地铁",
  district: ["310115"],          // 选项类的条件：所选取值的数组
  rent: { min: 400000, max: 700000 },  // 范围类的条件：上下限，可以只有一边
}
```

`query` 里只有用户填了的条件，并且都在 `capabilities` 给出的范围里。

```js
return {
  items: [ /* 房源草稿，见下 */ ],
  hasMore: true,
  total: 256,       // 可选
};
```

搜索结果里的房源草稿可以只含列表页能拿到的字段。

### `detail(ref)`

`ref` 是搜索结果里某条草稿的 `ref`。返回尽可能完整的房源草稿。

### `resolveUrl(url)`

用户粘贴一条链接时，居见按 `@match` 找到对应的数据源并调用本函数。返回房源草稿；链接无法识别时返回 `null`。

### `checkAvailability(ref)`

返回 `{ state: "available" | "gone" | "unknown" }`。

### `checkLogin()`

返回 `{ loggedIn: true | false, account: "显示用的账号名" }`。

### `login()`

用 `jujian.browser.login` 打开登录窗口让用户登录，返回是否登录成功。用户在设置里点“登录”时、以及别的函数报告 `NEED_LOGIN` 时由居见调用。

## 房源草稿

房源草稿是数据源返回给居见的一条房源，字段名与[房源数据模型](02-data-model.md)一致。

```js
{
  ref: { itemId: "123456", url: "https://example.com/listing/123456" },
  title: "某某小区 两室一厅 朝南",
  rental_type: "whole",
  landlord_type: "agent",
  community: { name: "某某小区", district_name: "浦东新区", lng: 121.5, lat: 31.2 },
  bedrooms: 2, living_rooms: 1, bathrooms: 1,
  area_sqm: 78,
  floor: 5, total_floors: 6,
  orientation: "s",
  facilities: ["ac", "washer"],
  lease: { monthly_rent: 650000, deposit_amount: 650000, pay_cycle_months: 3 },
  publisher: { name: "张某", role: "agent", company: "某某门店" },
  images: ["https://example.com/img/1.jpg"],
  published_at: "2026-12-18T02:00:00Z",
  raw_text: "平台上的描述原文",
  raw: { /* 平台返回的原始数据 */ },
}
```

规则：

- `ref.itemId` 或 `ref.url` 至少有一个，否则整条丢弃。`detail` 和 `resolveUrl` 的返回值没有写 `ref` 时，用调用时给的。
- `publisher` 的字段是 `name`、`role`、`company`、`phone`、`wechat`、`platform_account`，`name` 必填。
- 一页搜索结果最多 200 条；`raw` 写成 JSON 后不超过 200 KB。
- 平台没有给出的字段一律省略，不猜测、不补默认值。
- 金额换算成分，枚举值换算成标准取值；换算不了的内容放在 `raw_text` 或 `raw` 里。
- `images` 是平台上图片的网址（`http` 或 `https`）。收藏为房源时，居见按[房源图片](02-data-model.md#房源图片)的规则把它们下载保存到本地。
- 居见校验草稿的格式。不合格的字段被丢弃并在调试面板里报告，其余字段照常使用。

## 居见提供给脚本的能力

脚本只能通过全局对象 `jujian` 使用以下能力。

### 网络请求 `jujian.http`

```js
const res = await jujian.http.request({
  url: "https://api.example.com/search",
  method: "POST",
  headers: { "Content-Type": "application/json" },
  body: JSON.stringify({ city: "310000" }),
  responseType: "json",      // "text" | "json" | "bytes"
  timeout: 15000,
});
// res: { status, headers, data, url }
```

- 只能访问 `@domains` 声明的域名，只支持 `http` 和 `https`。跳转会跟随，每一步都重新检查域名。
- 自动带上本数据源的登录状态。
- 按 `@interval` 排队限速。
- `method` 可以是 `GET`、`POST`、`PUT`、`PATCH`、`DELETE`、`HEAD`。`body` 是字符串或 `Uint8Array`，不超过 2 MB。
- `timeout` 默认 15000，最大 60000。响应正文不超过 10 MB。
- `responseType` 为 `json` 而响应不是合格的 JSON 时，抛出 `PARSE_ERROR`。状态码不是 2xx 时照常返回，由脚本自己判断。

### 解析工具 `jujian.html`

```js
const doc = jujian.html.parse(htmlText);
const title = doc.select("h1.title").text();
const links = doc.selectAll("a.item").map(a => a.attr("href"));
```

`parse` 返回文档。文档和元素都有以下方法：

| 方法 | 返回 |
|---|---|
| `select(选择器)` | 第一个匹配的元素，没有时为 `null` |
| `selectAll(选择器)` | 全部匹配的元素，数组 |
| `text()` | 文字内容，首尾空白去掉 |
| `attr(名称)` | 属性的值，没有时为 `null` |
| `html()` | 内部的 HTML |

文档和元素只在当次调用里有效。

### 内置浏览器 `jujian.browser`

```js
// 打开登录窗口，用户自己登录；满足条件后窗口关闭
await jujian.browser.login({
  url: "https://example.com/login",
  successWhen: { urlMatches: "https://example.com/home*" },
});

// 在后台页面里加载网址，等元素出现后，在页面内执行代码并取回结果
const data = await jujian.browser.fetchPage({
  url: "https://example.com/search?q=xx",
  waitFor: ".list-item",
  evaluate: "JSON.stringify(window.__INITIAL_STATE__)",
  timeout: 30000,
});

// 在后台页面的环境里发请求，由页面自身的代码处理签名
const json = await jujian.browser.pageRequest({
  pageUrl: "https://example.com/",
  url: "https://example.com/api/list",
  method: "GET",
});
```

- 内置浏览器只加载数据源声明的域名里的页面。
- `login` 的 `successWhen.urlMatches` 是一条网址模式，`*` 匹配任意一段字符；页面的网址符合时算登录成功，窗口自动关闭，返回 `true`。用户先关掉窗口时返回 `false`。没有写 `successWhen` 时，用户关掉窗口后返回 `true`，是否登录上由脚本自己判断。
- `fetchPage` 没有写 `waitFor` 时等页面加载完并且停在同一个网址上，页面加载后自己跳走的（例如跳去登录页）等它跳完；写了 `waitFor` 时等新页面里出现这个元素。没有写 `evaluate` 时返回页面的 HTML。`evaluate` 是一个表达式，结果是 Promise 时等它完成，最后转成字符串返回。`timeout` 默认 30 秒。
- `pageRequest` 返回 `{ status, data }`，`data` 是响应正文的文字。请求带上页面的登录状态。
- 内置浏览器的登录状态与 `jujian.http` 共用，每个数据源独立。
- 登录窗口显示的是平台自己的页面，用户直接向平台输入账号密码，脚本读取不到。
- 平台要求人机验证时，脚本抛出 `NEED_VERIFICATION`，居见把后台页面最后停留的网址在一个显示出来的窗口里打开，用户完成验证后关掉窗口，居见把这次调用重试一次。

### 存储 `jujian.storage`

`get(key)`、`set(key, value)`、`remove(key)`，都直接返回，不需要 `await`。值是任何能写成 JSON 的内容；没有保存过的键读出来是 `null`。每个数据源独立，总量上限 1 MB。

### 其他

| 能力 | 说明 |
|---|---|
| `jujian.log(...)` | 写入调试面板，每次调用最多 500 行 |
| `jujian.sleep(ms)` | 等待，一次最长 30 秒 |
| `jujian.util` | 见下表 |
| `jujian.source` | 本数据源的说明信息 |

`jujian.util` 里传入的数据可以是字符串或 `Uint8Array`：

| 函数 | 作用 |
|---|---|
| `base64.encode(数据)` | 编码成 base64 |
| `base64.decode(文字)`、`base64.decodeBytes(文字)` | 解码成文字或 `Uint8Array` |
| `md5(数据)`、`sha1(数据)`、`sha256(数据)` | 摘要，十六进制 |
| `hmac(算法, 密钥, 数据)` | 算法为 `md5`、`sha1` 或 `sha256`，结果为十六进制 |
| `urlEncode(文字或对象)` | 文字按网址参数编码；对象写成 `a=1&b=2` |
| `parseDate(文字或时间戳)` | 把“2026-12-18 10:30”“12月18日”“3天前”“昨天 10:30”和秒、毫秒时间戳换成 ISO 8601 时间，认不出时为 `null` |

脚本环境是标准的 JavaScript，没有 `fetch`、`setTimeout`、`require` 和 `console`。

## 错误

脚本通过 `throw new jujian.Error(code, message)` 报告错误。

| 代码 | 含义 | 居见的处理 |
|---|---|---|
| `NEED_LOGIN` | 需要登录 | 执行脚本的 `login` 打开登录窗口，登录成功后重试一次；脚本没有 `login` 时提示用户 |
| `NEED_VERIFICATION` | 需要人机验证 | 显示后台页面，完成后重试一次 |
| `RATE_LIMITED` | 请求过于频繁 | 提示用户稍后再试 |
| `NOT_FOUND` | 房源不存在 | 详情页提示；可用性标为 `gone` |
| `PARSE_ERROR` | 平台返回的内容无法解析 | 提示数据源可能需要更新 |
| `NETWORK` | 网络错误 | 提示并允许重试 |
| `UNSUPPORTED` | 不支持的条件或操作 | 提示 |

居见调用宿主能力失败时，也用上面的代码抛出 `jujian.Error`，例如访问未声明的域名是 `UNSUPPORTED`，请求超时是 `NETWORK`。

以下代码由居见报告，脚本不能使用：

| 代码 | 含义 |
|---|---|
| `TIMEOUT` | 调用超过时间上限 |
| `SCRIPT_ERROR` | 脚本自身出错：语法错误、没有捕获的异常、连续运行太久、内存超限 |
| `BAD_RESULT` | 返回的内容不符合协议 |

## 运行规则

- **隔离**：每个数据源有独立的脚本环境、登录状态和存储，互相不可见。脚本不能读写文件，不能访问居见的房源库。
- **域名限制**：网络请求和浏览器访问都限于 `@domains`。
- **超时**：每次调用 60 秒，等待用户登录或验证的时间不计入。
- **资源**：脚本环境的内存上限 64 MB；脚本连续占用处理器不能超过 5 秒，等待网络请求的时间不算。
- **必需的函数**：`capabilities`、`search`、`detail` 必须实现，其余可选。`jujian.register` 只能调用一次。
- **并发**：同一数据源的调用串行执行。
- **外部内容**：数据源返回的所有文本都是外部内容。居见对文本字段限制长度，展示时按纯文本处理；经 MCP 或内置 AI 交给模型时标明是外部内容（见 [MCP 接口](04-mcp.md)）。

## 数据流

```
搜索条件 → search → 房源草稿 → 校验 → 候选（临时）
                                        │ 用户收藏
                                        ▼
                     房源 + 来源记录 + 关键字段的字段出处
```

- 候选不进入房源库。
- 收藏时若候选只有列表页字段，居见先调用 `detail` 取完整信息。
- 来源记录的 `origin` 为 `data_source`，`raw_payload` 保存草稿的 `raw`。

## 导入、更新和管理

- **导入**：从本地文件或网址导入。启用前，居见显示说明信息，包括名称、作者、版本和会访问的域名。
- **更新**：有 `@updateUrl` 的数据源可以检查更新。发现新版本时显示版本号和域名的变化，用户确认后替换。
- **管理**：每个数据源可以启用、停用、登录、退出登录、清除存储、删除。登录执行脚本的 `login`；退出登录清除这个数据源的登录状态；删除连同登录状态和存储一起清掉，已经收藏的房源不受影响。
- **调试面板**：从设置页的数据源区块打开。列出居见对数据源的每次调用，新的在前：哪个数据源的哪个函数、开始时间、耗时、成功还是失败；展开后是参数、错误和脚本里的调用栈、网络请求（经 `jujian.http` 还是内置浏览器、方法、网址、状态、耗时、大小）、被丢弃的字段和 `jujian.log` 写的日志，可以整条复制。至多保留最近 200 次调用，关闭应用后清空。

## 开发工具包

| 内容 | 说明 |
|---|---|
| 类型定义 `jujian-source.d.ts` | `jujian` 对象和房源草稿的类型，编辑器里可获得补全和检查 |
| 命令行工具 `jujian-source` | 在应用之外运行和调试脚本 |
| 示例数据源 | 返回虚构房源，不访问网络，演示全部函数的写法 |

### 命令行工具

下表中 `<>` 表示必填的参数，`[]` 表示可选的参数。

| 命令 | 作用 |
|---|---|
| `jujian-source check <脚本文件>` | 检查说明信息和登记的函数是否合格 |
| `jujian-source capabilities <脚本文件> --city <城市代码>` | 输出支持的搜索条件 |
| `jujian-source search <脚本文件> --city <城市代码> [--keyword <关键词>] [--rent-min <元>] [--rent-max <元>] [--filter <条件>=<取值>] [--sort <排序方式>] [--page <页码>]` | 运行搜索并输出房源草稿和校验结果 |
| `jujian-source detail <脚本文件> <房源链接或编号>` | 读取一条房源的详情 |
| `jujian-source resolve <脚本文件> <链接>` | 测试链接解析 |
| `jujian-source availability <脚本文件> <房源链接或编号>` | 检查一条房源是否还在出租 |
| `jujian-source types` | 输出类型定义 `jujian-source.d.ts` 的内容 |

`--filter` 可以写多次。选项类的条件多个取值用逗号隔开；范围类的条件写成“下限-上限”，其中一边可以不写。

示例：

```
jujian-source check demo.js
jujian-source search demo.js --city 310000 --rent-max 7000
jujian-source search demo.js --city 310000 --filter bedrooms=1,2 --sort rent_asc
jujian-source resolve demo.js https://example.com/listing/1001
```

结果输出到标准输出；每次调用的耗时、日志、网络请求和被丢弃的字段输出到标准错误。退出码 0 表示成功，1 表示数据源有问题，64 表示命令的用法不对。命令行工具里数据源的存储和登录状态只在当次运行里有效。

命令行工具不含内置浏览器。使用了 `jujian.browser` 的数据源在居见应用的调试面板里调试。
