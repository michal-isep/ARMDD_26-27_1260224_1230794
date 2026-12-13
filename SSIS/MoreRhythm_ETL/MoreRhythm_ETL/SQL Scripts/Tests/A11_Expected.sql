-- A11: expected results of the Power BI analyses (Person A), straight from the Data Mart.
-- Run in SSMS after the full ETL; every Power BI visual must show the same totals.
USE MoreRhythm_DataMart;
SET NOCOUNT ON;
PRINT '== 1: sales incl VAT, H1 2025, by customer zone x category';
SELECT c.Zone, p.CategoryName, SUM(f.LineAmountWithVATStandardCurrency) SalesInclVAT
FROM FactSales f JOIN DimDate d ON d.DateKey=f.DateKey JOIN DimCustomer c ON c.CustomerKey=f.CustomerKey JOIN DimProduct p ON p.ProductKey=f.ProductKey
WHERE d.Year=2025 AND d.Semester=1 GROUP BY c.Zone, p.CategoryName ORDER BY 1,2;
SELECT SUM(f.LineAmountWithVATStandardCurrency) Total1 FROM FactSales f JOIN DimDate d ON d.DateKey=f.DateKey WHERE d.Year=2025 AND d.Semester=1;
PRINT '== 2: shipping, Feb 2025, by customer city x family';
SELECT c.City, p.FamilyName, SUM(f.ShippingCostAllocatedStandardCurrency) Shipping
FROM FactSales f JOIN DimDate d ON d.DateKey=f.DateKey JOIN DimCustomer c ON c.CustomerKey=f.CustomerKey JOIN DimProduct p ON p.ProductKey=f.ProductKey
WHERE d.Year=2025 AND d.Month=2 GROUP BY c.City, p.FamilyName ORDER BY 1,2;
SELECT SUM(f.ShippingCostAllocatedStandardCurrency) Total2 FROM FactSales f JOIN DimDate d ON d.DateKey=f.DateKey WHERE d.Year=2025 AND d.Month=2;
PRINT '== 3: quantity, Q1 2025, by supplier x employee';
SELECT s.SupplierName, e.EmployeeName, SUM(f.Quantity) Qty
FROM FactSales f JOIN DimDate d ON d.DateKey=f.DateKey JOIN DimSupplier s ON s.SupplierKey=f.SupplierKey JOIN DimEmployee e ON e.EmployeeKey=f.EmployeeKey
WHERE d.Year=2025 AND d.Quarter=1 GROUP BY s.SupplierName, e.EmployeeName ORDER BY 1,2;
SELECT SUM(f.Quantity) Total3 FROM FactSales f JOIN DimDate d ON d.DateKey=f.DateKey WHERE d.Year=2025 AND d.Quarter=1;
PRINT '== 4: sales excl VAT and VAT, 2025, by customer x employee (totals)';
SELECT COUNT(*) cells, SUM(x.s) SalesExclVAT, SUM(x.v) VAT FROM (SELECT c.CustomerName, e.EmployeeName, SUM(f.LineAmountWithoutVATStandardCurrency) s, SUM(f.VATAmountStandardCurrency) v
FROM FactSales f JOIN DimDate d ON d.DateKey=f.DateKey JOIN DimCustomer c ON c.CustomerKey=f.CustomerKey JOIN DimEmployee e ON e.EmployeeKey=f.EmployeeKey
WHERE d.Year=2025 GROUP BY c.CustomerName, e.EmployeeName) x;
PRINT '== 9: categories Ar/Cordas/Membranas, 2025: by zone and by quarter';
SELECT c.Zone, SUM(f.LineAmountWithoutVATStandardCurrency) SalesExclVAT, SUM(f.ShippingCostAllocatedStandardCurrency) Shipping
FROM FactSales f JOIN DimDate d ON d.DateKey=f.DateKey JOIN DimCustomer c ON c.CustomerKey=f.CustomerKey JOIN DimProduct p ON p.ProductKey=f.ProductKey
WHERE d.Year=2025 AND p.CategoryName IN ('Ar','Cordas','Membranas') GROUP BY c.Zone ORDER BY 1;
SELECT d.Quarter, SUM(f.LineAmountWithoutVATStandardCurrency) SalesExclVAT, SUM(f.ShippingCostAllocatedStandardCurrency) Shipping
FROM FactSales f JOIN DimDate d ON d.DateKey=f.DateKey JOIN DimProduct p ON p.ProductKey=f.ProductKey
WHERE d.Year=2025 AND p.CategoryName IN ('Ar','Cordas','Membranas') GROUP BY d.Quarter ORDER BY 1;
PRINT '== O1 monthly sales excl VAT 2025 (Year>Quarter>Month)';
SELECT d.Quarter, d.Month, d.MonthName, SUM(f.LineAmountWithoutVATStandardCurrency) Sales FROM FactSales f JOIN DimDate d ON d.DateKey=f.DateKey WHERE d.Year=2025 GROUP BY d.Quarter, d.Month, d.MonthName ORDER BY d.Month;
PRINT '== O2 by category: qty, sales, top family';
SELECT p.CategoryName, SUM(f.Quantity) Qty, SUM(f.LineAmountWithoutVATStandardCurrency) Sales, COUNT(DISTINCT p.ProductKey) products FROM FactSales f JOIN DimProduct p ON p.ProductKey=f.ProductKey GROUP BY p.CategoryName ORDER BY Sales DESC;
PRINT '== O3 employee hierarchy, share';
SELECT e.Department, e.Role, e.EmployeeName, SUM(f.LineAmountWithoutVATStandardCurrency) Sales, CAST(100.0*SUM(f.LineAmountWithoutVATStandardCurrency)/SUM(SUM(f.LineAmountWithoutVATStandardCurrency)) OVER () AS DECIMAL(5,1)) Pct FROM FactSales f JOIN DimEmployee e ON e.EmployeeKey=f.EmployeeKey GROUP BY e.Department, e.Role, e.EmployeeName ORDER BY 1,2,3;
PRINT '== O4 customer rank inside zone';
SELECT * FROM (SELECT c.Zone, c.City, c.CustomerName, SUM(f.LineAmountWithVATStandardCurrency) Sales, RANK() OVER (PARTITION BY c.Zone ORDER BY SUM(f.LineAmountWithVATStandardCurrency) DESC) RankInZone FROM FactSales f JOIN DimCustomer c ON c.CustomerKey=f.CustomerKey GROUP BY c.Zone, c.City, c.CustomerName) x WHERE RankInZone<=2 ORDER BY Zone, RankInZone;
PRINT '== O5 running total and month-over-month';
SELECT Month, Sales, SUM(Sales) OVER (ORDER BY Month) YTD, CAST(100.0*(Sales-LAG(Sales) OVER (ORDER BY Month))/LAG(Sales) OVER (ORDER BY Month) AS DECIMAL(6,1)) MoMPct FROM (SELECT d.Month, SUM(f.LineAmountWithVATStandardCurrency) Sales FROM FactSales f JOIN DimDate d ON d.DateKey=f.DateKey WHERE d.Year=2025 GROUP BY d.Month) m ORDER BY Month;
