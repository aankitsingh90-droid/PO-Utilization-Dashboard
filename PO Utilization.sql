--Create Database
Create database PO_Utilization

--Import Tables
--PO Data (rows - 136570)
--Cust-Proj Mapping
--PO with delivery completion check

--  deleted PO (PO with 'D' check against each of the line item is marked as deleted)

select 
	distinct(s2.PO_Number),'PO Deleted' as Status into deleted_PO from 
	(select PO_Number from [PO data] where Deletion_Indicator is null) as s1
right join 
	(select PO_Number from [PO data] where Deletion_Indicator = 'D') as s2
	on s1.PO_Number = s2.PO_Number
	where s1.PO_Number is null

--Short closed PO (Po where all the line item of a PO are delivery or have delivery completion check against it)
select 
	distinct y.PO_Number,'PO Short closed' as Status into short_closed_PO from 
	(select P.* from 
	(Select PO_Number,CONCAT(PO_Number,'-',Line_Item_No) as 'Concat' from [PO data]) as p
left join (select PO_Number,CONCAT(PO_Number,'-',Line_Item_No) as 'Concat' from Yes) as y
	on p.[concat]=y.[concat]
	where y.[concat] is null
	) as N
right join (select PO_Number,CONCAT(PO_Number,'-',Line_Item_No) as 'Concat' from Yes) as y
	on N.[concat]=y.[concat]
	where N.[concat] is null


-- PO value and GRN value
select 
	PO_Number,
	min(SES_Start_Date) as 'SES_start_Date',
	max(SES_End_Date) as 'SES_End_Date',
	sum([PO_Value]) as 'PO Value',
	sum([GRN_Value]) as 'GRN Value'
	from [PO data]
	where Deletion_Indicator is null
	group by PO_Number

-- Creating calculation table with all calculated fields to obtain fund utilization status

with cte1 as
(
select sub1.*,sub2.SES_start_Date,sub2.SES_end_Date,sub2.[PO Value],Sub2.[GRN Value]
from
(
select 
	distinct PO_Number
    ,[Vendor_Name]
    ,[Customer_Name]
    ,[Country_Name]
    ,[Curr]
    ,[Service_Start_Date]
    ,[Service_End_Date]
 	from [PO data]	
) as sub1	
left join 
(
select 
	PO_Number,
	min(SES_Start_Date) as 'SES_start_Date',
	max(SES_End_Date) as 'SES_End_Date',
	sum([PO_Value]) as 'PO Value',
	sum([GRN_Value]) as 'GRN Value'
	from [PO data]
	where Deletion_Indicator is null
	group by PO_Number
	) as Sub2
on sub1.PO_Number=sub2.PO_Number
)

Select *,
sum([PO Value]) over (partition by PO_number order by (select null)) - sum ([GRN value]) over (partition by PO_number order by (select null)) as PO_Balance,
DATEDIFF(Month,[service_start_date],[service_end_date]) as Service_period,
[PO value]/(DATEDIFF(Month,[service_start_date],[service_end_date])) as Monthly_Budget,
DATEDIFF(Month,[ses_start_date],[ses_end_date]) as SES_Duration,
[GRN value]/(DATEDIFF(Month,[ses_start_date],[ses_end_date])) as Consumption_Rate,
(DATEDIFF(Month,[service_start_date],[service_end_date]))-(DATEDIFF(Month,[ses_start_date],[ses_end_date])) as Service_period_Remaining,
([GRN value]/(DATEDIFF(Month,[ses_start_date],[ses_end_date])))*((DATEDIFF(Month,[service_start_date],[service_end_date]))-(DATEDIFF(Month,[ses_start_date],[ses_end_date]))) as Amount_Required_till_PO_Expiry,
(sum([PO Value]) over (partition by PO_number order by (select null)) - sum ([GRN value]) over (partition by PO_number order by (select null)))-
([GRN value]/(DATEDIFF(Month,[ses_start_date],[ses_end_date])))*((DATEDIFF(Month,[service_start_date],[service_end_date]))-(DATEDIFF(Month,[ses_start_date],[ses_end_date]))) as Excess_Short_Amount
into calculation_table
from
cte1

--Creating PO Utilization table with funds utilization against each PO

with cte2 as
(
Select c.*,sc.Status as short_closed,d.Status as deleted from calculation_table c
left join short_closed_PO sc
on c.PO_Number=sc.PO_Number
left join deleted_PO d
on c.PO_Number=d.PO_Number
)
Select *,
case
when [deleted] is not null then [Deleted]
when [short_closed] is not null then [short_closed]
when [GRN Value] = 0 or [GRN Value] is null then 'PO Completely Open'
when PO_balance <= '100'  and service_end_date >= getdate() then 'PO Exhausted'
when PO_balance <= '100'  and service_end_date < getdate() then 'PO Exhausted & Expired'
when PO_balance > '100'  and PO_balance > Amount_required_till_PO_Expiry and service_end_date> getdate() then 'PO Underutilized'
when PO_balance > '100'  and PO_balance > Amount_required_till_PO_Expiry and service_end_date< getdate() then 'PO Underutilized & Expired'
when PO_balance > '100'  and PO_balance < Amount_required_till_PO_Expiry and service_end_date>= getdate()-120 then 'PO Short of Funds'
when PO_balance > '100'  and PO_balance < Amount_required_till_PO_Expiry and service_end_date< getdate()-120 then 'PO Exhausted & Expired'
when PO_balance > '100'  and PO_balance = Amount_required_till_PO_Expiry then 'PO has sufficent funds'
else 'TBC'
end 
as PO_Utilization_Status
Into PO_Utilization_Status
from cte2


select s.*,c.[Project Manager Name] from 
(
SELECT [PO_Number]
      ,[Vendor_Name]
      ,[Customer_Name]
      ,[Country_Name]
      ,[Curr]
      ,[Service_Start_Date]
      ,[Service_End_Date]
      ,[SES_start_Date]
      ,[SES_end_Date]
      ,[PO Value]
      ,[GRN Value]
      ,[PO_Balance]
      ,[Excess_Short_Amount]
      ,[PO_Utilization_Status]
  FROM [PO_Utilization_Status]
  ) as S
  left join [Cust-proj mapping] c
  on s.[Customer_Name]=c.[Customer Name]