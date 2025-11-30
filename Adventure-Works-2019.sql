/* Question-01: Calc Quantity of items, Sales value & Order quantity by each Subcategory in L12M  */

SELECT
  FORMAT_DATETIME("%b %Y", a.ModifiedDate) AS period
  ,c.Name
  ,SUM(a.OrderQty) item_cnt
  ,SUM(a.LineTotal) total_sales
  ,COUNT(DISTINCT a.SalesOrderDetailID) order_cnt
FROM `adventureworks2019.Sales.SalesOrderDetail` a
LEFT JOIN `adventureworks2019.Production.Product` b
  USING(ProductID)
LEFT JOIN adventureworks2019.Production.ProductSubcategory c
  ON CAST(b.ProductSubcategoryID as INT) = c.ProductSubcategoryID
WHERE 
  DATE(a.ModifiedDate) >= (
        SELECT DATE_SUB(MAX(DATE(ModifiedDate)), INTERVAL 12 MONTH)
        FROM `adventureworks2019.Sales.SalesOrderDetail`
)
GROUP BY FORMAT_DATETIME("%b %Y", a.ModifiedDate), c.Name
ORDER BY period DESC;

/*  Question-02: Calc % YoY growth rate by SubCategory & release top 3 cat with highest grow rate. Can use metric: quantity_item. Round results to 2 decimal  */

WITH mth_sales AS ( -- Doanh thu theo tháng
  SELECT
    EXTRACT(YEAR FROM a.ModifiedDate) AS year
    ,c.Name
    ,SUM(a.OrderQty) AS qty_item
  FROM `adventureworks2019.Sales.SalesOrderDetail` a
  LEFT JOIN `adventureworks2019.Production.Product` b
    USING(ProductID)
  LEFT JOIN adventureworks2019.Production.ProductSubcategory c
    ON CAST(b.ProductSubcategoryID AS INT) = c.ProductSubcategoryID
  GROUP BY 1, 2
),

yoy_growth AS ( -- tăng trưởng năm
  SELECT
    year
    ,name
    ,qty_item
    ,LAG(qty_item) OVER (PARTITION BY name ORDER BY year) AS prv_qty
  FROM mth_sales
),

growth_rate AS ( -- tỷ lệ tăng trưởng
  SELECT
    name
    ,year
    ,qty_item
    ,prv_qty
    ,ROUND((qty_item / prv_qty) -1 , 2) AS qty_diff
  FROM yoy_growth
  WHERE prv_qty IS NOT NULL
)

SELECT
  name
  ,qty_item
  ,prv_qty
  ,qty_diff
FROM ( -- tính rank trên qty_diff
  SELECT 
    *
    ,DENSE_RANK() OVER (ORDER BY qty_diff DESC) AS ranked
  FROM growth_rate
) t
WHERE ranked <= 3
ORDER BY qty_diff DESC;

/*  Question-03: Ranking Top 3 TeritoryID with biggest Order quantity of every year. 
If there's TerritoryID with same quantity in a year, do not skip the rank number  */

--Chưa giống kết quả mẫu
WITH order_year AS (
  SELECT
    EXTRACT(YEAR FROM b.ModifiedDate) AS yr
    ,b.TerritoryID 
    ,SUM(a.OrderQty) order_cnt
  FROM `adventureworks2019.Sales.SalesOrderDetail` a
  LEFT JOIN `adventureworks2019.Sales.SalesOrderHeader` b
    ON a.SalesOrderID = b.SalesOrderID
  GROUP BY EXTRACT(YEAR FROM b.ModifiedDate),b.TerritoryID 
  ),
rank_order AS (
  SELECT
    yr
    ,TerritoryID 
    ,order_cnt
    ,DENSE_RANK() OVER(PARTITION BY yr ORDER BY order_cnt DESC) AS rk
  FROM order_year
)
SELECT
  yr
  ,TerritoryID 
  ,order_cnt
  ,rk
FROM rank_order
WHERE rk <= 3
ORDER BY yr, rk;

/* Question-04: Calc Total Discount Cost belongs to Seasonal Discount for each SubCategory */

WITH raw_data AS (
  SELECT
    EXTRACT(YEAR FROM a.ModifiedDate) AS year
    ,c.Name AS name
    ,(d.DiscountPct * a.UnitPrice * SUM(a.OrderQty)) AS discount_code
   FROM `adventureworks2019.Sales.SalesOrderDetail` a
  LEFT JOIN `adventureworks2019.Production.Product` b
    USING(ProductID)
  LEFT JOIN adventureworks2019.Production.ProductSubcategory c
    ON CAST(b.ProductSubcategoryID as INT) = c.ProductSubcategoryID
  LEFT JOIN `adventureworks2019.Sales.SpecialOffer` d
    ON a.SpecialOfferID = d.SpecialOfferID
  WHERE lower(Type) like '%seasonal discount%'
  GROUP BY year, c.Name, d.DiscountPct, a.UnitPrice
)
SELECT
  year
  ,name
  ,SUM(discount_code) AS total_cost
FROM raw_data
GROUP BY year,name;

/*  Question-05: Retention rate of Customer in 2014 with status of Successfully Shipped (Cohort Analysis) */

-- Chưa giống cột Month_diff
WITH info AS (
  SELECT
    EXTRACT(MONTH FROM ModifiedDate) AS month
    ,EXTRACT(YEAR FROM ModifiedDate) AS year
    ,CustomerID
    ,COUNT(DISTINCT SalesOrderID) AS sales_cnt
  FROM `adventureworks2019.Sales.SalesOrderHeader`
  WHERE Status = 5 
    AND EXTRACT(YEAR FROM ModifiedDate) = 2014  
  GROUP BY 1,2,3
),

row_num_info AS (
  SELECT
    *,
    ROW_NUMBER() 
      OVER (PARTITION BY CustomerID 
            ORDER BY year, month) AS row_nm
  FROM info 
),

first_order AS (
  SELECT 
    CustomerID
    ,year AS year_join
    ,month AS month_join
  FROM row_num_info
  WHERE row_nm = 1
),

all_join AS (
  SELECT 
    a.CustomerID
    ,a.year
    ,a.month
    ,b.month_join
    ,CONCAT('M','-', a.month - b.month_join) AS month_diff 
  FROM info a
  JOIN first_order b 
    ON a.CustomerID = b.CustomerID
  WHERE a.month >= b.month_join AND a.year = b.year_join
)

SELECT
  month_join
  ,month_diff
  ,COUNT(DISTINCT CustomerID) AS customer_cnt
FROM all_join
GROUP BY 1,2
ORDER BY 1,2;

/*  Question-06: Trend of Stock level & MoM diff % by all product in 2011. If %gr rate is null then 0. Round to 1 decimal	"Product Name*/


WITH raw_data AS (
  SELECT
    a.Name AS Name
    ,EXTRACT(MONTH FROM b.ModifiedDate) AS month
    ,EXTRACT(YEAR FROM b.ModifiedDate) AS year
    ,SUM(b.StockedQty) AS Stock_qty
  FROM `adventureworks2019.Production.Product` a
  JOIN `adventureworks2019.Production.WorkOrder` b 
    ON a.ProductID = b.ProductID
  WHERE EXTRACT(YEAR FROM b.ModifiedDate) = 2011
  GROUP BY Name, month, year
),
stock_previous AS (
  SELECT
    Name
    ,month
    ,year
    ,Stock_qty
    ,LEAD(Stock_qty) OVER(PARTITION BY Name ORDER BY month DESC) AS Stock_prv
  FROM raw_data
)
SELECT
  Name
  ,month
  ,year
  ,Stock_qty
  ,Stock_prv
  ,ROUND(
    CASE 
      WHEN Stock_prv IS NULL OR Stock_qty = 0 THEN 0
      ELSE ((Stock_qty / Stock_prv) -1) * 100
    END, 1) AS diff
FROM stock_previous
ORDER BY Name;

-- /* Question-07: Calc Ratio of Stock / Sales in 2011 by product name, by month*/

WITH sale_info AS (
  SELECT
    EXTRACT(MONTH FROM a.ModifiedDate) AS month
    ,EXTRACT(YEAR FROM a.ModifiedDate) AS year
    ,a.ProductID
    ,b.Name
   , SUM(a.OrderQty) AS sales_cnt
  FROM `adventureworks2019.Sales.SalesOrderDetail` a
  LEFT JOIN `adventureworks2019.Production.Product` b
    ON a.ProductID = b.ProductID
  WHERE EXTRACT(YEAR FROM a.ModifiedDate) = 2011
  GROUP BY 
    EXTRACT(MONTH FROM a.ModifiedDate)
    ,EXTRACT(YEAR FROM a.ModifiedDate)
    ,a.ProductID, b.Name
),

stock_info AS (
  SELECT
    EXTRACT(MONTH FROM c.ModifiedDate) AS month
    ,EXTRACT(YEAR FROM c.ModifiedDate) AS year
    ,c.ProductID
    ,d.Name
    ,SUM(c.StockedQty) AS stock_cnt
  FROM `adventureworks2019.Production.WorkOrder` c
  LEFT JOIN `adventureworks2019.Production.Product` d
    ON c.ProductID = d.ProductID
  WHERE EXTRACT(YEAR FROM c.ModifiedDate) = 2011
  GROUP BY 
    EXTRACT(MONTH FROM c.ModifiedDate)
    ,EXTRACT(YEAR FROM c.ModifiedDate)
    ,c.ProductID, d.Name
)

SELECT
  COALESCE(s.month, t.month) AS month,
  COALESCE(s.year, t.year) AS year,
  COALESCE(s.ProductID, t.ProductID) AS ProductID,
  COALESCE(s.Name, t.Name) AS Name,
  COALESCE(s.sales_cnt, 0) AS Order_Qty,
  COALESCE(t.stock_cnt, 0) AS Stock_Qty,
  ROUND(COALESCE(t.stock_cnt, 0) / NULLIF(COALESCE(s.sales_cnt, 0), 0), 1) AS Ratio
FROM sale_info s
FULL JOIN stock_info t
  ON s.ProductID = t.ProductID 
  AND s.month = t.month 
  AND s.year = t.year
ORDER BY month DESC, Ratio DESC;

-- /* Question-08: No of order and value at Pending status in 2014

SELECT
  EXTRACT(YEAR FROM ModifiedDate) AS year
  ,Status
  ,COUNT(DISTINCT PurchaseOrderID) AS order_Cnt
  , SUM(TotalDue) AS value
FROM `adventureworks2019.Purchasing.PurchaseOrderHeader` 
WHERE EXTRACT(YEAR FROM ModifiedDate) = 2014
  AND Status = 1
GROUP BY EXTRACT(YEAR FROM ModifiedDate), Status;




