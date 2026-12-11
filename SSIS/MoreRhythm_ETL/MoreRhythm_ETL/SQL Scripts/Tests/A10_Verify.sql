-- A10 verification queries: run in SSMS on MoreRhythm_StagingArea after a FULL load of Load Staging Area.
USE MoreRhythm_StagingArea;

-- 1. Rates loaded from Files\CurrencyRates.csv (EUR = 1, GBP = 1 / ECB rate)
SELECT CurrencyCode, COUNT(*) AS Rates, MIN(RateDate) AS FirstDate, MAX(RateDate) AS LastDate,
       MIN(RateToEUR) AS MinRate, MAX(RateToEUR) AS MaxRate
FROM   dbo.stg_CurrencyRate GROUP BY CurrencyCode;

-- 2. Shipping check: the lines add up exactly to the invoices (original currency and EUR)
WITH a AS (SELECT InvoiceID, SUM(ShippingAllocated) AS s, SUM(ShippingAllocatedEUR) AS se
           FROM dbo.stg_InvoiceLines GROUP BY InvoiceID)
SELECT COUNT(*) AS Invoices,
       SUM(i.ShippingCost) AS InvoiceShipping, SUM(a.s) AS AllocatedShipping,
       SUM(i.ShippingCostEUR) AS InvoiceShippingEUR, SUM(a.se) AS AllocatedShippingEUR,
       SUM(CASE WHEN i.ShippingCost <> a.s OR i.ShippingCostEUR <> a.se THEN 1 ELSE 0 END) AS Mismatches
FROM   dbo.stg_Invoices i JOIN a ON a.InvoiceID = i.InvoiceID;

-- 3. The two invoices corrected by rule S1 (I04) and their lines
SELECT i.InvoiceID, i.QualityFlags, i.ProductsTotal, i.TotalForVAT, i.ShippingCost,
       l.InvoiceLineID, l.LineTotal, l.ShippingAllocated
FROM   dbo.stg_Invoices i JOIN dbo.stg_InvoiceLines l ON l.InvoiceID = i.InvoiceID
WHERE  i.QualityFlags LIKE '%I04%'
ORDER BY i.InvoiceID, l.LineTotal DESC;

-- 4. EUR measures of one invoice (rate 1 for EUR invoices)
SELECT TOP 5 l.InvoiceLineID, i.CurrencyCode, i.ExchangeRateToEUR, l.UnitPrice, l.UnitPriceEUR, l.LineTotal, l.LineTotalEUR,
       l.LineVAT, l.LineVATEUR, l.LineTotalWithVATEUR, l.ShippingAllocatedEUR
FROM   dbo.stg_InvoiceLines l JOIN dbo.stg_Invoices i ON i.InvoiceID = l.InvoiceID
ORDER BY l.InvoiceID, l.InvoiceLineID;

-- 5. Lines without EUR values (expected 0)
SELECT COUNT(*) AS Lines,
       SUM(CASE WHEN UnitPriceEUR IS NULL OR LineTotalEUR IS NULL OR LineVATEUR IS NULL
                  OR LineTotalWithVATEUR IS NULL OR ShippingAllocatedEUR IS NULL THEN 1 ELSE 0 END) AS LinesWithoutEUR
FROM   dbo.stg_InvoiceLines;
