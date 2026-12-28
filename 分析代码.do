cd "E:\1课程\长寿时代与财富管理\2021CHARLS\1数据\实证结果"

**# ======1.描述性统计========**
outreg2 using 描述性统计.doc,replace sum(log)

*被解释变量： Vulnerability 解释变量：Digital_divide_pcf 控制变量：$x 工具变量 移动电话基站数：mobile_bs_10k


**#====2.基准回归=======**
global x "head_age head_gender head_education head_health head_marital hh_size hh_60plus_share hh_under16_share hh_pension_ins urban_nbs ln_gdp"


*head_age head_gender head_education head_health head_marital
*hh_size hh_60plus_share hh_under16_share hh_pension_ins urban_nbs ln_gdp


probit Vulnerability Digital_divide_pcf ,r
est store probit1

probit Vulnerability Digital_divide_pcf head_age head_gender head_education head_health head_marital,r
est store probit2

probit Vulnerability Digital_divide_pcf head_age head_gender head_education head_health head_marital hh_size hh_60plus_share hh_under16_share hh_pension_ins,r
est store probit3

probit Vulnerability Digital_divide_pcf $x ,r
est store probit4

esttab probit1 probit2 probit3 probit4  using 基准回归分析.rtf,replace b(%10.3f) se(%10.3f) star(* 0.1  ** 0.05 *** 0.01) stats(pr2 N) nogaps

**# ====内生性处理=====** *移动电话基站数量作为工具变量


* 基准 2SLS 回归与内生性/弱工具变量检验
gen l_mo=ln(mobile_bs_10k)

ivreg2 Vulnerability (Digital_divide_pcf = l_mo $x, cluster(province) first

* ivprobit 极大似然估计
ivprobit Vulnerability (Digital_divide_pcf = l_mo) $x ,vce(cluster province)

* 查看边际效应
margins, dydx(*)




**# 稳健性检验

*1.倾向得分匹配PSM 

*按中位数划分高低数字鸿沟组
sum Digital_divide_pcf, detail
gen byte high_dd = (Digital_divide_pcf > r(p50)) if !missing(Digital_divide_pcf)

psmatch2 high_dd $x, out(Vulnerability) n(3) common ate ties
pstest $x, both graph

* 使用asdoc导出平衡性检验结果
capture which asdoc
if _rc != 0 {
    ssc install asdoc, replace
}
asdoc pstest $x, both, save(平衡性检验.rtf) replace 

*最近邻匹配1：3
psmatch2 Digital_divide_pcf $x, out(Vulnerability) n(3) common ate ties
*半径匹配（0.0001）
psmatch2 Digital_divide_pcf $x, out(Vulnerability)  common radius caliper(.0001) ate ties
*核匹配
psmatch2 Digital_divide_pcf $x, out(Vulnerability)  kernel common ate ties

*2.替换模型
logit Vulnerability Digital_divide_pcf $x ,r
est store w1

*3.替换解释变量
probit Vulnerability dd_cat_integ $x ,r
est store w2

*4.替换被解释变量
probit hh_vuln_es Digital_divide_pcf $x ,r
est store w3

esttab probit4  w1 w2 w3  using 稳健性检验.rtf,replace b(%10.3f) se(%10.3f) star(* 0.1  ** 0.05 *** 0.01) stats(N pr2) nogaps





**# =======机制检验========

*1.社会网络

reg  ln_sn_gift_banquet Digital_divide_pcf $x ,r
est store j1

reg  sn_activity_count Digital_divide_pcf $x ,r
est store j1_1

esttab probit4 j1  j1_1 using 社会网络机制检验.rtf,replace b(%10.3f) se(%10.3f) star(* 0.1  ** 0.05 *** 0.01) stats(r2) nogaps

*2.金融排斥
probit financial_exclusion  Digital_divide_pcf $x ,r
est store j2

esttab probit4 j2   using 金融排斥机制检验.rtf,replace b(%10.3f) se(%10.3f) star(* 0.1  ** 0.05 *** 0.01) stats(N pr2) nogaps

*3.自评健康
probit  poor_health  Digital_divide_pcf hh_size hh_60plus_share hh_under16_share hh_pension_ins head_age head_gender head_education head_married ln_gdp_percapita  ,r
est store j3

esttab probit4 j3   using 自评健康机制检验.rtf,replace b(%10.3f) se(%10.3f) star(* 0.1  ** 0.05 *** 0.01) stats(N pr2) nogaps


**# 异质性分析

*1.家庭是否拥有商业保险

probit Vulnerability Digital_divide_pcf $x  if hh_commercial_ins_any ==0
est store y_i1

probit Vulnerability Digital_divide_pcf $x  if hh_commercial_ins_any ==1
est store y_i2

esttab y_i1  y_i2  using 异质性分析_商业保险.rtf,replace b(%10.3f) se(%10.3f) star(* 0.1  ** 0.05 *** 0.01) stats(pr2 N) nogaps

*2.年龄异质性
*分三个年龄段  1=60-69岁（低龄老年），2=70-79岁（中龄老年），3=80岁及以上（高龄老年）
gen byte age_grp3 = .
replace age_grp3 = 1 if inrange(head_age, 60, 69)
replace age_grp3 = 2 if inrange(head_age, 70, 79)
replace age_grp3 = 3 if head_age >= 80 & !missing(head_age)

label define age3_lbl 1 "60-69岁" 2 "70-79岁" 3 "80岁及以上"
label values age_grp3 age3_lbl


global l "hh_size hh_60plus_share hh_under16_share hh_pension_ins head_gender head_education head_health head_married urban_nbs ln_gdp_percapita  "

probit Vulnerability Digital_divide_pcf $l if age_grp3 == 1, r
est store het_age1

probit Vulnerability Digital_divide_pcf $l if age_grp3 == 2, r
est store het_age2

probit Vulnerability Digital_divide_pcf $l if age_grp3 == 3, r
est store het_age3

* 3. 导出三组对比结果
esttab het_age1 het_age2 het_age3 using 异质性分析_年龄.rtf, replace ///
    b(%10.3f) se(%10.3f) star(* 0.1 ** 0.05 *** 0.01) ///
    stats(N pr2) nogaps





*3.地区异质性
* 清理省份名称空格）
gen str30 prov_clean = ustrtrim(province)

* 构造地区分类变量：1=东部，2=中部，3=西部
gen byte region_3 = .
replace region_3 = 1 if ///
    inlist(prov_clean, "北京市", "天津市", "河北省", "上海市", "江苏省") | ///
    inlist(prov_clean, "浙江省", "福建省", "山东省", "广东省", "海南省")

replace region_3 = 2 if ///
    inlist(prov_clean, "山西省", "吉林省", "黑龙江省", "安徽省", "江西省") | ///
    inlist(prov_clean, "河南省", "湖北省", "湖南省")

replace region_3 = 3 if ///
    inlist(prov_clean, "内蒙古自治区", "广西壮族自治区", "重庆市", "四川省", "贵州省") | ///
    inlist(prov_clean, "云南省", "西藏自治区", "陕西省", "甘肃省", "青海省") | ///
    inlist(prov_clean, "宁夏回族自治区", "新疆维吾尔自治区")

label define region_lbl 1 "东部" 2 "中部" 3 "西部"
label values region_3 region_lbl

* 检查各地区样本量
tab region_3, missing

* 分地区 Probit 回归
probit Vulnerability Digital_divide_pcf $x if region_3 == 1, r
est store het_east

probit Vulnerability Digital_divide_pcf $x if region_3 == 2, r
est store het_mid

probit Vulnerability Digital_divide_pcf $x if region_3 == 3, r
est store het_west

* 导出地区异质性表格
esttab het_east het_mid het_west using 异质性分析_地区.rtf, replace ///
    b(%10.3f) se(%10.3f) star(* 0.1 ** 0.05 *** 0.01) ///
    stats(N pr2) nogaps

*4.城乡异质性
global m"hh_size hh_60plus_share hh_under16_share hh_pension_ins head_age head_gender head_education head_health head_married ln_gdp_percapita "

probit Vulnerability Digital_divide_pcf $m if urban_nbs == 1, r
est store urban

* 农村样本
probit Vulnerability Digital_divide_pcf $m if urban_nbs == 0, r
est store rural


esttab urban rural using 异质性分析_城乡.rtf, replace b(%10.3f) se(%10.3f) star(* 0.1 ** 0.05 *** 0.01) stats(N pr2) nogaps












