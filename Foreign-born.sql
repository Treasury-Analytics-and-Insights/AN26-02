use idi_clean_202506

-- create some temporary tables to call later

-- the #immigration table identifies every year in which someone has migrated to New Zealand (probabilistically in 2023), 
-- and attaches basic information about age, gender, and the legal basis for presence in NZ in that first year. 
-- Not all migrants are on the spine, so some information is taken from passports. (The non-spine migrants are primarily Australian and non-birth NZ citizens).
-- In earlier years, some family groups enter the country with distinct birth years, but all mapped to the same person id. This would require detailed work by DIA to fix properly.
-- As a temporary fix, I remove any additional family members, and if there is no birth year information on the personal details table then I take the earliest birth year for the snz_uid in the journey table.

drop table if exists #immigration_ini1;

with setup as
	(select distinct snz_uid
					, year(cus_jou_actual_date) as yr
	from cus_clean.journey j
	left join [IDI_Adhoc].[clean_read_CUS].[migrant_probabilities_202506] p
	on (j.snz_cus_journey_uid = p.snz_cus_journey_uid)
	where cus_jou_direction_code = 'A'
			and (cus_ltm_final_long_term_mig_ind = 1
				or p.is_long_term_mig = 1
				or p.mean_probability >0.3
				)
	)

select	s.snz_uid
		, s.yr
		, vl.visa_category as initial_visa_cat
		, vl.visa_subcategory as initial_visa_subcat
		, row_number() over (partition by s.snz_uid order by s.yr asc) as migration_number 
into #immigration_ini1
from setup s
left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_visas] v
on (s.snz_uid = v.snz_uid and s.yr = v.yr)
left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_visa_code_lookup] vl
on (v.visa_code = vl.visa_code)

drop table if exists #immigration

select i.*
		, case when g.male is not null then g.male else setup.male end as male
		, case when g.birth_yr is not null then g.birth_yr else setup.birth_yr end as birth_yr

into #immigration 

from #immigration_ini1 i
left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_demographics] g
on (i.snz_uid=g.snz_uid)

left join
	(
	select i1.snz_uid
			, max(cus_jou_sex_snz_code) as male
			, min(cus_jou_birth_year_nbr) as birth_yr
	from #immigration_ini1 i1
	left join cus_clean.journey j
	on (i1.snz_uid = j.snz_uid)
	group by i1.snz_uid
	) setup
on (i.snz_uid = setup.snz_uid)


drop table if exists [IDI_Sandpit].[DL-MAA2013-16].[TimH_percentiles_temp]

  select distinct
  taxyr
  , 10*floor(age/10) as age_10bins
  , p01 = PERCENTILE_CONT(0.01) within group (order by marketinc_tax_calc) over (partition by taxyr,10*floor(age/10))
  , p10 = PERCENTILE_CONT(0.1) within group (order by marketinc_tax_calc) over (partition by taxyr,10*floor(age/10))
  , p20 = PERCENTILE_CONT(0.2) within group (order by marketinc_tax_calc) over (partition by taxyr,10*floor(age/10))
  , p25 = PERCENTILE_CONT(0.25) within group (order by marketinc_tax_calc) over (partition by taxyr,10*floor(age/10))
  , p30 = PERCENTILE_CONT(0.3) within group (order by marketinc_tax_calc) over (partition by taxyr,10*floor(age/10))
  , p40 = PERCENTILE_CONT(0.4) within group (order by marketinc_tax_calc) over (partition by taxyr,10*floor(age/10))
  , p50 = PERCENTILE_CONT(0.5) within group (order by marketinc_tax_calc) over (partition by taxyr,10*floor(age/10))
  , p60 = PERCENTILE_CONT(0.6) within group (order by marketinc_tax_calc) over (partition by taxyr,10*floor(age/10))
  , p70 = PERCENTILE_CONT(0.7) within group (order by marketinc_tax_calc) over (partition by taxyr,10*floor(age/10))
  , p75 = PERCENTILE_CONT(0.75) within group (order by marketinc_tax_calc) over (partition by taxyr,10*floor(age/10))
  , p80 = PERCENTILE_CONT(0.8) within group (order by marketinc_tax_calc) over (partition by taxyr,10*floor(age/10))
  , p90 = PERCENTILE_CONT(0.9) within group (order by marketinc_tax_calc) over (partition by taxyr,10*floor(age/10))
  , p99 = PERCENTILE_CONT(0.99) within group (order by marketinc_tax_calc) over (partition by taxyr,10*floor(age/10))
   
  into [IDI_Sandpit].[DL-MAA2013-16].[TimH_percentiles_temp]
  from [IDI_Sandpit].[DL-MAA2013-16].[TaxInc_2000_24_202506_SC] t
  left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_base] b
  on (t.snz_uid = b.snz_uid and b.yr+1=t.taxyr)

    
drop table if exists [IDI_Sandpit].[DL-MAA2013-16].[TimH_taxinc_percentiles]

select t.*
, case	when marketinc_tax_calc <p10 then 1
		when marketinc_tax_calc <p20 then 2
		when marketinc_tax_calc <p30 then 3
		when marketinc_tax_calc <p40 then 4
		when marketinc_tax_calc <p50 then 5
		when marketinc_tax_calc <p60 then 6
		when marketinc_tax_calc <p70 then 7
		when marketinc_tax_calc <p80 then 8
		when marketinc_tax_calc <p90 then 9
		when marketinc_tax_calc >=p90 then 10
		end as tax_decile
, case	when marketinc_tax_calc <p20 then 1
		when marketinc_tax_calc <p40 then 2
		when marketinc_tax_calc <p60 then 3
		when marketinc_tax_calc <p80 then 4
		when marketinc_tax_calc >=p80 then 5
		end as tax_quantile
, case	when marketinc_tax_calc <p25 then 1
		when marketinc_tax_calc <p50 then 2
		when marketinc_tax_calc <p75 then 3
		when marketinc_tax_calc >=p75 then 4
		end as tax_quartile
into [IDI_Sandpit].[DL-MAA2013-16].[TimH_taxinc_percentiles]
from [IDI_Sandpit].[DL-MAA2013-16].[TaxInc_2000_24_202506_SC] t
  left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_base] b
  on (t.snz_uid = b.snz_uid and b.yr+1=t.taxyr)
left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_percentiles_temp] p
on (t.taxyr = p.taxyr and p.age_10bins = 10*floor(b.age/10))

alter table [IDI_Sandpit].[DL-MAA2013-16].[TimH_taxinc_percentiles] REBUILD PARTITION = ALL WITH (DATA_COMPRESSION = PAGE)

drop table if exists [IDI_Sandpit].[DL-MAA2013-16].[TimH_percentiles_temp]


-- create basic table to insert results into

drop table if exists [IDI_Sandpit].[DL-MAA2013-16].[TimH_migrant_tax]

create table [IDI_Sandpit].[DL-MAA2013-16].[TimH_migrant_tax]
	(
	table_nbr int not null
	, var1 nvarchar(50) null
	, var1_value nvarchar(50) null
	, var2 nvarchar(50) null
	, var2_value nvarchar(50) null
	, var3 nvarchar(50) null
	, var3_value nvarchar(50) null
	, var4 nvarchar(50) null
	, var4_value nvarchar(50) null
	, measure_type1 nvarchar(50) null
	, measure1 nvarchar(50) null
	, measure_type2 nvarchar(50) null
	, measure2 nvarchar(50) null
	)

-- table 1 - tax totals by age and transcat 

delete from [IDI_Sandpit].[DL-MAA2013-16].[TimH_migrant_tax] where table_nbr=1

insert into [IDI_Sandpit].[DL-MAA2013-16].[TimH_migrant_tax]

select 1 as table_nbr
, 'yr' as var1
, convert(nvarchar,yr) as var1_value
, null as var2
, null as var2_value
, 'age_20bins' as var3
, convert(nvarchar,age) as var3_value
, 'transcat' as var4
, convert(nvarchar,transcat) as var4_value
, 'underlying count' as measure_type1
, underlying_count as measure1
, 'tax_b' as measure_type2
, case when tax is null then 0 else tax end as measure2

from
	(
	select t.yr
	, transcat
	, 20*floor(age/20) as age
	, sum(marketinc_tax_calc)/1000000000 as tax 
	, count(*) as underlying_count

	from [IDI_Sandpit].[DL-MAA2013-16].[TimH_transcat] t
	left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_transcat_code_lookup] tl
	on t.transcat_code = tl.transcat_code
	left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_base] b
	on (t.snz_uid = b.snz_uid and t.yr = b.yr)
	left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_demographics] g
	on (t.snz_uid = g.snz_uid)
	left join [IDI_Sandpit].[DL-MAA2013-16].[TaxInc_2000_24_202506_SC] i
	on (t.snz_uid = i.snz_uid and t.yr = i.taxyr-1)

	where t.transcat_code>3
	and snz_spine_ind = 1
	group by t.yr, transcat, 20*floor(age/20)
	) setup

	
--delete rows with underlying counts below minimum
delete from [IDI_Sandpit].[DL-MAA2013-16].[TimH_migrant_tax]
where table_nbr=1
and measure1<20


-- table 2 - tax paid by transcat and days in country

delete from [IDI_Sandpit].[DL-MAA2013-16].[TimH_migrant_tax] where table_nbr=2

insert into [IDI_Sandpit].[DL-MAA2013-16].[TimH_migrant_tax]

select 2 as table_nbr
, 'yr' as var1
, convert(nvarchar,yr) as var1_value
, null as var2
, null as var2_value
, 'NZ_months' as var3
, convert(nvarchar,nz_months) as var3_value
, 'transcat' as var4
, convert(nvarchar,transcat) as var4_value
, 'count' as measure_type1
, count(*) as measure1
, 'tax_b' as measure_type2
,  case when sum(marketinc_tax_calc) is null then 0 else sum(marketinc_tax_calc)/1000000000 end as measure2

from
	(
	select t.snz_uid
	, t.yr
	, transcat
	, marketinc_tax_calc
	, case when nz_presence=0 then 0 
			when days_nz=365 then 12
			else floor(days_nz/31) end as nz_months

	from [IDI_Sandpit].[DL-MAA2013-16].[TimH_transcat] t
	left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_transcat_code_lookup] tl
	on t.transcat_code = tl.transcat_code
	left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_base] b
	on (t.snz_uid = b.snz_uid and t.yr = b.yr)
	left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_NZ_presence] p
	on (t.snz_uid = p.snz_uid and t.yr = p.yr)
	left join [IDI_Sandpit].[DL-MAA2013-16].[TaxInc_2000_24_202506_SC] i
	on (t.snz_uid = i.snz_uid and t.yr = i.taxyr-1)

	where t.transcat_code>3
	) setup

group by yr, transcat, nz_months

--delete rows with underlying counts below minimum
delete from [IDI_Sandpit].[DL-MAA2013-16].[TimH_migrant_tax]
where table_nbr=2
and measure1<20

-- table 3 - basic tax totals over time 

delete from [IDI_Sandpit].[DL-MAA2013-16].[TimH_migrant_tax] where table_nbr=3

insert into [IDI_Sandpit].[DL-MAA2013-16].[TimH_migrant_tax]

select 3 as table_nbr
, 'yr' as var1
, convert(nvarchar,taxyr) as var1_value
, 'tax_b' as var2
, convert(nvarchar,marketinc_tax_b) as var2_value
, 'total_ind_tax_b' as var3
, convert(nvarchar,total_tax_b) as var3_value
, null as var4
, null as var4_value
, 'underlying_count' as measure_type1
, underlying_count as measure1
, null as measure_type2
, null as measure2

from
	(
	select taxyr
	, sum(marketinc_tax_calc)/1000000000 as marketinc_tax_b
	, sum(benefits_tax_calc+marketinc_tax_calc)/1000000000 as total_tax_b
	, count(*) as underlying_count
	from [IDI_Sandpit].[DL-MAA2013-16].[TaxInc_2000_24_202506_SC] i
	group by taxyr
	) setup

--table 4 total tax paid by visa_category for nine_twelve residents

delete from [IDI_Sandpit].[DL-MAA2013-16].[TimH_migrant_tax] where table_nbr=4

insert into [IDI_Sandpit].[DL-MAA2013-16].[TimH_migrant_tax]

select 4 as table_nbr
, 'yr' as var1
, convert(nvarchar,taxyr) as var1_value
, 'age_10bins' as var2
, convert(nvarchar,age) as var2_value
, 'visa_subcategory' as var3_value
, convert(nvarchar,visa_subcategory) as var3_value
, 'visa_category' as var4_value
, convert(nvarchar,visa_category) as var4_value
, 'underlying_count' as measure_type1
, underlying_count as measure1
, 'tax_b' as measure_type2
, case when marketinc_tax_b is null then '0' else convert(nvarchar,marketinc_tax_b) end as measure2

from
	(
	select t.yr+1 as taxyr
	, visa_subcategory
	, visa_category
	, 10*floor(age/10) as age
	, sum(marketinc_tax_calc)/1000000000 as marketinc_tax_b
	, count(*) as underlying_count
	from [IDI_Sandpit].[DL-MAA2013-16].[TimH_transcat] t
	left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_visa_code_lookup] vl
	on t.visa_code = vl.visa_code
	left join [IDI_Sandpit].[DL-MAA2013-16].[TaxInc_2000_24_202506_SC] i
	on (t.snz_uid = i.snz_uid and t.yr = i.taxyr-1)
	left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_base] b
	on (t.snz_uid = b.snz_uid and t.yr = b.yr)
	left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_NZ_residence] r
	on (t.snz_uid = r.snz_uid and t.yr = r.yr)
	left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_demographics] d
	on (t.snz_uid = d.snz_uid)
	where r.nine_twelve = 1
	and snz_spine_ind = 1
	group by t.yr+1, visa_subcategory, visa_category, 10*floor(age/10)
	) setup

--delete rows with underlying counts below minimum
delete from [IDI_Sandpit].[DL-MAA2013-16].[TimH_migrant_tax] 
where table_nbr=4
and measure1<20

--table 5 tax payment distribution by visa_category, age and year (for people resident under 9/12 definition)

drop table if exists #percentiles

  select distinct
  s1.visa_category
  , s1.age
  , s1.taxyr
  , p10 = PERCENTILE_CONT(0.1) within group (order by marketinc_tax_calc) over (partition by s1.visa_category, s1.age, s1.taxyr)
  , p25 = PERCENTILE_CONT(0.25) within group (order by marketinc_tax_calc) over (partition by s1.visa_category, s1.age, s1.taxyr)
  , p50 = PERCENTILE_CONT(0.5) within group (order by marketinc_tax_calc) over (partition by s1.visa_category, s1.age, s1.taxyr)
  , p75 = PERCENTILE_CONT(0.75) within group (order by marketinc_tax_calc) over (partition by s1.visa_category, s1.age, s1.taxyr)
  , p90 = PERCENTILE_CONT(0.9) within group (order by marketinc_tax_calc) over (partition by s1.visa_category, s1.age, s1.taxyr)
  , underlying_count 

  into #percentiles
  from 
	  (
	  select t.snz_uid
	  , visa_category
	  , t.yr+1 as taxyr
	  , 10*floor(age/10) as age
	  , case when marketinc_tax_calc is null then 0 else marketinc_tax_calc end as marketinc_tax_calc
	  , count(*) over (partition by visa_category, t.yr+1, 10*floor(age/10)) as underlying_count
 	  from
	  [IDI_Sandpit].[DL-MAA2013-16].[TimH_transcat] t
	  left join [IDI_Sandpit].[DL-MAA2013-16].[TaxInc_2000_24_202506_SC] s
	  on (t.snz_uid = s.snz_uid and t.yr = (s.taxyr-1))
	  left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_visa_code_lookup] vl
	  on (t.visa_code = vl.visa_code)
	  left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_NZ_residence] r
	  on (t.snz_uid = r.snz_uid and t.yr = r.yr)
	  left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_base] b
	  on (t.snz_uid = b.snz_uid and t.yr = b.yr)
	  left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_demographics] d
	  on (t.snz_uid = d.snz_uid)
	  where r.nine_twelve = 1
	  and snz_spine_ind = 1
	  ) s1
	

delete from [IDI_Sandpit].[DL-MAA2013-16].[TimH_migrant_tax] where table_nbr=5

insert into [IDI_Sandpit].[DL-MAA2013-16].[TimH_migrant_tax]

select 5 as table_nbr
, 'taxyr' as var1
, convert(nvarchar,taxyr) as var1_value
, 'age_10_bins' as var2
, convert(nvarchar,age) as var2_value
, 'visa_category' as var3_value
, convert(nvarchar,visa_category) as var3_value
, 'quantile' as var4_value
, convert(nvarchar,quantile) as var4_value
, 'underlying_count' as measure_type1
, underlying_count as measure1
, 'tax' as measure_type2
, tax as measure2

 
  from
  (
  select * from
		(
		select *
		from #percentiles
		unpivot (tax for quantile in (p10, p25, p50, p75, p90)) as source
		) setup1
--delete rows with underlying counts below minimum allowed by microdata release policy
	where age is not null and underlying_count is not null and underlying_count>=50
	) setup2
		

--table 6 total tax paid by visa_subcategory (lowest visa code to date)

delete from [IDI_Sandpit].[DL-MAA2013-16].[TimH_migrant_tax] where table_nbr=6

insert into [IDI_Sandpit].[DL-MAA2013-16].[TimH_migrant_tax]

select 6 as table_nbr
, 'yr' as var1
, convert(nvarchar,taxyr) as var1_value
, 'marketinc_tax_b' as var2
, convert(nvarchar,marketinc_tax_b) as var2_value
, 'lowest_visa_subcategory_to_date' as var3_value
, convert(nvarchar,visa_subcategory) as var3_value
, 'lowest_visa_category_to_date' as var4_value
, convert(nvarchar,visa_category) as var4_value
, 'underlying_count' as measure_type1
, underlying_count as measure1
, null as measure_type2
, null as measure2

from
	(
	select taxyr
	, visa_subcategory
	, visa_category
	, sum(marketinc_tax_calc)/1000000000 as marketinc_tax_b
	, count(*) as underlying_count
	from [IDI_Sandpit].[DL-MAA2013-16].[TimH_transcat] t
	left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_visa_code_lookup] vl
	on t.lowest_visa_code_to_date = vl.visa_code
	left join [IDI_Sandpit].[DL-MAA2013-16].[TaxInc_2000_24_202506_SC] i
	on (t.snz_uid = i.snz_uid and t.yr = i.taxyr-1)
	group by taxyr, visa_subcategory, visa_category
	) setup

--delete rows with underlying counts below minimum
delete from [IDI_Sandpit].[DL-MAA2013-16].[TimH_migrant_tax] 
where table_nbr=6
and measure1<20


--table 7 tax payment distribution by visa_subcategory, age and sex (for people resident in 2023 under 9/12 definition)

drop table if exists #percentiles;

  select distinct
  s1.visa_subcategory
  , s1.age
  , s1.sex
  , p10 = PERCENTILE_CONT(0.1) within group (order by marketinc_tax_calc) over (partition by s1.visa_subcategory, s1.age, s1.sex)
  , p25 = PERCENTILE_CONT(0.25) within group (order by marketinc_tax_calc) over (partition by s1.visa_subcategory, s1.age, s1.sex)
  , p50 = PERCENTILE_CONT(0.5) within group (order by marketinc_tax_calc) over (partition by s1.visa_subcategory, s1.age, s1.sex)
  , p75 = PERCENTILE_CONT(0.75) within group (order by marketinc_tax_calc) over (partition by s1.visa_subcategory, s1.age, s1.sex)
  , p90 = PERCENTILE_CONT(0.9) within group (order by marketinc_tax_calc) over (partition by s1.visa_subcategory, s1.age, s1.sex)
  , underlying_count 
  
  into #percentiles
  
  from 
	  (
	  select t.snz_uid
	  , visa_subcategory
	  , case when male = 1 then 'Male' else 'Female' end as sex
	  , 10*floor(age/10) as age
	  , case when marketinc_tax_calc is null then 0 else marketinc_tax_calc end as marketinc_tax_calc
	  , count(*) over (partition by visa_subcategory, case when male = 1 then 'Male' else 'Female' end, 10*floor(age/10)) as underlying_count
 	  from
	  [IDI_Sandpit].[DL-MAA2013-16].[TimH_transcat] t
	  left join [IDI_Sandpit].[DL-MAA2013-16].[TaxInc_2000_24_202506_SC] s
	  on (t.snz_uid = s.snz_uid and t.yr = (s.taxyr-1))
	  left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_visa_code_lookup] vl
	  on (t.visa_code = vl.visa_code)
	  left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_NZ_residence] r
	  on (t.snz_uid = r.snz_uid and t.yr = r.yr)
	  left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_base] b
	  on (t.snz_uid = b.snz_uid and t.yr = b.yr)
	  left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_demographics] d
	  on (t.snz_uid = d.snz_uid)
	  where r.nine_twelve = 1
	  and snz_spine_ind = 1
	  and t.yr = 2023
	  ) s1


delete from [IDI_Sandpit].[DL-MAA2013-16].[TimH_migrant_tax] where table_nbr=7

insert into [IDI_Sandpit].[DL-MAA2013-16].[TimH_migrant_tax]

select 7 as table_nbr
, 'sex' as var1
, convert(nvarchar,sex) as var1_value
, 'age_10_bins' as var2
, convert(nvarchar,age) as var2_value
, 'visa_subcategory' as var3_value
, convert(nvarchar,visa_subcategory) as var3_value
, 'quantile' as var4_value
, convert(nvarchar,quantile) as var4_value
, 'underlying_count' as measure_type1
, underlying_count as measure1
, 'tax' as measure_type2
, tax as measure2

 
  from
  (
  select * from
		(
		select *
		from #percentiles
		unpivot (tax for quantile in (p10, p25, p50, p75, p90)) as source
		) setup1
--delete rows with underlying counts below minimum allowed by microdata release policy
	where age is not null and underlying_count is not null and underlying_count>=50
	) setup2


--table 8 tax payment distribution for skilled, resident and entrepreneur visa-holders in 2023 by various characteristics

drop table if exists #percentiles

  select distinct
  nationality_group
  , age
  , taxyr
  , p10 = PERCENTILE_CONT(0.1) within group (order by marketinc_tax_calc) over (partition by s1.nationality_group, s1.age, s1.taxyr)
  , p25 = PERCENTILE_CONT(0.25) within group (order by marketinc_tax_calc) over (partition by s1.nationality_group, s1.age, s1.taxyr)
  , p50 = PERCENTILE_CONT(0.5) within group (order by marketinc_tax_calc) over (partition by s1.nationality_group, s1.age, s1.taxyr)
  , p75 = PERCENTILE_CONT(0.75) within group (order by marketinc_tax_calc) over (partition by s1.nationality_group, s1.age, s1.taxyr)
  , p90 = PERCENTILE_CONT(0.9) within group (order by marketinc_tax_calc) over (partition by s1.nationality_group, s1.age, s1.taxyr)
  , underlying_count 

  into #percentiles
  from 
	  (
	  	select t.snz_uid
	  , t.yr+1 as taxyr
	  , nationality_group
	  , 10*floor(age/10) as age
	  , count(*) over (partition by 10*floor(age/10), nationality_group, t.yr+1) as underlying_count
	  , case when marketinc_tax_calc is null then 0 else marketinc_tax_calc end as marketinc_tax_calc
	  from
	  [IDI_Sandpit].[DL-MAA2013-16].[TimH_transcat] t
	  left join [IDI_Sandpit].[DL-MAA2013-16].[TaxInc_2000_24_202506_SC] s
	  on (t.snz_uid = s.snz_uid and t.yr = (s.taxyr-1))
	  left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_visa_code_lookup] vl
	  on (t.visa_code = vl.visa_code)
	  left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_NZ_residence] r
	  on (t.snz_uid = r.snz_uid and t.yr = r.yr)
	  left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_base] b
	  on (t.snz_uid = b.snz_uid and t.yr = b.yr)
	  left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_demographics] d
	  on (t.snz_uid = d.snz_uid)
	  left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_visas] v
	  on (t.snz_uid = v.snz_uid and t.yr=v.yr)
	  left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_nation_lookup] nl
	  on (v.nationality_code = nl.nationality_code)
	  where r.nine_twelve = 1
	  and snz_spine_ind = 1
	  and t.visa_code in (11,21)
	  ) s1
	   
delete from [IDI_Sandpit].[DL-MAA2013-16].[TimH_migrant_tax] where table_nbr=8

insert into [IDI_Sandpit].[DL-MAA2013-16].[TimH_migrant_tax]

select distinct 8 as table_nbr
, 'taxyr' as var1
, convert(nvarchar,taxyr) as var1_value
, 'age_10_bins' as var2
, convert(nvarchar,age) as var2_value
, 'nationality_group' as var3_value
, convert(nvarchar,nationality_group) as var3_value
, 'quantile' as var4_value
, convert(nvarchar,quantile) as var4_value
, 'underlying_count' as measure_type1
, underlying_count as measure1
, 'tax' as measure_type2
, tax as measure2

 
  from
  (
  select * from
		(
		select *
		from #percentiles
		unpivot (tax for quantile in (p10, p25, p50, p75, p90)) as source
		) setup1
--delete rows with underlying counts below minimum allowed by microdata release policy
	where age is not null and underlying_count is not null and underlying_count>=50
	) setup2


--table 9 tax payment distribution for skilled, resident and entrepreneur visa-holders in 2023 by relationship to primary applicant

drop table if exists #percentiles

  select distinct
  primary_applicant_relationship
  , age
  , taxyr
  , p10 = PERCENTILE_CONT(0.1) within group (order by marketinc_tax_calc) over (partition by primary_applicant_relationship, s1.age, s1.taxyr)
  , p25 = PERCENTILE_CONT(0.25) within group (order by marketinc_tax_calc) over (partition by primary_applicant_relationship, s1.age, s1.taxyr)
  , p50 = PERCENTILE_CONT(0.5) within group (order by marketinc_tax_calc) over (partition by primary_applicant_relationship, s1.age, s1.taxyr)
  , p75 = PERCENTILE_CONT(0.75) within group (order by marketinc_tax_calc) over (partition by primary_applicant_relationship, s1.age, s1.taxyr)
  , p90 = PERCENTILE_CONT(0.9) within group (order by marketinc_tax_calc) over (partition by primary_applicant_relationship, s1.age, s1.taxyr)
  , underlying_count 

  into #percentiles
  from 
	  (
	  	select t.snz_uid
	  , t.yr+1 as taxyr
	  , primary_applicant_relationship
	  , 10*floor(age/10) as age
	  , count(*) over (partition by 10*floor(age/10), primary_applicant_relationship, t.yr+1) as underlying_count
	  , case when marketinc_tax_calc is null then 0 else marketinc_tax_calc end as marketinc_tax_calc
	  from
	  [IDI_Sandpit].[DL-MAA2013-16].[TimH_transcat] t
	  left join [IDI_Sandpit].[DL-MAA2013-16].[TaxInc_2000_24_202506_SC] s
	  on (t.snz_uid = s.snz_uid and t.yr = (s.taxyr-1))
	  left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_visa_code_lookup] vl
	  on (t.visa_code = vl.visa_code)
	  left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_NZ_residence] r
	  on (t.snz_uid = r.snz_uid and t.yr = r.yr)
	  left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_base] b
	  on (t.snz_uid = b.snz_uid and t.yr = b.yr)
	  left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_demographics] d
	  on (t.snz_uid = d.snz_uid)
	  left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_visas] v
	  on (t.snz_uid = v.snz_uid and t.yr=v.yr)
	  where r.nine_twelve = 1
	  and snz_spine_ind = 1
	  and t.visa_code in (11,21)
	  ) s1
	   
delete from [IDI_Sandpit].[DL-MAA2013-16].[TimH_migrant_tax] where table_nbr=9

insert into [IDI_Sandpit].[DL-MAA2013-16].[TimH_migrant_tax]

select distinct 9 as table_nbr
, 'taxyr' as var1
, convert(nvarchar,taxyr) as var1_value
, 'age_10_bins' as var2
, convert(nvarchar,age) as var2_value
, 'primary applicant relationship' as var3_value
, convert(nvarchar,primary_applicant_relationship) as var3_value
, 'quantile' as var4_value
, convert(nvarchar,quantile) as var4_value
, 'underlying_count' as measure_type1
, underlying_count as measure1
, 'tax' as measure_type2
, tax as measure2

from
  (
  select * from
		(
		select *
		from #percentiles
		unpivot (tax for quantile in (p10, p25, p50, p75, p90)) as source
		) setup1
--delete rows with underlying counts below minimum allowed by microdata release policy
	where age is not null and underlying_count is not null and underlying_count>=50
	) setup2


--table 10 count of skilled/investor/entrepreneur by nation, age and relationship to primary applicant

delete from [IDI_Sandpit].[DL-MAA2013-16].[TimH_migrant_tax] where table_nbr=10

insert into [IDI_Sandpit].[DL-MAA2013-16].[TimH_migrant_tax]

select distinct 10 as table_nbr
, 'taxyr' as var1
, convert(nvarchar,taxyr) as var1_value
, null as var2
, null as var2_value
, 'nationality_group' as var3_value
, convert(nvarchar,nationality_group) as var3_value
, 'primary applicant relationship' as var4_value
, convert(nvarchar,primary_applicant_relationship) as var4_value
, 'count' as measure_type1
, num as measure1
, null as measure_type2
, null as measure2

from
	(select t.yr+1 as taxyr
	  , primary_applicant_relationship
	  , nationality_group
	  , count(*) as num
	  from
	  [IDI_Sandpit].[DL-MAA2013-16].[TimH_transcat] t
	  left join [IDI_Sandpit].[DL-MAA2013-16].[TaxInc_2000_24_202506_SC] s
	  on (t.snz_uid = s.snz_uid and t.yr = (s.taxyr-1))
	  left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_visa_code_lookup] vl
	  on (t.visa_code = vl.visa_code)
	  left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_NZ_residence] r
	  on (t.snz_uid = r.snz_uid and t.yr = r.yr)
	  left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_base] b
	  on (t.snz_uid = b.snz_uid and t.yr = b.yr)
	  left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_demographics] d
	  on (t.snz_uid = d.snz_uid)
	  left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_visas] v
	  on (t.snz_uid = v.snz_uid and t.yr=v.yr)
	  left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_nation_lookup] nl
	  on (v.nationality_code = nl.nationality_code)
	  where r.nine_twelve = 1
	  and snz_spine_ind = 1
	  and t.visa_code in (11,21)
	  group by t.yr+1, primary_applicant_relationship, nationality_group
	  ) setup

--table 11 tax payment distribution for skilled, resident and entrepreneur visa-holders in 2023 by relationship to primary applicant, age and years since first arrival

drop table if exists #percentiles

  select distinct
  primary_applicant_relationship
  , age
  , res_yrs_5bins
  , p10 = PERCENTILE_CONT(0.1) within group (order by marketinc_tax_calc) over (partition by primary_applicant_relationship, s1.age, s1.res_yrs_5bins)
  , p25 = PERCENTILE_CONT(0.25) within group (order by marketinc_tax_calc) over (partition by primary_applicant_relationship, s1.age, s1.res_yrs_5bins)
  , p50 = PERCENTILE_CONT(0.5) within group (order by marketinc_tax_calc) over (partition by primary_applicant_relationship, s1.age, s1.res_yrs_5bins)
  , p75 = PERCENTILE_CONT(0.75) within group (order by marketinc_tax_calc) over (partition by primary_applicant_relationship, s1.age, s1.res_yrs_5bins)
  , p90 = PERCENTILE_CONT(0.9) within group (order by marketinc_tax_calc) over (partition by primary_applicant_relationship, s1.age, s1.res_yrs_5bins)
  , underlying_count 

  into #percentiles
  from 
	  (
	  	select t.snz_uid
	  , primary_applicant_relationship
	  , 10*floor(age/10) as age
	  , 5*floor((2023-first_res_yr)/5) as res_yrs_5bins
	  , count(*) over (partition by 10*floor(age/10), primary_applicant_relationship,5*floor((2023-first_res_yr)/5)) as underlying_count
	  , case when marketinc_tax_calc is null then 0 else marketinc_tax_calc end as marketinc_tax_calc
	  from
	  [IDI_Sandpit].[DL-MAA2013-16].[TimH_transcat] t
	  left join [IDI_Sandpit].[DL-MAA2013-16].[TaxInc_2000_24_202506_SC] s
	  on (t.snz_uid = s.snz_uid and t.yr = (s.taxyr-1))
	  left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_visa_code_lookup] vl
	  on (t.visa_code = vl.visa_code)
	  left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_NZ_residence] r
	  on (t.snz_uid = r.snz_uid and t.yr = r.yr)
	  left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_base] b
	  on (t.snz_uid = b.snz_uid and t.yr = b.yr)
	  left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_demographics] d
	  on (t.snz_uid = d.snz_uid)
	  left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_visas] v
	  on (t.snz_uid = v.snz_uid and t.yr=v.yr)
	  left join
		(select snz_uid, min(yr) as first_res_yr
		from [IDI_Sandpit].[DL-MAA2013-16].[TimH_NZ_residence]
		where nine_twelve = 1
		group by snz_uid
		) mr
	  on (t.snz_uid = mr.snz_uid)
	  where r.nine_twelve = 1
	  and snz_spine_ind = 1
	  and t.yr=2023
	  and t.visa_code in (11,21)
	  ) s1
	   
delete from [IDI_Sandpit].[DL-MAA2013-16].[TimH_migrant_tax] where table_nbr=11

insert into [IDI_Sandpit].[DL-MAA2013-16].[TimH_migrant_tax]

select distinct 11 as table_nbr
, 'primary_applicant_relationship' as var1
, convert(nvarchar,primary_applicant_relationship) as var1_value
, 'age_10_bins' as var2
, convert(nvarchar,age) as var2_value
, 'res_yrs_5bins' as var3_value
, convert(nvarchar,res_yrs_5bins) as var3_value
, 'quantile' as var4_value
, convert(nvarchar,quantile) as var4_value
, 'underlying_count' as measure_type1
, underlying_count as measure1
, 'tax' as measure_type2
, tax as measure2

from
  (
  select * from
		(
		select *
		from #percentiles
		unpivot (tax for quantile in (p10, p25, p50, p75, p90)) as source
		) setup1
--delete rows with underlying counts below minimum allowed by microdata release policy
	where age is not null and underlying_count is not null and underlying_count>=50
	) setup2


--table 12 tax payment distribution for primary applicants on skilled, resident and entrepreneur visa-holders in 2023, by age, years since first arrival, and first visa type


drop table if exists #percentiles

  select distinct
  first_visa_type
  , age
  , res_yrs_5bins
  , p10 = PERCENTILE_CONT(0.1) within group (order by marketinc_tax_calc) over (partition by first_visa_type, s1.age, s1.res_yrs_5bins)
  , p25 = PERCENTILE_CONT(0.25) within group (order by marketinc_tax_calc) over (partition by first_visa_type, s1.age, s1.res_yrs_5bins)
  , p50 = PERCENTILE_CONT(0.5) within group (order by marketinc_tax_calc) over (partition by first_visa_type, s1.age, s1.res_yrs_5bins)
  , p75 = PERCENTILE_CONT(0.75) within group (order by marketinc_tax_calc) over (partition by first_visa_type, s1.age, s1.res_yrs_5bins)
  , p90 = PERCENTILE_CONT(0.9) within group (order by marketinc_tax_calc) over (partition by first_visa_type, s1.age, s1.res_yrs_5bins)
  , underlying_count 

  into #percentiles
  from 
	  (
	  	select t.snz_uid
	  , vl2.visa_category as first_visa_type
	  , 10*floor(age/10) as age
	  , 5*floor((2023-first_res_yr)/5) as res_yrs_5bins
	  , count(*) over (partition by 10*floor(age/10), vl2.visa_category,5*floor((2023-first_res_yr)/5)) as underlying_count
	  , case when marketinc_tax_calc is null then 0 else marketinc_tax_calc end as marketinc_tax_calc
	  from
	  [IDI_Sandpit].[DL-MAA2013-16].[TimH_transcat] t
	  left join [IDI_Sandpit].[DL-MAA2013-16].[TaxInc_2000_24_202506_SC] s
	  on (t.snz_uid = s.snz_uid and t.yr = (s.taxyr-1))
	  left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_visa_code_lookup] vl
	  on (t.visa_code = vl.visa_code)
	  left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_NZ_residence] r
	  on (t.snz_uid = r.snz_uid and t.yr = r.yr)
	  left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_base] b
	  on (t.snz_uid = b.snz_uid and t.yr = b.yr)
	  left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_demographics] d
	  on (t.snz_uid = d.snz_uid)
	  left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_visas] v
	  on (t.snz_uid = v.snz_uid and t.yr=v.yr)
	  left join
		(select snz_uid, min(yr) as first_res_yr
		from [IDI_Sandpit].[DL-MAA2013-16].[TimH_NZ_residence]
		where nine_twelve = 1
		group by snz_uid
		) mr
	  on (t.snz_uid = mr.snz_uid)
	  left join
	  --find visa code associated with first year of residence in NZ
		(select fr.snz_uid
		, tc.visa_code
		from  [IDI_Sandpit].[DL-MAA2013-16].[TimH_transcat] tc
			join 
			(select snz_uid, min(yr) as yr
			from [IDI_Sandpit].[DL-MAA2013-16].[TimH_NZ_residence]
			where nine_twelve = 1
			group by snz_uid
			) fr
			on (tc.snz_uid = fr.snz_uid and tc.yr=fr.yr)
		) fv
	on (t.snz_uid = fv.snz_uid)
	left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_visa_code_lookup] vl2
	on (fv.visa_code = vl2.visa_code)

	  where r.nine_twelve = 1
	  and snz_spine_ind = 1
	  and t.yr=2023
	  and t.visa_code in (11,21)
	  and primary_applicant_relationship = 'Self'
	  ) s1


delete from [IDI_Sandpit].[DL-MAA2013-16].[TimH_migrant_tax] where table_nbr=12

insert into [IDI_Sandpit].[DL-MAA2013-16].[TimH_migrant_tax]

select distinct 12 as table_nbr
, 'first_visa_type' as var1
, convert(nvarchar,first_visa_type) as var1_value
, 'age_10_bins' as var2
, convert(nvarchar,age) as var2_value
, 'res_yrs_5bins' as var3_value
, convert(nvarchar,res_yrs_5bins) as var3_value
, 'quantile' as var4_value
, convert(nvarchar,quantile) as var4_value
, 'underlying_count' as measure_type1
, underlying_count as measure1
, 'tax' as measure_type2
, tax as measure2

from
  (
  select * from
		(
		select *
		from #percentiles
		unpivot (tax for quantile in (p10, p25, p50, p75, p90)) as source
		) setup1
--delete rows with underlying counts below minimum allowed by microdata release policy
	where age is not null and underlying_count is not null and underlying_count>=50
	) setup2


-- table 13 - transnational history of skilled/investor/entrepreneur visa holders resident in 2023

delete from [IDI_Sandpit].[DL-MAA2013-16].[TimH_migrant_tax] where table_nbr=13

insert into [IDI_Sandpit].[DL-MAA2013-16].[TimH_migrant_tax]

select 13 as table_nbr
, 'pop_yr' as var1
, convert(nvarchar,pop.yr) as var1_value
, 'primary_applicant_relationship' as var2
, convert(nvarchar,primary_applicant_relationship) as var2_value
, 'transcat' as var3
, convert(nvarchar,tl.transcat) as var3_value
, 'hist_yr' as var4
, convert(nvarchar,t.yr) as var4_value
, 'count' as measure_type1
, count(*) as measure1
, null as measure_type2
, null as measure2


from 
	(
	select t.snz_uid, t.yr, primary_applicant_relationship
	from [IDI_Sandpit].[DL-MAA2013-16].[TimH_base] b	
	left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_transcat] t
	on (b.snz_uid = t.snz_uid and b.yr = t.yr)
	left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_NZ_residence] r
	on (t.snz_uid = r.snz_uid and t.yr = r.yr)
	left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_demographics] d
	on (t.snz_uid = d.snz_uid)
	left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_visas] v
	on (t.snz_uid = v.snz_uid and t.yr=v.yr)
	where r.nine_twelve = 1
		  and snz_spine_ind = 1
		  and t.visa_code in (11,21)
	) pop

left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_transcat] t
	on (t.snz_uid = pop.snz_uid and t.yr <=pop.yr)
	left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_transcat_code_lookup] tl
	on (t.transcat_code = tl.transcat_code)

group by pop.yr,t.yr, pop.primary_applicant_relationship, tl.transcat


-- table 14 - future path of migrants by arrival year, initial visa type

delete from [IDI_Sandpit].[DL-MAA2013-16].[TimH_migrant_tax] where table_nbr=14

insert into [IDI_Sandpit].[DL-MAA2013-16].[TimH_migrant_tax]

select 14 as table_nbr
, 'yr' as var1
, convert(nvarchar,b.yr) as var1_value
, 'arrival_year' as var2
, convert(nvarchar,arrival_year) as var2_value
, 'transcat' as var3
, convert(nvarchar,tl.transcat) as var3_value
, 'first visa type' as var4
, convert(nvarchar,vl.visa_category) as var4_value
, 'count' as measure_type1
, count(*) as measure1
, null as measure_type2
, null as measure2

from [IDI_Sandpit].[DL-MAA2013-16].[TimH_base] b	
join 
		(
		select distinct i.snz_uid, min(yr) as arrival_year
		from #immigration i
		left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_demographics] g
		on (i.snz_uid = g.snz_uid)
		where migration_number = 1
		and birth_citizen != 1
		group by i.snz_uid
		) setup
		left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_visas] v
		on (setup.snz_uid = v.snz_uid and setup.arrival_year = v.yr)
		left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_visa_code_lookup] vl
		on (v.visa_code = vl.visa_code)
on b.snz_uid = setup.snz_uid
left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_transcat] t
on (b.snz_uid = t.snz_uid and b.yr = t.yr)
left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_transcat_code_lookup] tl
on (t.transcat_code = tl.transcat_code)
group by b.yr,arrival_year,tl.transcat, vl.visa_category

-- table 140 - migrant arrivals by nz birth, migration number, spine indicator

delete from [IDI_Sandpit].[DL-MAA2013-16].[TimH_migrant_tax] where table_nbr=140

insert into [IDI_Sandpit].[DL-MAA2013-16].[TimH_migrant_tax]

select 140 as table_nbr
, 'yr' as var1
, convert(nvarchar,yr) as var1_value
, 'migration_number' as var2
, convert(nvarchar,migration_number) as var2_value
, 'birth_citizen' as var3
, convert(nvarchar,birth_citizen) as var3_value
, 'snz_spine_ind' as var4
, convert(nvarchar,snz_spine_ind) as var4_value
, 'count' as measure_type1
, num as measure1
, null as measure_type2
, null as measure2

from
	(
	select yr
	, migration_number
	, case when birth_citizen = 1 then 1 else 0 end as birth_citizen
	, case when snz_spine_ind = 1 then 1 else 0 end as snz_spine_ind
	, count(*) as num
	from #immigration i
	join [IDI_Sandpit].[DL-MAA2013-16].[TimH_demographics] g
	on (i.snz_uid = g.snz_uid)
	group by yr
			, migration_number 
			, case when birth_citizen = 1 then 1 else 0 end
			, case when snz_spine_ind = 1 then 1 else 0 end
	) setup

-- table 141 - foreign migrant first-time arrivals by gender, age, initial visa type

delete from [IDI_Sandpit].[DL-MAA2013-16].[TimH_migrant_tax] where table_nbr=141

insert into [IDI_Sandpit].[DL-MAA2013-16].[TimH_migrant_tax]

select 141 as table_nbr
, 'yr' as var1
, convert(nvarchar,yr) as var1_value
, 'visa_category' as var2
, convert(nvarchar,visa_category) as var2_value
, 'male' as var3
, convert(nvarchar,male) as var3_value
, 'age_10_bins' as var4
, convert(nvarchar,age_10_bins) as var4_value
, 'count' as measure_type1
, num as measure1
, null as measure_type2
, null as measure2

from
	(
	select i.yr
	, visa_category
	, i.male
	, 10*floor((i.yr-i.birth_yr)/10) as age_10_bins
	, count(*) as num
	from #immigration i
		left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_demographics] g
		on (i.snz_uid = g.snz_uid)
		left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_visas] v
		on (i.snz_uid = v.snz_uid and i.yr = v.yr)
		left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_visa_code_lookup] vl
		on (v.visa_code = vl.visa_code)
	where birth_citizen !=1
	and migration_number = 1
	group by i.yr
			, visa_category
			, i.male
			, 10*floor((i.yr-i.birth_yr)/10)
	) setup

-- table 142 - future path of migrants by arrival year, age_at_arrival

delete from [IDI_Sandpit].[DL-MAA2013-16].[TimH_migrant_tax] where table_nbr=142;

insert into [IDI_Sandpit].[DL-MAA2013-16].[TimH_migrant_tax]

select 142 as table_nbr
, 'yr' as var1
, convert(nvarchar,b.yr) as var1_value
, 'arrival_year' as var2
, convert(nvarchar,arrival_year) as var2_value
, 'transcat' as var3
, convert(nvarchar,tl.transcat) as var3_value
, 'arrival_age_10bins' as var4
, convert(nvarchar,age_at_arrival) as var4_value
, 'count' as measure_type1
, count(*) as measure1
, null as measure_type2
, null as measure2

from [IDI_Sandpit].[DL-MAA2013-16].[TimH_base] b	
join 	(
		select distinct i.snz_uid
						, case when i.yr-i.birth_yr <10 then '0-9'
								when i.yr-i.birth_yr <20 then '10-19' 
								when i.yr-i.birth_yr <30 then '20-29'
								when i.yr-i.birth_yr <40 then '30-39'
								when i.yr-i.birth_yr <50 then '40-49'
								else '50+'
								end as age_at_arrival
						, yr as arrival_year
		from #immigration i
		left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_demographics] g
		on (i.snz_uid = g.snz_uid)
		where migration_number = 1
		and (birth_citizen is null or birth_citizen=0)
		) setup
	on (b.snz_uid = setup.snz_uid)
	left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_visas] v
	on (setup.snz_uid = v.snz_uid and setup.arrival_year = v.yr)
	left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_visa_code_lookup] vl
	on (v.visa_code = vl.visa_code)
	left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_transcat] t
	on (b.snz_uid = t.snz_uid and b.yr = t.yr)
	left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_transcat_code_lookup] tl
	on (t.transcat_code = tl.transcat_code)
group by b.yr,arrival_year,tl.transcat, age_at_arrival


-- table 143 - 2024 transcat status of migrants by arrival year, initial visa type, gender

delete from [IDI_Sandpit].[DL-MAA2013-16].[TimH_migrant_tax] where table_nbr=143

insert into [IDI_Sandpit].[DL-MAA2013-16].[TimH_migrant_tax]

select 143 as table_nbr
, 'male' as var1
, convert(nvarchar,male) as var1_value
, 'arrival_year' as var2
, convert(nvarchar,arrival_year) as var2_value
, 'transcat' as var3
, convert(nvarchar,tl.transcat) as var3_value
, 'first visa type' as var4
, convert(nvarchar,vl.visa_category) as var4_value
, 'count' as measure_type1
, count(*) as measure1
, null as measure_type2
, null as measure2

from [IDI_Sandpit].[DL-MAA2013-16].[TimH_base] b	
join 
		(
		select	i.snz_uid
				, yr as arrival_year
				, i.male
		from #immigration i
		left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_demographics] g
		on (i.snz_uid = g.snz_uid)
		where migration_number = 1
		and (birth_citizen is null or birth_citizen= 0)
		) setup
		left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_visas] v
		on (setup.snz_uid = v.snz_uid and setup.arrival_year = v.yr)
		left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_visa_code_lookup] vl
		on (v.visa_code = vl.visa_code)
on b.snz_uid = setup.snz_uid
left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_transcat] t
on (b.snz_uid = t.snz_uid and b.yr = t.yr)
left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_transcat_code_lookup] tl
on (t.transcat_code = tl.transcat_code)
where b.yr=2024
group by arrival_year,tl.transcat, vl.visa_category, setup.male

-- table 144 - foreign migrant first-time arrivals by gender, age, relationship to primary applicant

delete from [IDI_Sandpit].[DL-MAA2013-16].[TimH_migrant_tax] where table_nbr=144

insert into [IDI_Sandpit].[DL-MAA2013-16].[TimH_migrant_tax]

select 144 as table_nbr
, 'yr' as var1
, convert(nvarchar,yr) as var1_value
, 'reln' as var2
, convert(nvarchar,reln) as var2_value
, 'male' as var3
, convert(nvarchar,male) as var3_value
, 'age_10_bins' as var4
, convert(nvarchar,age_10_bins) as var4_value
, 'count' as measure_type1
, num as measure1
, null as measure_type2
, null as measure2

from
	(
	select i.yr
	, case when primary_applicant_relationship is not null then primary_applicant_relationship
			else 'Self' end as reln
	, i.male
	, 10*floor((i.yr-i.birth_yr)/10) as age_10_bins
	, count(*) as num
	from #immigration i
		left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_demographics] g
		on (i.snz_uid = g.snz_uid)
		left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_visas] v
		on (i.snz_uid = v.snz_uid and i.yr = v.yr)
		left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_visa_code_lookup] vl
		on (v.visa_code = vl.visa_code)
	where birth_citizen !=1
	and migration_number = 1
	group by i.yr
			, case when primary_applicant_relationship is not null then primary_applicant_relationship
				else 'Self' end
			, i.male
			, 10*floor((i.yr-i.birth_yr)/10)
	) setup

-- table 15 - future path of migrants in 2005 by initial visa type, and relationship to primary applicant

delete from [IDI_Sandpit].[DL-MAA2013-16].[TimH_migrant_tax] where table_nbr=15

insert into [IDI_Sandpit].[DL-MAA2013-16].[TimH_migrant_tax]

select 15 as table_nbr
, 'yr' as var1
, convert(nvarchar,b.yr) as var1_value
, 'primary_applicant_relationship' as var2
, convert(nvarchar,primary_applicant_relationship) as var2_value
, 'transcat' as var3
, convert(nvarchar,tl.transcat) as var3_value
, 'first visa type' as var4
, convert(nvarchar,vl.visa_category) as var4_value
, 'count' as measure_type1
, count(*) as measure1
, null as measure_type2
, null as measure2

from [IDI_Sandpit].[DL-MAA2013-16].[TimH_base] b	
join 
		(
		select distinct i.snz_uid, min(yr) as arrival_year
		from #immigration i
		left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_demographics] g
		on (i.snz_uid = g.snz_uid)
		where migration_number = 1
		and (birth_citizen is null or birth_citizen = 0)
		group by i.snz_uid
		) setup
on b.snz_uid = setup.snz_uid
left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_visas] v
on (setup.snz_uid = v.snz_uid and setup.arrival_year = v.yr)
left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_visa_code_lookup] vl
on (v.visa_code = vl.visa_code)
left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_transcat] t
on (b.snz_uid = t.snz_uid and b.yr = t.yr)
left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_transcat_code_lookup] tl
on (t.transcat_code = tl.transcat_code)
where arrival_year = 2005
group by b.yr,primary_applicant_relationship,tl.transcat, vl.visa_category


-- table 16 - future path of migrants by arrival year, detailed initial visa type

delete from [IDI_Sandpit].[DL-MAA2013-16].[TimH_migrant_tax] where table_nbr=16

insert into [IDI_Sandpit].[DL-MAA2013-16].[TimH_migrant_tax]

select 16 as table_nbr
, 'yr' as var1
, convert(nvarchar,b.yr) as var1_value
, 'arrival_year' as var2
, convert(nvarchar,arrival_year) as var2_value
, 'transcat' as var3
, convert(nvarchar,tl.transcat) as var3_value
, 'first visa type' as var4
, convert(nvarchar,vl.visa_subcategory) as var4_value
, 'count' as measure_type1
, count(*) as measure1
, null as measure_type2
, null as measure2

from [IDI_Sandpit].[DL-MAA2013-16].[TimH_base] b	
join 
		(
		select distinct i.snz_uid, min(yr) as arrival_year
		from #immigration i
		left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_demographics] g
		on (i.snz_uid = g.snz_uid)
		where migration_number = 1
		and (birth_citizen is null or birth_citizen = 0)
		group by i.snz_uid
		) setup
on b.snz_uid = setup.snz_uid
left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_visas] v
on (setup.snz_uid = v.snz_uid and setup.arrival_year = v.yr)
left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_visa_code_lookup] vl
on (v.visa_code = vl.visa_code)
left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_transcat] t
on (b.snz_uid = t.snz_uid and b.yr = t.yr)
left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_transcat_code_lookup] tl
on (t.transcat_code = tl.transcat_code)
group by b.yr,arrival_year,tl.transcat, vl.visa_subcategory


-- table 17 - future income path of first-time migrants in 2005 (primary applicants only) by age, initial income quartile, market income quartile

delete from [IDI_Sandpit].[DL-MAA2013-16].[TimH_migrant_tax] where table_nbr=17

insert into [IDI_Sandpit].[DL-MAA2013-16].[TimH_migrant_tax]

select 17 as table_nbr
, 'yr' as var1
, convert(nvarchar,b.yr) as var1_value
, 'arrival_age_20_bins' as var2
, convert(nvarchar,20*floor(arrival_age/20)) as var2_value
, 'tax quartile' as var3
, case when m.tax_quartile is null and nine_twelve = 0 then 'Non-resident' 
		when m.tax_quartile is null and nine_twelve = 1 then 'None' 
		else convert(nvarchar,m.tax_quartile) 
		end as var3_value
, 'initial tax quartile' as var4
, convert(nvarchar,initial_inc_quartile.tax_quartile) as var4_value
, 'count' as measure_type1
, count(*) as measure1
, null as measure_type2
, null as measure2

from [IDI_Sandpit].[DL-MAA2013-16].[TimH_base] b	
join 
		(
		select distinct i.snz_uid, min(yr) as arrival_year, min(yr-i.birth_yr) as arrival_age
		from #immigration i
		left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_demographics] g
		on (i.snz_uid = g.snz_uid)
		where migration_number = 1
		and (birth_citizen = 0 or birth_citizen is null)
		group by i.snz_uid
		) setup
on (b.snz_uid = setup.snz_uid)
left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_visas] v
on (setup.snz_uid = v.snz_uid and setup.arrival_year = v.yr)
left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_visa_code_lookup] vl
on (v.visa_code = vl.visa_code)
left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_taxinc_percentiles] initial_inc_quartile
on (setup.snz_uid = initial_inc_quartile.snz_uid and setup.arrival_year +2 = initial_inc_quartile.taxyr)
left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_NZ_residence] r
on (b.snz_uid = r.snz_uid and b.yr = r.yr)
left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_taxinc_percentiles] m
on (b.snz_uid = m.snz_uid and b.yr +1 = m.taxyr)

where arrival_year = 2005
and primary_applicant_relationship = 'Self'

group by b.yr
, 20*floor(arrival_age/20)
, case	when m.tax_quartile is null and nine_twelve = 0 then 'Non-resident' 
		when m.tax_quartile is null and nine_twelve = 1 then 'None' 
		else convert(nvarchar,m.tax_quartile) 
		end
, initial_inc_quartile.tax_quartile


-- table 18 - future income path of first-time migrants in 2005 (primary applicants only) by age, first visa, market income quartile

delete from [IDI_Sandpit].[DL-MAA2013-16].[TimH_migrant_tax] where table_nbr=18

insert into [IDI_Sandpit].[DL-MAA2013-16].[TimH_migrant_tax]

select 18 as table_nbr
, 'yr' as var1
, convert(nvarchar,b.yr) as var1_value
, 'arrival_age_20_bins' as var2
, convert(nvarchar,20*floor(arrival_age/20)) as var2_value
, 'tax quartile' as var3
, case when nine_twelve = 0 then 'Non-resident' 
		when m.tax_quartile is null and nine_twelve = 1 then 'None' 
		else convert(nvarchar,m.tax_quartile) 
		end as var3_value
, 'initial visa category' as var4
, vl.visa_subcategory as var4_value
, 'count' as measure_type1
, count(*) as measure1
, null as measure_type2
, null as measure2

from [IDI_Sandpit].[DL-MAA2013-16].[TimH_base] b	
join 
		(
		select distinct i.snz_uid, min(yr) as arrival_year, min(yr-i.birth_yr) as arrival_age
		from #immigration i
		left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_demographics] g
		on (i.snz_uid = g.snz_uid)
		where migration_number = 1
		and (birth_citizen = 0 or birth_citizen is null)
		group by i.snz_uid
		) setup
on (b.snz_uid = setup.snz_uid)
left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_visas] v
on (setup.snz_uid = v.snz_uid and setup.arrival_year = v.yr)
left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_visa_code_lookup] vl
on (v.visa_code = vl.visa_code)
left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_NZ_residence] r
on (b.snz_uid = r.snz_uid and b.yr = r.yr)
left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_taxinc_percentiles] m
on (b.snz_uid = m.snz_uid and b.yr +1 = m.taxyr)

where arrival_year = 2005
and primary_applicant_relationship = 'Self'

group by b.yr
, 20*floor(arrival_age/20)
, case	when nine_twelve = 0 then 'Non-resident' 
		when m.tax_quartile is null and nine_twelve = 1 then 'None' 
		else convert(nvarchar,m.tax_quartile) 
		end
, vl.visa_subcategory



-- table 19 - Tax paid by foreign-born by status in 2024

delete from [IDI_Sandpit].[DL-MAA2013-16].[TimH_migrant_tax] where table_nbr=19

insert into [IDI_Sandpit].[DL-MAA2013-16].[TimH_migrant_tax]

select 19 as table_nbr
, 'taxyr' as var1
, convert(nvarchar,taxyr) as var1_value
, 'status_24' as var2
, convert(nvarchar,status_24) as var2_value
, null as var3
, null as var3_value
, null as var4
, null as var4_value
, 'underlying_count' as measure_type1
, count(*) as measure1
, 'tax_b' as measure_type2
, sum(marketinc_tax_calc)/1000000000 as measure2

from 
[IDI_Sandpit].[DL-MAA2013-16].[TaxInc_2000_24_202506_SC] t
left join
	(select t.snz_uid
		, case when	transcat in ('Deceased','Presumed Deceased') then 'Deceased'
				when substring(transcat,1,3) = 'Res' then 'Resident in NZ'
				else 'Not Resident in NZ'
				end as status_24
	from [IDI_Sandpit].[DL-MAA2013-16].[TimH_transcat] t
	left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_transcat_code_lookup] tl
	on (t.transcat_code = tl.transcat_code)
	left join [IDI_Sandpit].[DL-MAA2013-16].[TimH_demographics] g
	on (t.snz_uid = g.snz_uid)
	where yr=2024
	and birth_citizen = 0
	) setup
on (t.snz_uid = setup.snz_uid)

group by taxyr, status_24

--delete rows with underlying counts below minimum
delete from [IDI_Sandpit].[DL-MAA2013-16].[TimH_migrant_tax]
where table_nbr=19
and measure1<20
	
-- remove nulls to match rules for output

delete from [IDI_Sandpit].[DL-MAA2013-16].[TimH_migrant_tax]
where measure_type2 is not null
and measure2 is null

-- print for export to excel

select * from [IDI_Sandpit].[DL-MAA2013-16].[TimH_migrant_tax]
order by table_nbr, var1_value, var2_value






