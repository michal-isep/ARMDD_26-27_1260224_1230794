-- A8 verification queries: run in SSMS on MoreRhythm_StagingArea after Load Staging Area.
USE MoreRhythm_StagingArea;

-- 1. Run log: RowsExtracted = RowsLoaded + RowsRejected
SELECT TOP 2 RunID, Status, RowsExtracted, RowsRejected, RowsLoaded, StartTime, EndTime
FROM dbo.etl_RunLog ORDER BY RunID DESC;

-- 2. Rejected rows (REJECT): expected Z001 and CORSR with rule P01
SELECT reference, designation, family, category, DQP, DQPDate, RunID FROM dbo.stg_ProductsDQP;
SELECT 'stg_CustomersDQP' AS DQPTable, COUNT(*) AS Rows FROM dbo.stg_CustomersDQP
UNION ALL SELECT 'stg_ProductsDQP', COUNT(*) FROM dbo.stg_ProductsDQP
UNION ALL SELECT 'stg_InvoicesDQP', COUNT(*) FROM dbo.stg_InvoicesDQP
UNION ALL SELECT 'stg_InvoiceLinesDQP', COUNT(*) FROM dbo.stg_InvoiceLinesDQP;

-- 3. Customer corrections (AUTO-CORRECT C02, C03, C04, C08) and flag C07
SELECT CustomerID, CustomerName, CustomerNameNorm, TaxNumber, IsTaxNumberValid, Email, City, ZoneName, Country
FROM dbo.stg_Customers WHERE CustomerID IN (2, 5, 20, 21, 24, 25, 26) ORDER BY CustomerID;

-- 4. Supplier corrections (S02)
SELECT SupplierID, SupplierName, City, ZoneName, Country FROM dbo.stg_Suppliers WHERE SupplierID IN (3, 10, 13);

-- 5. Invoice corrections and flags (I04 corrected, I05 / I07 flagged, I06 EURO -> EUR)
SELECT InvoiceID, CurrencySource, CurrencyCode, ProductsTotal, ShippingCost, TotalForVAT, SumLinesTotal, QualityFlags
FROM dbo.stg_Invoices WHERE QualityFlags IS NOT NULL;

-- 6. Invoice lines with a corrected sign (L01)
SELECT InvoiceLineID, InvoiceID, ProductID, Quantity, UnitPrice, LineTotal, QualityFlags
FROM dbo.stg_InvoiceLines WHERE QualityFlags IS NOT NULL;
