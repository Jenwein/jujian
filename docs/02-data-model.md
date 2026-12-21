# 居见：房源数据模型

本文定义居见保存的全部数据。代码里的字段名用英文蛇形命名，本文同时给出中文名。

## 通用约定

- 每条记录有 `id`（UUID v7）、`created_at`、`updated_at`、`deleted_at`（软删除）。
- 时间存 UTC，展示时转为本地时间。只有日期的字段存 `YYYY-MM-DD`。
- 金额以人民币“分”为单位存整数。
- 坐标使用 GCJ-02 坐标系，字段为 `lng`、`lat`。
- 城市和区县使用国家行政区划代码，同时存名称。
- 未知的字段存空值。空值表示“还不知道”，与“没有”“否”不同。

## 实体总览

```
找房项目 ─┬─ 居住者 ── 条件
          └─ 房源 ─┬─ 租赁条款
                   ├─ 字段出处
                   ├─ 来源记录 ── 附件
                   ├─ 风险项
                   ├─ 看房记录 ── 附件
                   ├─ 通勤结果（对每位居住者）
                   ├─ 附件（自己加的图片）
                   └─ 联系人（多对多）
小区（被多个房源引用）
“不是同一套”的房源对
修改历史（覆盖以上全部实体）
```

## 找房项目 `project`

| 字段 | 中文名 | 说明 |
|---|---|---|
| `name` | 名称 | |
| `city_code` / `city_name` | 城市 | |
| `move_in_earliest` / `move_in_latest` | 入住时间范围 | 日期 |
| `budget_max` | 预算上限 | 按月均总成本计 |
| `lease_months` | 预期租期 | 月数，默认 12；费用摊销用 |
| `usage_defaults` | 用量默认值 | 每人每月的电、水、燃气用量，用于估算；默认电 100 度、水 3 吨、燃气 8 立方米，可修改 |
| `status` | 状态 | `active` 进行中 / `closed` 已结束 |
| `notes` | 备注 | |

## 居住者 `resident`

| 字段 | 中文名 | 说明 |
|---|---|---|
| `project_id` | 所属项目 | |
| `name` | 称呼 | |
| `destinations` | 通勤目的地 | 列表，每项见下 |

通勤目的地的结构：

| 字段 | 说明 |
|---|---|
| `name` | 例如“公司” |
| `address`、`lng`、`lat` | 位置 |
| `mode` | `transit` 公交地铁 / `driving` 驾车 / `cycling` 骑行 / `walking` 步行 |
| `max_minutes` | 可接受的单程时长上限 |
| `days_per_week` | 每周去几天 |

## 条件 `criterion`

硬性条件和偏好用同一种结构表达，属于某位居住者。

| 字段 | 说明 |
|---|---|
| `resident_id` | 所属居住者 |
| `kind` | `hard` 硬性条件 / `soft` 偏好 |
| `field_key` | 针对哪个字段，取自下表 |
| `op` | `eq`、`ne`、`lte`、`gte`、`in`、`contains` |
| `value` | 比较值 |
| `weight` | 仅偏好使用，1 到 5 |

可用的 `field_key`：

| `field_key` | 含义 |
|---|---|
| `monthly_total` | 月均总成本 |
| `move_in_cost` | 入住首付 |
| `commute_minutes` | 到该居住者任一目的地的通勤时长 |
| `rental_type` | 出租方式 |
| `bedrooms`、`area_sqm`、`room_area_sqm` | 户型和面积 |
| `private_bathroom` | 独立卫生间 |
| `elevator` | 电梯 |
| `orientation` | 朝向 |
| `facilities` | 设施（用 `contains`） |
| `utility_type` | 水电性质 |
| `pets_allowed` | 可养宠物 |
| `landlord_type` | 出租方类型 |
| `subway_walk_minutes` | 到最近地铁站的步行时长 |

## 小区 `community`

| 字段 | 中文名 |
|---|---|
| `name`、`aliases` | 名称、别名 |
| `city_code`、`district_code`、`district_name` | 城市、区县 |
| `business_area` | 商圈 |
| `address`、`lng`、`lat` | 地址和坐标 |
| `build_year` | 建成年份 |
| `property_company` | 物业公司 |
| `heating` | 供暖方式：`central` 集中 / `self` 自采暖 / `none` 无 |
| `user_rating` | 用户对小区环境的评分，1 到 5 |
| `notes` | 备注 |

## 房源 `listing`

房源的数据分成两部分：

- **房子本身**：位置、房屋、合租信息，记在 `listing` 上。这些是房子的客观情况，与以什么方式成交无关。
- **租赁条款**：可入住日期、租期、各项费用、租住约定，记在 `lease` 上，见“租赁条款”一节。

### 基本信息

| 字段 | 中文名 | 取值 |
|---|---|---|
| `project_id` | 所属项目 | |
| `title` | 标题 | 用户可改 |
| `rental_type` | 出租方式 | `whole` 整租 / `shared_room` 合租单间 / `apartment_unit` 集中式公寓单间 |
| `landlord_type` | 出租方类型 | `owner` 房东个人 / `agent` 中介 / `sublessor` 二房东 / `brand` 品牌公寓 / `sublet` 转租 |
| `status` | 进度状态 | 见“进度状态” |
| `reject_reason` | 淘汰原因 | 状态为淘汰时必填 |
| `availability` | 是否还在出租 | `unknown` 还没确认是否在租 / `available` 在租 / `gone` 已下架 |
| `availability_checked_at` | 上次确认是否在租的时间 | |

是否还在出租由用户在房源详情页标记，AI 客户端也可以通过 MCP 标记。标为在租或已下架时，`availability_checked_at` 记为当时；改回还没确认时清空。

### 位置

| 字段 | 中文名 |
|---|---|
| `community_id` | 小区 |
| `building`、`unit`、`room_no` | 楼栋、单元、房号 |
| `address_text` | 地址原文 |
| `lng`、`lat` | 坐标 |
| `subway_station`、`subway_walk_minutes` | 最近地铁站、步行分钟数 |

### 房屋

| 字段 | 中文名 | 说明 |
|---|---|---|
| `bedrooms`、`living_rooms`、`bathrooms` | 室、厅、卫 | 整套的户型 |
| `area_sqm` | 整套面积 | |
| `room_area_sqm` | 出租房间面积 | 合租时使用 |
| `room_kind` | 房间类型 | `master` 主卧 / `secondary` 次卧 / `partition` 隔断间 / `other` |
| `private_bathroom` | 独立卫生间 | |
| `private_balcony` | 独立阳台 | |
| `floor`、`total_floors` | 所在楼层、总楼层 | |
| `elevator` | 电梯 | |
| `orientation` | 朝向 | `s`、`n`、`e`、`w`、`se`、`sw`、`ne`、`nw`、`ns`（南北通透）、`ew` |
| `decoration` | 装修 | `rough` 毛坯 / `simple` 简装 / `fine` 精装 |
| `facilities` | 设施 | 集合：`ac` 空调、`washer` 洗衣机、`fridge` 冰箱、`water_heater` 热水器、`bed` 床、`wardrobe` 衣柜、`desk` 书桌、`sofa` 沙发、`tv` 电视、`broadband` 宽带、`gas_stove` 燃气灶、`range_hood` 油烟机、`microwave` 微波炉、`heating` 暖气 |

### 合租信息

| 字段 | 中文名 |
|---|---|
| `roommate_count` | 室友人数 |
| `bathroom_share_count` | 共用卫生间的人数 |
| `roommate_notes` | 室友情况 |

### 用户评价

| 字段 | 中文名 |
|---|---|
| `condition_rating` | 房屋条件评分，1 到 5 |
| `tags` | 标签 |
| `notes` | 备注 |

## 租赁条款 `lease`

与房源一对一，记录这套房以什么条件出租。

### 租期和约定

| 字段 | 中文名 |
|---|---|
| `available_from` | 可入住日期 |
| `min_lease_months` | 最短租期 |
| `pets_allowed` | 可养宠物 |
| `residence_permit` | 可办居住证 |

### 费用

| 字段 | 中文名 | 说明 |
|---|---|---|
| `monthly_rent` | 月租 | |
| `deposit_amount` | 押金 | 金额；录入时可填“押几个月”，由应用换算 |
| `pay_cycle_months` | 付款周期 | 每次付几个月；`0` 表示按日付。见“付款周期的叫法” |
| `agent_fee` | 中介费 | 一次性 |
| `service_fee_monthly` | 服务费或管理费 | 每月 |
| `property_fee_monthly` | 物业费 | 每月 |
| `heating_fee_yearly` | 取暖费 | 每年 |
| `internet_fee_monthly` | 网费 | 每月 |
| `utility_type` | 水电性质 | `residential` 民用 / `commercial` 商用 |
| `electricity_price` | 电价 | 每度 |
| `water_price` | 水价 | 每吨 |
| `gas_price` | 燃气价 | 每立方米 |
| `other_items` | 其他费用 | 列表，每项有名称、金额、周期（`once` 一次性 / `monthly` 每月 / `yearly` 每年） |

### 付款周期的叫法

界面和 MCP 输出付款周期时用叫法，不直接写月数：

| `pay_cycle_months` | 叫法 |
|---|---|
| `0` | 日付 |
| `1` | 月付 |
| `3` | 季付 |
| `6` | 半年付 |
| `12` | 年付 |
| 其他 | 写成“N 个月一付”，例如“2 个月一付” |

录入时从这五种叫法里选，也可以直接填月数。文件导入时这个字段既可以写月数，也可以写叫法。

### 两个汇总数字

**月均总成本** `monthly_total`：

```
月租
+ 服务费 + 物业费 + 网费 + 其他每月费用
+ (取暖费 + 其他每年费用) ÷ 12
+ (中介费 + 其他一次性费用) ÷ 租期月数
+ 水电燃气估算
```

- 租期月数取项目的 `lease_months`。
- 水电燃气估算 = 各项单价 × 项目的每人每月用量默认值 × 项目的居住者人数。
- 押金不计入成本。
- 其他费用按各自的周期分别归入“其他每月费用”“其他每年费用”“其他一次性费用”。

**入住首付** `move_in_cost`：

```
押金 + 月租 × 付款周期 + 首期随租金预付的每月费用 + 中介费 + 其他一次性费用
```

- 首期随租金预付的每月费用 = (服务费 + 物业费 + 网费 + 其他每月费用) × 付款周期。
- 日付时首期按一天算：首期租金和首期预付的每月费用各取月额 ÷ 30。

任何一项为空值时，汇总数字仍然算出，但带上“不含”清单，例如“不含电费（电价未知）”。界面和 MCP 输出这两个数字时必须同时给出这份清单。

- 费用填 0 表示确认没有这项费用，不进入“不含”清单；`other_items` 填空列表表示确认没有其他费用。
- 付款周期未知时，首期租金和首期预付的每月费用进入“不含”清单。
- 项目里没有居住者时不估算水电燃气，并在“不含”清单里说明。
- 汇总数字的主要部分已知时才给出数字、用于判断条件和排序：月均总成本要求月租已知，入住首付要求月租、押金和付款周期都已知。主要部分未知时，这个汇总数字写成“未知”，并说明还缺哪几项，不写成 0 元或只含零星几项的合计。

## 字段出处 `field_claim`

关键字段的每一个说法单独成一条记录。

| 字段 | 说明 |
|---|---|
| `listing_id`、`field_key` | 哪套房的哪个字段 |
| `value` | 取值 |
| `origin` | `source_record` 来源记录 / `viewing` 看房 / `user` 用户录入 / `ai` AI 录入 |
| `source_record_id`、`viewing_id` | 关联的来源记录或看房记录 |
| `stated_by` | 说这话的联系人，可空 |
| `stated_at` | 说的时间；出自来源记录的说法取该来源记录的收集时间 |
| `verified` | 是否经本人核实 |

关键字段包括：`lease` 的全部字段、`area_sqm`、`room_area_sqm`、`landlord_type`、`room_kind`、`floor`、`building`、`unit`、`room_no`。

规则：

- 房源上显示的当前值按以下顺序选取：经本人核实的最新一条，其次是最新的一条。
- 同一字段存在取值不同的说法时，界面标出“说法不一致”，并列出每一条。
- `verified` 只能由用户在应用界面里设置。

## 来源记录 `source_record`

| 字段 | 说明 |
|---|---|
| `listing_id` | 所属房源 |
| `origin` | `data_source` 数据源 / `manual` 手动 / `ai` AI / `file_import` 文件导入 |
| `data_source_id` | 数据源标识，可空 |
| `platform` | 平台名称，文本 |
| `url` | 原始链接 |
| `platform_item_id` | 平台上的房源编号 |
| `captured_at` | 收集时间 |
| `published_at` | 平台上的发布时间，可空 |
| `raw_text` | 原文 |
| `raw_payload` | 数据源返回的原始内容，JSON |
| `normalized` | 这条来源当时对应出的标准字段，JSON |
| `publisher_contact_id` | 发布者 |

来源记录写入后不修改。

## 联系人 `contact`

| 字段 | 说明 |
|---|---|
| `name` | 称呼 |
| `role` | `owner` 房东 / `agent` 中介 / `sublessor` 二房东 / `steward` 公寓管家 / `subletter` 转租人 / `roommate` 室友 |
| `phone`、`wechat` | 联系方式 |
| `company` | 所属公司或门店 |
| `platform_account` | 平台账号 |
| `notes` | 备注 |

联系人与房源是多对多关系，每一对关联记为一条 `listing_contact`：

| 字段 | 说明 |
|---|---|
| `listing_id` | 房源 |
| `contact_id` | 联系人 |

## 看房记录 `viewing`

| 字段 | 说明 |
|---|---|
| `listing_id` | 房源 |
| `scheduled_at` | 约定时间 |
| `visited_at` | 实际看房时间 |
| `mode` | `onsite` 实地 / `video` 视频 |
| `contact_id` | 带看的人 |
| `notes` | 笔记 |
| 附件 | 照片、录音等 |

看房时确认的事实写成 `origin = viewing` 的字段出处，并更新对应的风险项。

## 风险项 `risk_check`

每套房源对清单中的每一项有一条记录。

| 字段 | 说明 |
|---|---|
| `listing_id`、`item_key` | 哪套房的哪一项 |
| `state` | `unknown` 还不知道 / `ok` 确认没问题 / `problem` 有问题 |
| `note` | 备注 |

风险清单：

| `item_key` | 内容 | 适用范围 |
|---|---|---|
| `landlord_identity` | 出租方是不是房东本人，能否出示证明 | 全部 |
| `sublease_consent` | 原房东是否知情并同意转租 | 二房东、转租 |
| `partition` | 是否隔断房 | 全部 |
| `commercial_utility` | 是否商住、商水商电 | 全部 |
| `early_termination` | 提前退租怎么算 | 全部 |
| `deposit_refund` | 押金退还条件 | 全部 |
| `rent_increase` | 租期内是否会涨价 | 全部 |
| `repair_duty` | 维修由谁负责 | 全部 |
| `payment_loan` | 付款是否绑定贷款 | 品牌公寓 |
| `roommates` | 室友人数和情况是否清楚 | 合租 |
| `bathroom_sharing` | 几个人共用卫生间 | 合租 |
| `lighting` | 采光 | 全部 |
| `noise` | 噪音、是否临街、隔音 | 全部 |
| `damp` | 潮湿、霉味 | 全部 |
| `price_anomaly` | 价格是否明显低于同小区 | 全部 |
| `photo_mismatch` | 图片与实地是否一致 | 全部 |
| `bait_listing` | 实际带看的是否就是发布的这一套 | 全部 |

不适用的项不生成记录。每一项配有一句默认提问，用于生成“要问的问题”清单。

## 通勤结果 `commute_result`

| 字段 | 说明 |
|---|---|
| `listing_id`、`resident_id`、`destination_index` | 哪套房到哪位居住者的哪个目的地 |
| `mode` | 出行方式 |
| `minutes`、`distance_m` | 时长和距离 |
| `origin` | `manual` 手动填写 / `map` 地图服务计算 |
| `computed_at` | 计算时间 |

## 附件 `attachment`

文件保存在应用数据目录下，按内容哈希存放，内容相同的文件只存一份。

| 字段 | 说明 |
|---|---|
| `owner_entity`、`owner_id` | 附件挂在哪条记录上：`source_record`、`viewing` 或 `listing` |
| `path` | 相对于应用数据目录的路径；文件还没有保存到本地时为空 |
| `content_hash` | 文件内容的 SHA-256 |
| `media_type` | 文件类型 |
| `original_name` | 原始文件名 |
| `source_url` | 图片在平台上的原始网址 |
| `caption` | 说明 |
| `room` | 图片拍的是哪里：`living_room` 客厅 / `bedroom` 卧室 / `kitchen` 厨房 / `bathroom` 卫生间 / `balcony` 阳台 / `exterior` 外观 / `floor_plan` 户型图 / `other` 其他 |
| `is_cover` | 是不是房源的封面 |

### 房源图片

房源的图片就是它名下类型为图片的附件，按来历分两类：

- **平台上的图片**：挂在来源记录上（`owner_entity = source_record`）。房源草稿和标准交换格式里的 `images` 是图片网址，入库时每个网址登记一条附件，`source_url` 记原始网址；应用随后把图片下载保存到本地，保存成功后填上 `path`、`content_hash` 和 `media_type`。下载不成功的保留网址，`path` 为空，界面标出“未保存到本地”，可以重试。同一套房源里同一个网址只登记一次。图片的时间取来源记录的收集时间。
- **自己加的图片**：挂在房源上（`owner_entity = listing`），或者关联到某次看房记录（`owner_entity = viewing`），两者可以互相改。图片的时间取添加的时间。

每张图片可以写说明、标注房间。一套房源至多一张封面；没有设置封面时，取第一张已保存到本地的图片（平台上的在前，自己加的在后）。

下载平台图片的规则：

- 只下载房源草稿和来源记录里给出的图片网址，只用 `http` 和 `https`，不访问本机和内网地址，跳转至多三次并逐次检查。
- 单张不超过 15 MB；内容按文件开头的特征判断是不是 JPEG、PNG、GIF 或 WebP，不是的不保存。下载到的内容只作为图片保存和显示。
- 一套草稿至多带 40 张图片。

## 修改历史 `change_log`

所有实体的每次修改都记一条。

| 字段 | 说明 |
|---|---|
| `entity`、`entity_id`、`field` | 改了什么 |
| `old_value`、`new_value` | 改动前后的值 |
| `actor` | `user` 用户 / `ai:<客户端名>` 通过 MCP 的 AI / `builtin_ai` 内置 AI / `data_source:<标识>` 数据源 |
| `batch_id` | 同一次操作产生的多条修改共用一个批次号 |
| `at` | 时间 |
| `undo_of` | 这一批是对哪个批次的撤销，可空 |
| `project_id`、`listing_id` | 这条修改所属的项目和房源，用于按项目或房源查看历史，可空 |

- 新建一条记录时记一条 `field = *` 的修改，`new_value` 是整条记录。
- 删除是把 `deleted_at` 从空改为删除时间。
- 撤销以批次为单位。

## 进度状态

| 状态 | 中文 |
|---|---|
| `candidate` | 候选 |
| `interested` | 感兴趣 |
| `contacted` | 已联系 |
| `scheduled` | 已约看 |
| `viewed` | 已看 |
| `shortlisted` | 入围 |
| `rejected` | 淘汰 |
| `signed` | 签约 |

状态之间可以任意切换。切换到淘汰时必须填写原因。

## 搜索候选

数据源搜索返回的结果只保存在内存和临时缓存里，关闭搜索后清除。用户收藏一条候选时，居见创建一条房源、一条来源记录，以及关键字段对应的字段出处。

## 房源的整理

从任何渠道进来的房源都经过同一条处理流程。

```
手动填写 ┐
粘贴文字 ┤
文件导入 ┼→ 房源草稿 → 规范化 → 认小区 → 判断是否同一套 → 入库或合并 → 条件检查
数据源   ┤
AI 整理  ┘
```

### 统一入口

五种来源都先转成房源草稿。草稿的字段名与本文的模型一致，后续步骤只处理草稿。

### 规范化

- 金额换算成分，面积换算成平方米。
- 文字说法换成标准取值，例如“南北通透”对应 `orientation = ns`，“押一付三”对应一个月押金和 3 个月的付款周期，“两室一厅一卫”对应户型的三个数字。
- 无法换算的内容保留在来源记录的原文里，对应字段留空。
- 文本字段去除首尾空白并限制长度。

### 认小区

把草稿里的小区对应到已有的小区记录，按以下顺序判断：

1. 名称和区县完全相同。
2. 名称规整后相同。规整指去掉“小区”“花园”“苑”等通用后缀和“一期”“南区”等分区字样，并统一全角半角。
3. 名称与已有小区的别名相同。
4. 双方都有坐标且相距不超过 200 米，同时名称相似。

第 1、3 种情况直接对应。第 2、4 种情况由用户确认，确认后把新的叫法记入该小区的别名。都不符合时新建小区。

### 判断是否同一套

居见对新草稿和项目内已有房源逐对比较，按证据强弱分三档。

| 档位 | 证据 | 处理 |
|---|---|---|
| 确定 | 平台和平台房源编号相同；或小区、楼栋、单元、房号全部相同，合租时出租的房间也相同 | 直接并入已有房源，新增一条来源记录 |
| 很可能 | 同一小区，面积相差不超过 2 平方米，楼层相同，月租相差不超过 10% | 提示“可能是同一套”，列出依据 |
| 有迹象 | 同一小区，并且满足以下之一：发布者的电话或平台账号相同且户型相同；图片中有相同的照片；描述文字高度相似 | 提示“可能是同一套”，列出依据 |

- 提示里写明判断依据，例如“同小区、面积都是 78 平方米、都在 5 楼、月租相差 3%”。
- 整租与合租单间不视为同一套；同一套房里的不同房间是不同的房源。
- 两套都按间出租时，面积比较的是出租房间面积；房间类型不同，或出租房间面积相差超过 2 平方米的，不视为同一套。
- 楼栋、单元、房号比较时忽略“号”“栋”“单元”“室”等字样和空白。
- 用户可以对一对房源选择“不是同一套”，之后不再提示。这一对记为一条 `distinct_pair`，字段为 `listing_a_id`、`listing_b_id`。
- 图片是否相同通过感知哈希比较，文字相似度按字符片段的重合比例计算。

### 合并

除“确定”档以外，合并由用户确认后执行。合并后：

- 保留双方全部的来源记录、字段出处、联系人、看房记录、附件和图片。双方都设了封面时，保留留下的那套的封面。
- 各字段的当前值按“字段出处”一节的规则选取，取值不同的字段标出“说法不一致”。
- 风险项取更严重的状态：有问题优先于确认没问题，确认没问题优先于还不知道；备注合并保留。
- 合并可以在修改历史里撤销。

### 条件检查

入库或合并后，居见重新计算该房源的月均总成本和入住首付，并对每位居住者的硬性条件给出四种结论之一：满足、按已知信息满足、不满足、无法判断。

- 条件针对的字段未知时，结果是无法判断。
- 针对月均总成本或入住首付的条件：
  - 主要部分未知时无法判断；但条件是“不超过”且已知部分已经超出时，结果是不满足。
  - 主要部分已知、“不含”清单为空时，按合计正常判断。
  - 主要部分已知、“不含”清单不为空时，已知的合计只是实际数字的下限。条件是“不超过”时：已知部分已经超出即不满足，否则是**按已知信息满足**，表示还有费用未知、补齐后可能不满足。其他比较方式只在下限足以下结论时给出满足或不满足，否则无法判断。
- 针对通勤时长的条件：该居住者的每个目的地都要满足；有目的地不满足即不满足，否则有目的地的时长未知即无法判断。
- 几条结论合在一起（一位居住者的全部硬性条件，或一套房源对全部居住者）：有一条不满足即不满足，否则有一条无法判断即无法判断，否则有一条按已知信息满足即按已知信息满足。
- 界面和 MCP 输出结论时，“按已知信息满足”与“满足”用不同的文字，界面上还用不同的颜色。

## 对比

并排对比按五个维度给出结论，不合成总分。

| 维度 | 依据 | 排序方式 |
|---|---|---|
| 通勤 | 每位居住者的通勤结果 | 每位居住者分别按到各目的地的单程时长之和排 |
| 成本 | 月均总成本、入住首付 | 按月均总成本排 |
| 房屋条件 | 房屋字段、`condition_rating` | 有评分时按评分排，否则只列事实 |
| 小区环境 | 小区字段、`user_rating` | 有评分时按评分排，否则只列事实 |
| 风险 | 风险项 | 按“有问题”的数量排，其次按“还不知道”的数量 |

硬性条件单独展示：每位居住者的每条硬性条件，对每套房给出满足、按已知信息满足、不满足或无法判断。

对比表里一行算作“有差异”的口径：至少两套房源在这一行的取值已知，并且取值不同。未知和不适用的单元格不参与比较。

用户为偏好设置了权重后，可以查看每位居住者的加权排名：得分是已满足（含按已知信息满足）的偏好的权重之和占全部偏好权重之和的比例，无法判断的偏好不得分。加权排名标注为参考，不替代分维度结论。

各维度里无法排序的房源（时长、月租或评分未知）排在最后，不给名次；数值相同的并列。

## 标准交换格式

用于文件导入和导出。JSON 文件的结构：

```json
{
  "jujian_format": 1,
  "listings": [
    {
      "title": "某某小区 两室一厅 朝南",
      "rental_type": "whole",
      "landlord_type": "agent",
      "community": { "name": "某某小区", "district_name": "浦东新区" },
      "bedrooms": 2,
      "living_rooms": 1,
      "bathrooms": 1,
      "area_sqm": 78,
      "floor": 5,
      "total_floors": 6,
      "elevator": false,
      "orientation": "s",
      "facilities": ["ac", "washer", "fridge"],
      "lease": {
        "available_from": "2027-01-10",
        "monthly_rent": 650000,
        "deposit_amount": 650000,
        "pay_cycle_months": 3,
        "agent_fee": 325000
      },
      "source": {
        "platform": "示例平台",
        "url": "https://example.com/listing/123",
        "captured_at": "2026-12-21T08:00:00Z",
        "raw_text": "原文……"
      },
      "images": ["https://example.com/img/1.jpg"]
    }
  ]
}
```

- 字段名与本文的模型一致，未知的字段省略。
- 也支持 CSV：第一行是字段名，租赁条款、小区和来源的字段写成 `lease.monthly_rent`、`community.name`、`source.url` 的形式，`facilities` 和 `tags` 用分号分隔，`other_items` 写成 JSON 文本。
- 有固定取值的字段既可以写代码里的取值，也可以写中文名，例如 `orientation` 写 `ns` 或“南北通透”。
- 没有标题的记录用小区名称和户型生成标题。无法识别的内容留空，并在导入预览里逐条提示。
- `images` 是图片网址的列表。导入时按“房源图片”一节登记并下载保存；导出 JSON 时带上房源图片的原始网址，自己加的图片没有网址，不在其中。CSV 不含图片。
- 导入时每条记录创建房源和一条 `origin = file_import` 的来源记录。
