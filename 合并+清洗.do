****************************************************
* CHARLS 2021：13库合并，保留Demographics全部个人
****************************************************

clear all
set more off
set maxvar 20000

* 1. 设置路径
cd "E:\1课程\长寿时代与财富管理\2021CHARLS\1数据\CHARLS-W6-2021"

local out "E:\1课程\长寿时代与财富管理\2021CHARLS\1数据"
capture mkdir "`out'"

* 2. 合并个人层面数据库（1:1）
use Demographics.dta, clear
isid ID
local N = _N

merge 1:1 ID using Cognition_Depression.dta, keep(master match) nogen
merge 1:1 ID using Health_Care_Insurance.dta, keep(master match) nogen
merge 1:1 ID using Health_Status_and_Functioning.dta, keep(master match) nogen
merge 1:1 ID using Individual_INC_Assets.dta, keep(master match) nogen
merge 1:1 ID using Informant.dta, keep(master match) nogen
merge 1:1 ID using Pension.dta, keep(master match) nogen
merge 1:1 ID using Work_Retirement.dta, keep(master match) nogen
merge 1:1 ID using Housing_Observation.dta, keep(master match) nogen

* 3. 合并家庭层面数据库（m:1，若某库非家庭唯一需先聚合成家庭层）
merge m:1 householdID using Family_Transfer.dta, keep(master match) nogen
merge m:1 householdID using Family_Information.dta, keep(master match) nogen
merge m:1 householdID using Household_INC_EXP_Assets.dta, keep(master match) nogen
merge m:1 householdID using Housing.dta, keep(master match) nogen

* 4. 检查个人唯一性与样本量不变
isid ID
assert _N == `N'
order ID householdID communityID
compress

* 5. 切换到外部辅助数据目录并合并 PSU / IV / GDP
cd "`out'"

preserve
    use "PSU.dta", clear
    keep communityID province city urban_nbs
    tempfile psu
    save `psu'
restore
merge m:1 communityID using `psu', keepusing(province city urban_nbs) nogen

gen str60 prov_key = ustrtrim(province)
foreach s in "维吾尔自治区" "壮族自治区" "回族自治区" "自治区" "省" "市" {
    replace prov_key = subinstr(prov_key, "`s'", "", .)
}
replace prov_key = ustrtrim(prov_key)

* 整理并合并 IV 数据（若有多期，建议先筛选对应年份或确认 prov_key 唯一）
preserve
    use "IV.dta", clear
    gen str60 prov_key = ustrtrim(省份名称)
    foreach s in "维吾尔自治区" "壮族自治区" "回族自治区" "自治区" "省" "市" {
        replace prov_key = subinstr(prov_key, "`s'", "", .)
    }
    replace prov_key = ustrtrim(prov_key)
    destring 年份 iv1电话上一年互联网用户数 iv2邮局上一年互联网用户数, replace ignore(", ")
    rename 年份 iv_year
    rename iv1电话上一年互联网用户数 iv1
    rename iv2邮局上一年互联网用户数 iv2
    keep prov_key iv_year iv1 iv2
    tempfile iv
    save `iv'
restore
merge m:1 prov_key using `iv', keepusing(iv_year iv1 iv2) nogen

* 整理并合并 GDP 数据
preserve
    use "GDP.dta", clear
    gen str60 prov_key = ustrtrim(地区)
    foreach s in "维吾尔自治区" "壮族自治区" "回族自治区" "自治区" "省" "市" {
        replace prov_key = subinstr(prov_key, "`s'", "", .)
    }
    replace prov_key = ustrtrim(prov_key)
    destring 地区生产总值亿元 人均地区生产总值元, replace ignore(", ")
    rename 地区生产总值亿元 gdp_total
    rename 人均地区生产总值元 gdp_percapita
    keep prov_key gdp_total gdp_percapita
    tempfile gdp
    save `gdp'
restore
merge m:1 prov_key using `gdp', keepusing(gdp_total gdp_percapita) nogen

* 6. 清理临时变量、生成对数变量并保存
drop prov_key
gen ln_gdp_percapita = ln(gdp_percapita) if gdp_percapita > 0
label variable ln_gdp_percapita "人均GDP(对数)"








cd "E:\1课程\长寿时代与财富管理\2021CHARLS\1数据"


replace province = ustrtrim(province)
merge m:1 province using "移动.dta", keepusing(mobile_bs_10k)


**#1.核心解释变量：数字鸿沟
* ==========================================================


* 1. 构造 5 个单项"数字鸿沟"指标（1 = 存在该维度数字鸿沟，0 = 不存在）
* 1.1 智能手机（bd016：3为智能手机 -> 0；1或2为无智能手机/无手机 -> 1）
gen byte gap_smartphone = .
replace gap_smartphone = 0 if bd016 == 3
replace gap_smartphone = 1 if inlist(bd016, 1, 2)

* 1.2 电脑和平板（gh001_7：有金额且非缺失 -> 0；缺失或0 -> 1）
* 若严格要求剔除缺失值，可改用：gen byte gap_computer = (gh001_7 <= 0) if !missing(gh001_7)
gen byte gap_computer = .
replace gap_computer = 0 if !missing(gh001_7) & gh001_7 > 0
replace gap_computer = 1 if missing(gh001_7) | gh001_7 <= 0

* 1.3 互联网/宽带（hb042：1为是 -> 0；2为否 -> 1）
gen byte gap_internet = .
replace gap_internet = 0 if hb042 == 1
replace gap_internet = 1 if hb042 == 2

* 1.4 移动支付（da093：1为知道 -> 0；2为不知道 -> 1）
gen byte gap_pay = .
replace gap_pay = 0 if da093 == 1
replace gap_pay = 1 if da093 == 2

* 1.5 网购（da095：1为知道 -> 0；2为不知道 -> 1）
gen byte gap_shop = .
replace gap_shop = 0 if da095 == 1
replace gap_shop = 1 if da095 == 2

* 2. 合成初步数字鸿沟得分 dd（此处采用 5 项等权求和，范围为 0~5）
* 若偏好均值合成，可将 egen dd = rowtotal(...) 改为 egen dd = rowmean(...)
egen dd = rowtotal(gap_smartphone gap_computer gap_internet gap_pay gap_shop), missing

* 3. 极差标准化 [0, 1]
summarize dd, meanonly
gen Digital_divide = (dd - r(min)) / (r(max) - r(min))

* 4. 查看结果分布
sum gap_smartphone gap_computer gap_internet gap_pay gap_shop dd Digital_divide

*主成分因子分析法构建数字鸿沟
* 1. 适用性检验（KMO 与 Bartlett 球形检验）
factortest gap_smartphone gap_computer gap_internet gap_pay gap_shop
	*KMO>0.6 P=0
* 2. 采用主成分法提取因子（pcf = Principal Component Factor）
	* 先不加 factors() 选项，查看特征值（Eigenvalues）与累计解释方差
factor gap_smartphone gap_computer gap_internet gap_pay gap_shop, pcf
* 3. 预测主成分因子得分
	* 只提取 1 个综合主成分因子
factor gap_smartphone gap_computer gap_internet gap_pay gap_shop, pcf factors(1)
predict dd_pcf1, regression
* 4.  [0, 1] 极差标准化
summarize dd_pcf1, meanonly
gen Digital_divide_pcf = (dd_pcf1 - r(min)) / (r(max) - r(min))


* 1. 添加中文变量标签（Variable Labels）
label variable gap_smartphone "数字鸿沟-智能手机（1=是，0=否）"
label variable gap_computer   "数字鸿沟-电脑和平板（1=是，0=否）"
label variable gap_internet   "数字鸿沟-互联网/宽带（1=是，0=否）"
label variable gap_pay        "数字鸿沟-移动支付（1=是，0=否）"
label variable gap_shop       "数字鸿沟-网购（1=是，0=否）"
label variable dd             "数字鸿沟综合得分（极差标准化前）"
label variable Digital_divide "数字鸿沟指数（0-1极差标准化）"
label variable dd_pcf1              "数字鸿沟主成分因子得分（原始得分）"
label variable Digital_divide_pcf "数字鸿沟指数（主成分因子法+0-1极差标准化）"


**# 2.稳健性检验：构造数字鸿沟种类变量 dd_cat_integ（0~5）
* ==========================================================

* 1. 构造 5 个正向"数字融入/具备能力"二元指标（1 = 是/具备，0 = 否/不具备）
* 1.1 是否拥有智能手机（bd016：3为智能手机 -> 1；1或2 -> 0）
gen byte has_smartphone = .
replace has_smartphone = 1 if bd016 == 3
replace has_smartphone = 0 if inlist(bd016, 1, 2)

* 1.2 是否拥有电脑和平板（gh001_7：有金额且>0 -> 1；其余 -> 0）
* 若需严格剔除缺失值，可用：gen byte has_computer = (gh001_7 > 0) if !missing(gh001_7)
gen byte has_computer = 0
replace has_computer = 1 if !missing(gh001_7) & gh001_7 > 0

* 1.3 是否使用互联网/宽带（hb042：1为是 -> 1；2为否 -> 0）
gen byte has_internet = .
replace has_internet = 1 if hb042 == 1
replace has_internet = 0 if hb042 == 2

* 1.4 是否使用移动支付（da093：1为知道 -> 1；2为不知道 -> 0）
gen byte has_pay = .
replace has_pay = 1 if da093 == 1
replace has_pay = 0 if da093 == 2

* 1.5 是否进行网购（da095：1为知道 -> 1；2为不知道/否 -> 0）
gen byte has_shop = .
replace has_shop = 1 if da095 == 1
replace has_shop = 0 if da095 == 2

* 2. 5 项相加合成有序种类变量（0 = 鸿沟最重，5 = 完全融入）
egen byte dd_cat_integ = rowtotal(has_smartphone has_computer has_internet has_pay has_shop), missing

* 3. 添加中文变量标签与取值标签
label variable dd_cat_integ "数字鸿沟种类变量（0=鸿沟最重，5=完全融入）"

**# 3.被解释变量

*1.家庭总收入
*家庭总收入=工资收入+农业收入+个体经营收入+财产收入+转移收入

*1.1工资收入
	* 若最小值小于 0，先将负数替换为缺失值
foreach v of varlist ga002_1_ - ga002_11_ {
    replace `v' = . if `v' < 0
}
	* 对 ga002_1_ 到 ga002_11_ 横向求和（缺失值自动按 0 处理）
egen double hh_wage_income = rowtotal(ga002_1_ - ga002_11_)

label variable hh_wage_income "家庭年工资总收入"

*1.2农业收入（种植业和林业收入+畜牧业和水产业收入）
foreach v in gb004_1 gb004_2 gb005_1 gb005_2 {
    replace `v' = 0 if missing(`v')
    replace `v' = 0 if `v' < 0
}
gen double hh_agri_income = gb004_1 - gb004_2 + gb005_1 - gb005_2
label variable hh_agri_income "家庭农业收入"

*1.3个体经营收入
foreach v in gc004_1 gc004_2 {
    replace `v' = 0 if missing(`v')
    replace `v' = 0 if `v' < 0
}
gen double hh_busi_income = gc004_1 - gc004_2
label variable hh_busi_income "家庭个体经营收入"

*1.4 财产收入
	*财产收入=土地出租收入+其他资产出租收入+已有房产出租收入*12+新增房产出租收入*12
	* 清理原始变量中的缺失值与负数编码（统一按 0 处理）
foreach v of varlist gf021_1_ - gf021_4_ gf025_1 ha014_1_ - ha014_3_ ha046_1_ - ha046_3_ {
    replace `v' = 0 if missing(`v') | `v' < 0
}
*1.4.1土地出租收入：gf021_1_ ~ gf021_4_ 求和
egen double land_rent_inc = rowtotal(gf021_1_ - gf021_4_)

* 1.4.2其他资产出租收入：gf025_1 
gen double other_asset_inc = gf025_1

* 1.4.3已有房产出租收入：(ha014_1_ ~ ha014_3_ 求和) * 12
egen double existing_house_rent_inc = rowtotal(ha014_1_ - ha014_3_)
replace existing_house_rent_inc = existing_house_rent_inc * 12

*1.4.4新增房产出租收入：(ha046_1_ ~ ha046_3_ 求和) * 12
egen double new_house_rent_inc = rowtotal(ha046_1_ - ha046_3_)
replace new_house_rent_inc = new_house_rent_inc * 12

gen double hh_property_income = land_rent_inc + other_asset_inc+existing_house_rent_inc + new_house_rent_inc

label variable land_rent_inc           "土地出租收入"
label variable other_asset_inc         "其他资产出租收入"
label variable existing_house_rent_inc "已有房产出租收入"
label variable new_house_rent_inc      "新增房产出租收入"
label variable hh_property_income      "家庭财产性收入"
* 1.5 转移收入
foreach v of varlist gj008_1 - gj008_15 gd003_1 - gd003_5 gd004_1 - gd004_7 gd006 gd008 {
    replace `v' = 0 if missing(`v') | `v' < 0
}
* 1.5.1 计算个人层面转移收入（gj008_1 ~ gj008_15 行内加总后，按家庭汇总求和）
egen double _ind_transfer_row = rowtotal(gj008_1 - gj008_15)
bysort householdID: egen double ind_transfer_inc = total(_ind_transfer_row)
* 1.5.2 计算家庭层面转移收入（gd003_1~5、gd004_1~7、gd006、gd008 行内加总后，按家庭取均值防重复累加）
egen double _hh_level_row = rowtotal(gd003_1 - gd003_5 gd004_1 - gd004_7 gd006 gd008)
bysort householdID: egen double hh_level_transfer_inc = mean(_hh_level_row)
* 1.5.3 家庭转移收入总计
gen double hh_transfer_income = ind_transfer_inc + hh_level_transfer_inc
label variable ind_transfer_inc      "个人层面转移收入合计"
label variable hh_level_transfer_inc "家庭层面转移收入合计"
label variable hh_transfer_income    "家庭转移收入总计"
* 清理临时变量
drop _ind_transfer_row _hh_level_row


* 计算家庭总收入
gen double hh_total_income = hh_wage_income + hh_agri_income + hh_busi_income +hh_property_income+ hh_transfer_income

label variable hh_total_income "家庭总收入"

*2.家庭流动性金融资产
foreach v in gm001 gm002 gm003 {
    replace `v' = 0 if missing(`v') | `v' < 0
}
gen double _ind_liq_asset = gm001 + gm002 + gm003
bysort householdID: egen double hh_liq_fin_asset = total(_ind_liq_asset)

label variable hh_liq_fin_asset "家庭流动性金融资产"

*3.家庭预期支出

foreach v of varlist ge005 ge007 ge008 ge009 ge010_1 - ge010_7 ge012_1 - ge012_22 ge014 {
    replace `v' = 0 if missing(`v') | `v' < 0
}
* 3.1 计算家庭年度日常消费支出 C（行内年化加总后，按 householdID 去重取均值）

gen double _weekly_exp = ge005 + ge007 + ge008 + ge009
egen double _monthly_exp = rowtotal(ge010_1 - ge010_7)
egen double _annual_other_exp = rowtotal(ge012_1 - ge012_22)

gen double _c_row = 52 * _weekly_exp + 12 * _monthly_exp + _annual_other_exp + ge014
bysort householdID: egen double hh_daily_cons = mean(_c_row)

* 3.2 计算家庭年度按揭房贷支出 M
replace ha051 = 0 if missing(ha051) | ha051 < 0
gen double _m_row = ha051 * 1000 * 12
bysort householdID: egen double hh_mortgage_exp = mean(_m_row)

* 3.3 计算家庭预期支出 EE = C + M
gen double hh_expected_exp = hh_daily_cons + hh_mortgage_exp

label variable hh_daily_cons   "家庭年度日常消费支出 C"
label variable hh_mortgage_exp "家庭年度按揭房贷支出 M"
label variable hh_expected_exp  "家庭预期支出"

*4.家庭非预期支出

* 4.1 定义涉及的实际金额变量列表
local u3_vars cf002_1_1_ - cf002_1_4_ cf002_2_1_ - cf002_2_4_ ///
              cf004_1_1_ - cf004_1_10_ cf004_2_1_ - cf004_2_10_ ///
              cf006_1 cf006_2 cf009 cf011 ge012_17


foreach v of varlist ge012_7 ge012_5 `u3_vars' {
    replace `v' = 0 if missing(`v') | `v' < 0
}

* 4.2计算 U1、U2、U3 并按 householdID 去重取均值（确保同一家庭各行一致，避免成员行重复累加）
bysort householdID: egen double hh_u1_medical = mean(ge012_7)
bysort householdID: egen double hh_u2_repair  = mean(ge012_5)

egen double _u3_row = rowtotal(`u3_vars')
bysort householdID: egen double hh_u3_transfer = mean(_u3_row)

* 4. 3计算家庭非预期支出 UE = U1 + U2 + U3
gen double hh_unexpected_exp = hh_u1_medical + hh_u2_repair + hh_u3_transfer

label variable hh_u1_medical    "突发性医疗支出 U1"
label variable hh_u2_repair     "家庭耐用品维修支出 U2"
label variable hh_u3_transfer   "家庭转移性支出 U3"
label variable hh_unexpected_exp "家庭非预期支出"

**# 金融脆弱性
*财务保证金
gen double hh_fm=hh_total_income+ hh_liq_fin_asset- hh_expected_exp- hh_unexpected_exp

*构造家庭金融脆弱性变量 Vulnerability_i（FM < 0 为 1，FM >= 0 为 0）
gen byte Vulnerability = .
replace Vulnerability = 1 if hh_fm < 0 & !missing(hh_fm)
replace Vulnerability = 0 if hh_fm >= 0 & !missing(hh_fm)

label variable hh_fm           "家庭财务保证金 "
label variable Vulnerability "家庭金融脆弱性"

**# 稳健性检验：替换被解释变量（1 = 处于金融脆弱性状态，0 = 否则）

* 1. 3 个月总支出（年化预期支出 + 年化非预期支出的 1/4）
gen double hh_3m_tot_exp = (hh_expected_exp + hh_unexpected_exp) / 4

* 2. 流动性资产 <= 3 个月总支出时赋值为 1（金融脆弱），否则为 0；任一输入缺失则保持缺失值（.）
gen byte hh_vuln_es = .
replace hh_vuln_es = 1 if hh_liq_fin_asset <= hh_3m_tot_exp & !missing(hh_liq_fin_asset, hh_3m_tot_exp)
replace hh_vuln_es = 0 if hh_liq_fin_asset >  hh_3m_tot_exp & !missing(hh_liq_fin_asset, hh_3m_tot_exp)

label variable hh_3m_tot_exp "家庭3个月总支出"
label variable hh_vuln_es    "家庭金融脆弱性（1=不能覆盖）"



**# 机制变量

* 1社会网络
egen sn_gift_banquet    = rowtotal(cf009 cf007), missing
gen ln_sn_gift_banquet  = ln(1 + sn_gift_banquet)

label variable sn_gift_banquet    "家庭年度礼金与宴席总支出"
label variable ln_sn_gift_banquet "社会网络1 家庭年度礼金与宴席总支出(对数)"

* 1.2 社交活动参与数量（DA088_s1~s7 编码分别为 1~7，未参加为 0）
forvalues i = 1/7 {
    gen byte __soc`i' = .
    replace __soc`i' = 0 if da088_s`i' == 0
    replace __soc`i' = 1 if da088_s`i' == `i'
}

egen sn_activity_count = rowtotal(__soc1-__soc7)
egen __soc_valid       = rownonmiss(__soc1-__soc7)

replace sn_activity_count = 0 if da088_s8 == 8
replace sn_activity_count = . if __soc_valid < 7 & da088_s8 != 8

label variable sn_activity_count "社会网络2 社交活动参与数量(0-7)"
drop __soc1-__soc7 __soc_valid

****************************************************
* 2. 金融排斥机制变量（先个人识别，再家庭汇总，含商业保险）
****************************************************

* 2.1 个人层面 11 类金融产品识别（1=有，0=无）
gen byte __acc_deposit   = (gm003 > 0) if gm003 >= 0 & !missing(gm003)
gen byte __acc_bond      = (gm004 == 1) if inlist(gm004,1,2)
gen byte __acc_stock     = (gm006 == 1) if inlist(gm006,1,2)
gen byte __acc_fund      = (gm008 == 1) if inlist(gm008,1,2)
gen byte __acc_other     = (gm010 == 1) if inlist(gm010,1,2)
gen byte __acc_offbook   = (gm013 == 1) if inlist(gm013,1,2)
gen byte __acc_comhealth = (ea004 == 1) if inlist(ea004,1,2)
gen byte __acc_life      = (fn020 == 1) if inlist(fn020,1,2)
gen byte __acc_loan      = (gm023 > 0) if gm023 >= 0 & !missing(gm023)
gen byte __acc_credit    = (gm024 > 0) if gm024 >= 0 & !missing(gm024)
gen byte __acc_mortgage  = (ha048 == 1) if inlist(ha048,1,2)

* 2.2 汇总至家庭层面（均设为 byte 型 0/1 变量）
bys householdID: gen __hh_n = _N

local accounts deposit bond stock fund other offbook comhealth life loan credit
foreach v of local accounts {
    bys householdID: egen byte hh_acc_`v' = max(__acc_`v')
    bys householdID: egen __n_`v'         = count(__acc_`v')
    replace hh_acc_`v' = . if hh_acc_`v' == 0 & __n_`v' < __hh_n
}
bys householdID: egen byte hh_acc_mortgage = max(__acc_mortgage)

* 2.3 构造金融排斥指标（0/1变量：1=受到金融排斥，0=未受金融排斥）
egen __known_all = rownonmiss(hh_acc_deposit hh_acc_bond hh_acc_stock hh_acc_fund ///
    hh_acc_other hh_acc_offbook hh_acc_comhealth hh_acc_life hh_acc_loan hh_acc_credit)
egen __any_all   = rowmax(hh_acc_deposit hh_acc_bond hh_acc_stock hh_acc_fund ///
    hh_acc_other hh_acc_offbook hh_acc_comhealth hh_acc_life hh_acc_loan hh_acc_credit hh_acc_mortgage)

gen byte financial_exclusion = .
replace financial_exclusion = 0 if __any_all == 1
replace financial_exclusion = 1 if __any_all == 0 & __known_all == 10 & hh_acc_mortgage != 1

label variable financial_exclusion "家庭金融排斥(1=受排斥,0=未受排斥)"

drop __acc_* __n_* __hh_n __known_all __any_all

****************************************************
* 3. 商业保险参与机制变量（0/1变量：1=参加，0=未参加）
****************************************************

gen byte hh_commercial_ins = hh_acc_comhealth

gen byte hh_commercial_ins_any = .
replace hh_commercial_ins_any = 1 if hh_acc_comhealth == 1 | hh_acc_life == 1
replace hh_commercial_ins_any = 0 if hh_acc_comhealth == 0 & hh_acc_life == 0

label variable hh_commercial_ins     "家庭商业医疗保险(1=参加,0=未参加)"
label variable hh_commercial_ins_any "家庭任意商业保险(1=参加,0=未参加)"

****************************************************
* 4. 健康风险机制变量（0/1变量：1=健康较差，0=健康较好或一般）
****************************************************

gen byte poor_health = .
replace poor_health = 1 if inlist(da001,4,5)
replace poor_health = 0 if inlist(da001,1,2,3)

label variable poor_health "代表受访者健康风险(1=自评健康较差,0=较好或一般)"









**# 控制变量

*
****************************************************
* 2. 家庭代表受访者识别
****************************************************

* 优先选择家庭受访者（xisfamilyr=1）
sort householdID ID

by householdID: gen __row = _n

by householdID: egen __family_row = ///
    min(cond(xisfamilyr==1, __row, .))

gen byte __rep = (__row==__family_row) ///
    if !missing(__family_row)

* 没有明确家庭受访者的家庭，保留第一条记录
replace __rep = (__row==1) if missing(__family_row)

****************************************************
* 3. 家庭规模及年龄结构
****************************************************

* 3.1 家庭受访者人数
bys householdID: egen hh_resp_n = count(ID)
label variable hh_resp_n "受访者人数"

* 3.2 判断家庭是否有配偶
gen byte __spouse = .
replace __spouse = 1 if inlist(xrmaritalstatus,1,2)
replace __spouse = 0 if inlist(xrmaritalstatus,3,4,5,6)

bys householdID: egen hh_spouse = max(__spouse)
label variable hh_spouse "是否有配偶(1=是,0=否)"

* 家庭核心成员人数：受访者及配偶
gen hh_core_n = hh_resp_n
replace hh_core_n = 2 if hh_spouse==1 & hh_resp_n<2

* 配偶情况无法判断时，不强行推算
replace hh_core_n = . if hh_resp_n==1 & missing(hh_spouse)
label variable hh_core_n "核心成员数(受访者及配偶)"

* 3.3 其他家庭成员人数
bys householdID: egen hh_other_n = max(xhhmembernum)
label variable hh_other_n "其他成员数"

* 家庭总人数
gen hh_size = hh_core_n + hh_other_n
label variable hh_size "家庭规模"

* 3.4 统计受访者及配偶中60岁以上人数
gen byte __resp_old = ///
    (xrage>=60) if inrange(xrage,18,110)

gen byte __resp_known = ///
    inrange(xrage,18,110)

bys householdID: egen hh_resp_60 = total(__resp_old)
bys householdID: egen hh_resp_ageknown = total(__resp_known)
label variable hh_resp_60 "受访者及配偶60岁以上人数"
label variable hh_resp_ageknown "受访者及配偶年龄有效人数"

* 3.5 其他家庭成员年龄统计
local ages
local oldvars
local childvars
local knownvars

forvalues i = 1/18 {

    local v xhhmemberage_`i'_
    local ages `ages' `v'

    gen byte __old_`i' = ///
        (`v'>=60) if inrange(`v',0,110)

    gen byte __child_`i' = ///
        (`v'<16) if inrange(`v',0,110)

    gen byte __known_`i' = ///
        inrange(`v',0,110)

    local oldvars `oldvars' __old_`i'
    local childvars `childvars' __child_`i'
    local knownvars `knownvars' __known_`i'
}

egen __other_old = rowtotal(`oldvars')
egen __other_child = rowtotal(`childvars')
egen __other_known = rowtotal(`knownvars')

* 家庭层面汇总，避免夫妻两条记录重复计算其他成员
bys householdID: egen hh_other_60 = max(__other_old)
bys householdID: egen hh_other_u16 = max(__other_child)
bys householdID: egen hh_other_ageknown = max(__other_known)

* 其他成员年龄信息不完整时，不计算年龄占比
replace hh_other_60 = . if ///
    hh_other_n>0 & hh_other_ageknown<hh_other_n

replace hh_other_u16 = . if ///
    hh_other_n>0 & hh_other_ageknown<hh_other_n

label variable hh_other_60 "其他成员60岁以上人数"
label variable hh_other_u16 "其他成员16岁以下人数"
label variable hh_other_ageknown "其他成员年龄有效人数"

* 3.6 家庭60岁及以上老人数量
gen hh_60plus_n = hh_resp_60 + hh_other_60
label variable hh_60plus_n "60岁及以上老人数量"

* 家庭16岁以下少儿数量
gen hh_under16_n = hh_other_u16
label variable hh_under16_n "16岁以下少儿数量"

* 3.7 家庭年龄结构占比
gen hh_60plus_share = hh_60plus_n/hh_size ///
    if hh_size>0

gen hh_under16_share = hh_under16_n/hh_size ///
    if hh_size>0

* 配偶年龄缺失、受访者年龄缺失或其他成员年龄不完整时设缺失
replace hh_60plus_share = . if ///
    missing(hh_size,hh_core_n,hh_other_n) | ///
    hh_core_n != hh_resp_n | ///
    hh_resp_ageknown != hh_resp_n | ///
    hh_other_ageknown < hh_other_n

replace hh_under16_share = . if ///
    missing(hh_size,hh_core_n,hh_other_n) | ///
    hh_core_n != hh_resp_n | ///
    hh_resp_ageknown != hh_resp_n | ///
    hh_other_ageknown < hh_other_n

label variable hh_60plus_share "60岁及以上老人占比"
label variable hh_under16_share "16岁以下少儿占比"

****************************************************
* 4. 家庭医疗保险
****************************************************

* EA001：社会医疗保险（1=有需缴费，2=有免缴费，3=无）
* EA004：商业医疗保险（1=有，2=无）

gen byte medical_ins = .
replace medical_ins = 1 if inlist(ea001,1,2) | ea004==1
replace medical_ins = 0 if ea001==3 & ea004==2

* 家庭受访者及配偶中至少一人有医疗保险
bys householdID: egen hh_medical_ins = max(medical_ins)

* 如果没有观察到任何参保者，但有成员保险状态未知，则保留缺失
bys householdID: egen __med_known = count(medical_ins)
replace hh_medical_ins = . if hh_medical_ins==0 & __med_known<hh_resp_n

label variable medical_ins "个人是否有医保(1=是,0=否)"
label variable hh_medical_ins "家庭是否有医保(1=是,0=否)"

****************************************************
* 5. 家庭养老保险
****************************************************

* XPensionStatus：1=在参保，2=领养老金，3=无养老保险

gen byte pension_ins = .
replace pension_ins = 1 if inlist(xpensionstatus,1,2)
replace pension_ins = 0 if xpensionstatus==3

* 家庭受访者及配偶中至少一人参加或领取养老保险
bys householdID: egen hh_pension_ins = max(pension_ins)

bys householdID: egen __pension_known = count(pension_ins)
replace hh_pension_ins = . if hh_pension_ins==0 & __pension_known<hh_resp_n

label variable pension_ins "个人是否有养老保险(1=是,0=否)"
label variable hh_pension_ins "家庭是否有养老保险(1=是,0=否)"

****************************************************
* 6. 家庭城乡居住情况
****************************************************

*psu




****************************************************
* 7. 家庭净金融资产
****************************************************

* 注意：此处计算净金融资产，不含住房、土地及耐用资产
* 金额变量中的 -1 表示不知道或拒答
foreach v in gm001 gm002 gm003 gm005 gm007 gm009 ///
    gm011 gm014 gm016 gm018 gm020 gm022 ///
    gm023 gm024 gm025 {

    replace `v' = . if `v'<0
}

* 无相应资产时赋值 0
replace gm005 = 0 if gm004==2
replace gm007 = 0 if gm006==2
replace gm009 = 0 if gm008==2
replace gm011 = 0 if gm010==2
replace gm014 = 0 if gm013==2
replace gm016 = 0 if gm015==2
replace gm018 = 0 if gm017==2
replace gm020 = 0 if gm019==2
replace gm022 = 0 if gm021==2

* 个人金融资产（不含 GM001 家庭现金）
local finvars gm002 gm003 gm005 gm007 gm009 ///
    gm011 gm014 gm016 gm018 gm020 gm022

egen __fin_missing = rowmiss(`finvars')
egen __fin_person = rowtotal(`finvars')
replace __fin_person = . if __fin_missing>0

* 个人负债
local debtvars gm023 gm024 gm025

egen __debt_missing = rowmiss(`debtvars')
egen __debt_person = rowtotal(`debtvars')
replace __debt_person = . if __debt_missing>0

* 汇总家庭受访者及配偶金融资产
bys householdID: egen hh_fin_asset = total(__fin_person)
bys householdID: egen __fin_miss = total(missing(__fin_person))
label variable hh_fin_asset "家庭非现金金融资产"

* 汇总家庭负债
bys householdID: egen hh_fin_debt = total(__debt_person)
bys householdID: egen __debt_miss = total(missing(__debt_person))
label variable hh_fin_debt "家庭金融负债"

* GM001：家庭受访者及配偶现金，只取家庭代表受访者记录
gen __cash_rep = gm001 if __rep==1
bys householdID: egen hh_cash = max(__cash_rep)
label variable hh_cash "家庭现金"

* 家庭净金融资产
gen hh_net_fin_asset = hh_cash + hh_fin_asset - hh_fin_debt

replace hh_net_fin_asset = . if ///
    missing(hh_cash) | __fin_miss>0 | __debt_miss>0

* 配偶未被调查时，无法完整汇总家庭金融资产
replace hh_net_fin_asset = . if ///
    missing(hh_core_n) | hh_core_n>hh_resp_n

label variable hh_net_fin_asset "家庭净金融资产"


****************************************************
* 9. 户主/家庭代表受访者个人特征
****************************************************

* 年龄
gen head_age = xrage
replace head_age = . if !inrange(head_age,18,110)
label variable head_age "代表受访者年龄"

* 性别（男=1，女=0）
gen head_gender = .
replace head_gender = 1 if xrgender==1
replace head_gender = 0 if xrgender==2

gen byte head_female = (head_gender==0) if !missing(head_gender)

label define sex_lbl 0 "女" 1 "男"
label values head_gender sex_lbl

label variable head_gender "代表受访者性别(1=男,0=女)"
label variable head_female "代表受访者是否女性(1=女,0=男)"

* 受教育程度
gen head_education = xredu if inrange(xredu,1,10)

label define edu_lbl ///
    1 "未受正规教育/文盲" ///
    2 "未完成小学" ///
    3 "私塾/家庭学校" ///
    4 "小学" ///
    5 "初中" ///
    6 "高中" ///
    7 "职业学校" ///
    8 "大专" ///
    9 "本科" ///
    10 "硕士"

label values head_education edu_lbl
label variable head_education "代表受访者受教育程度"

* 健康状况
gen head_health = da001 if inrange(da001,1,5)

label define health_lbl ///
    1 "很好" ///
    2 "好" ///
    3 "一般" ///
    4 "不好" ///
    5 "很不好"

label values head_health health_lbl
label variable head_health "代表受访者自评健康"

* 婚姻状况
gen head_marital = xrmaritalstatus if inrange(xrmaritalstatus,1,6)

label define marital_lbl ///
    1 "已婚同居" ///
    2 "已婚分居" ///
    3 "分居不再同居" ///
    4 "离异" ///
    5 "丧偶" ///
    6 "未婚"

label values head_marital marital_lbl
label variable head_marital "代表受访者婚姻状况"

* 是否已婚
gen byte head_married = .
replace head_married = 1 if inlist(head_marital,1,2)
replace head_married = 0 if inlist(head_marital,3,4,5,6)
label variable head_married "代表受访者是否已婚(1=是,0=否)"

* 个人保险状态
gen head_medical_ins = medical_ins
gen head_pension_ins = pension_ins

label variable head_medical_ins "代表受访者是否有医保(1=是,0=否)"
label variable head_pension_ins "代表受访者是否有养老保险(1=是,0=否)"




****************************************************
* 8. 选择家庭代表受访者，保留一户一条记录
****************************************************

keep if __rep==1
keep if head_age>=60

* 清理临时变量
drop __*


gen ln_iv1=ln(1+iv1)
gen ln_iv2=ln(1+iv2)



keep ID householdID communityID province city urban_nbs  iv1 iv2 ln_gdp_percapita Digital_divide_pcf dd_cat_integ Vulnerability hh_vuln_es ln_sn_gift_banquet sn_activity_count financial_exclusion hh_commercial_ins hh_commercial_ins_any poor_health hh_size hh_under16_n hh_60plus_share hh_under16_share hh_medical_ins hh_pension_ins hh_net_fin_asset head_age head_gender head_education head_health head_marital head_married head_medical_ins head_pension_ins ln_iv1 ln_iv2 mobile_bs_10k

*删除缺失值

egen __any_miss = rowmiss(_all)
drop if __any_miss > 0
drop __any_miss


save "`out'/CHARLS2021_merged.dta", replace
