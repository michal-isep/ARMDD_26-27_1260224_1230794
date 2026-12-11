DECLARE @RunID INT = ?;
/* =====================================================================================
   A10: exchange rate per invoice, shipping allocation per line, EUR measures.
   Runs after Cleanse Staging (rule S1 already corrected ShippingCost).
   ===================================================================================== */

-- 1. I09: no rate for a foreign currency -> REJECT the invoice and (L04) its lines
DECLARE @Rejected TABLE (InvoiceID VARCHAR(25) PRIMARY KEY);
INSERT INTO @Rejected (InvoiceID)
SELECT i.InvoiceID FROM dbo.stg_Invoices i
WHERE  i.CurrencyCode <> 'EUR'
  AND  NOT EXISTS (SELECT 1 FROM dbo.stg_CurrencyRate cr
                   WHERE cr.CurrencyCode = i.CurrencyCode AND cr.RateDate <= i.InvoiceDate);

INSERT INTO dbo.stg_InvoicesDQP (invoice_stamp_id, invoice_date, customer, employee, payment_date, currency,
       products_total, shipping_cost, total_for_vat, vat_value, final_total, create_datetime, last_update_datetime, DQP, RunID)
SELECT i.InvoiceID, CONVERT(NVARCHAR(40), i.InvoiceDate, 23), CONVERT(NVARCHAR(20), i.CustomerID), CONVERT(NVARCHAR(20), i.EmployeeID),
       CONVERT(NVARCHAR(40), i.PaymentDate, 23), i.CurrencySource, CONVERT(NVARCHAR(40), i.ProductsTotal), CONVERT(NVARCHAR(40), i.ShippingCost),
       CONVERT(NVARCHAR(40), i.TotalForVAT), CONVERT(NVARCHAR(40), i.VATValue), CONVERT(NVARCHAR(40), i.FinalTotal),
       CONVERT(NVARCHAR(40), i.CreatedAt, 120), CONVERT(NVARCHAR(40), i.UpdatedAt, 120),
       N'I09: no exchange rate for the currency on the invoice date', @RunID
FROM   dbo.stg_Invoices i JOIN @Rejected r ON r.InvoiceID = i.InvoiceID;

INSERT INTO dbo.stg_InvoiceLinesDQP (invoice_line_stamp_id, invoice_stamp_id, product, quantity, unit_price, line_total, line_vat,
       create_datetime, last_update_datetime, DQP, RunID)
SELECT l.InvoiceLineID, l.InvoiceID, l.ProductID, CONVERT(NVARCHAR(40), l.Quantity), CONVERT(NVARCHAR(40), l.UnitPrice),
       CONVERT(NVARCHAR(40), l.LineTotal), CONVERT(NVARCHAR(40), l.LineVAT),
       CONVERT(NVARCHAR(40), l.CreatedAt, 120), CONVERT(NVARCHAR(40), l.UpdatedAt, 120),
       N'L04: invoice was rejected (I09)', @RunID
FROM   dbo.stg_InvoiceLines l JOIN @Rejected r ON r.InvoiceID = l.InvoiceID;

DELETE l FROM dbo.stg_InvoiceLines l JOIN @Rejected r ON r.InvoiceID = l.InvoiceID;
DELETE i FROM dbo.stg_Invoices     i JOIN @Rejected r ON r.InvoiceID = i.InvoiceID;

-- 2. Exchange rate of the invoice date: the last published rate on or before that day
--    (the ECB publishes no rates on weekends and holidays -> the previous working day is used)
UPDATE i
SET    ExchangeRateToEUR = CASE WHEN i.CurrencyCode = 'EUR' THEN 1 ELSE ISNULL(r.RateToEUR, 1) END
FROM   dbo.stg_Invoices i
OUTER APPLY (SELECT TOP 1 cr.RateToEUR
             FROM   dbo.stg_CurrencyRate cr
             WHERE  cr.CurrencyCode = i.CurrencyCode AND cr.RateDate <= i.InvoiceDate
             ORDER BY cr.RateDate DESC) r;

-- 3. Shipping per line, proportional to the line total:
--    ShippingAllocated = ROUND(ShippingCost * LineTotal / SUM(LineTotal), 6)
--    (an invoice whose lines are all 0 splits the shipping equally)
UPDATE l
SET    ShippingAllocated = ROUND(CASE WHEN x.SumLines = 0 THEN i.ShippingCost / x.Cnt
                                      ELSE i.ShippingCost * l.LineTotal / x.SumLines END, 6)
FROM   dbo.stg_InvoiceLines l
JOIN   dbo.stg_Invoices i ON i.InvoiceID = l.InvoiceID
JOIN  (SELECT InvoiceID, SUM(LineTotal) AS SumLines, COUNT(*) AS Cnt
       FROM dbo.stg_InvoiceLines GROUP BY InvoiceID) x ON x.InvoiceID = l.InvoiceID;

-- 4. EUR measures: amount * ExchangeRateToEUR (6 decimals)
UPDATE i SET ShippingCostEUR = ROUND(i.ShippingCost * i.ExchangeRateToEUR, 6)
FROM   dbo.stg_Invoices i;

UPDATE l
SET    UnitPriceEUR         = ROUND(l.UnitPrice * i.ExchangeRateToEUR, 6),
       LineTotalEUR         = ROUND(l.LineTotal * i.ExchangeRateToEUR, 6),
       LineVATEUR           = ROUND(l.LineVAT   * i.ExchangeRateToEUR, 6),
       LineTotalWithVATEUR  = ROUND((l.LineTotal + l.LineVAT) * i.ExchangeRateToEUR, 6),
       ShippingAllocatedEUR = ROUND(l.ShippingAllocated * i.ExchangeRateToEUR, 6)
FROM   dbo.stg_InvoiceLines l
JOIN   dbo.stg_Invoices i ON i.InvoiceID = l.InvoiceID;

-- 5. Rounding residual: the lines must add up exactly to the invoice shipping (original and EUR).
--    The difference goes to the largest line of the invoice.
WITH ranked AS (
    SELECT l.InvoiceLineID, l.InvoiceID,
           ROW_NUMBER() OVER (PARTITION BY l.InvoiceID ORDER BY l.LineTotal DESC, l.InvoiceLineID) AS rn
    FROM   dbo.stg_InvoiceLines l
), diff AS (
    SELECT i.InvoiceID,
           i.ShippingCost    - SUM(l.ShippingAllocated)    AS Res,
           i.ShippingCostEUR - SUM(l.ShippingAllocatedEUR) AS ResEUR
    FROM   dbo.stg_Invoices i JOIN dbo.stg_InvoiceLines l ON l.InvoiceID = i.InvoiceID
    GROUP BY i.InvoiceID, i.ShippingCost, i.ShippingCostEUR
)
UPDATE l
SET    ShippingAllocated    = l.ShippingAllocated    + d.Res,
       ShippingAllocatedEUR = l.ShippingAllocatedEUR + d.ResEUR
FROM   dbo.stg_InvoiceLines l
JOIN   ranked r ON r.InvoiceLineID = l.InvoiceLineID AND r.rn = 1
JOIN   diff d   ON d.InvoiceID = l.InvoiceID
WHERE  d.Res <> 0 OR d.ResEUR <> 0;
