-- A8: corrections (AUTO-CORRECT) and flags (FLAG) on the rows that A7 has just extracted.
-- Rows that cannot be repaired were already sent to the stg_*DQP tables inside the data flows.
-- Rule codes refer to the report, section 7.1.
DECLARE @RunID INT = ?;

/* ============================== CUSTOMERS ============================== */
-- C02: placeholder tax numbers ('0', '00', '000000000') mean "no tax number"
UPDATE dbo.stg_Customers SET TaxNumber = NULL
WHERE  TaxNumber NOT LIKE '%[^0]%';

-- C03: e-mail without the name@domain.tld shape is not usable
UPDATE dbo.stg_Customers SET Email = NULL
WHERE  Email NOT LIKE '%_@_%._%';

-- C04: zone missing
UPDATE dbo.stg_Customers
SET    ZoneName = ISNULL(ZoneName, N'Unknown'),
       Country  = ISNULL(Country,  N'Unknown')
WHERE  ZoneName IS NULL OR Country IS NULL;

-- C08: city missing -> take it from the zip text (e.g. "Alcobendas - Madrid, Espana" -> Alcobendas), else 'Unknown'
UPDATE dbo.stg_Customers
SET    City = ISNULL(NULLIF(LTRIM(RTRIM(LEFT(ZipLocality, PATINDEX('%[-,]%', ZipLocality + '-') - 1))), ''), N'Unknown')
WHERE  City IS NULL;

-- C07: Portuguese NIF check digit (modulo 11) -> FLAG only, used later to choose the survivor (A9)
UPDATE c
SET    IsTaxNumberValid = CASE WHEN x.WeightedSum IS NULL THEN 0
                               WHEN CASE WHEN x.WeightedSum % 11 < 2 THEN 0 ELSE 11 - x.WeightedSum % 11 END
                                    = CAST(SUBSTRING(c.TaxNumber, 9, 1) AS INT) THEN 1
                               ELSE 0 END
FROM   dbo.stg_Customers c
CROSS APPLY (SELECT CASE WHEN c.TaxNumber LIKE '[0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9]' THEN
                      9 * CAST(SUBSTRING(c.TaxNumber, 1, 1) AS INT) + 8 * CAST(SUBSTRING(c.TaxNumber, 2, 1) AS INT)
                    + 7 * CAST(SUBSTRING(c.TaxNumber, 3, 1) AS INT) + 6 * CAST(SUBSTRING(c.TaxNumber, 4, 1) AS INT)
                    + 5 * CAST(SUBSTRING(c.TaxNumber, 5, 1) AS INT) + 4 * CAST(SUBSTRING(c.TaxNumber, 6, 1) AS INT)
                    + 3 * CAST(SUBSTRING(c.TaxNumber, 7, 1) AS INT) + 2 * CAST(SUBSTRING(c.TaxNumber, 8, 1) AS INT)
                    END AS WeightedSum) x;
UPDATE dbo.stg_Customers SET IsTaxNumberValid = NULL WHERE TaxNumber IS NULL;

-- Name used for duplicate matching (A9): upper case, no accents, no punctuation,
-- abbreviations expanded, legal suffixes removed, single spaces
UPDATE dbo.stg_Customers
SET    CustomerNameNorm = ' ' + REPLACE(REPLACE(REPLACE(
           TRANSLATE(UPPER(CustomerName),
                     N'ÁÀÂÃÄÉÈÊËÍÌÎÏÓÒÔÕÖÚÙÛÜÇÑ.,;:-''"&()/',
                     N'AAAAAEEEEIIIIOOOOOUUUUCN           '),
           ' ', '<>'), '><', ''), '<>', ' ') + ' ';
UPDATE dbo.stg_Customers
SET    CustomerNameNorm = REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(CustomerNameNorm,
           ' N ', ' NOSSA '), ' SRA ', ' SENHORA '), ' R ', ' RUA '), ' AV ', ' AVENIDA '),
           ' LDA ', ' '), ' S A ', ' '), ' UNIPESSOAL ', ' ');
UPDATE dbo.stg_Customers
SET    CustomerNameNorm = LEFT(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(CustomerNameNorm, ' ', '<>'), '><', ''), '<>', ' '))), 55);

/* ============================== SUPPLIERS ============================== */
-- S02: zone / city missing
UPDATE dbo.stg_Suppliers
SET    City     = ISNULL(City,     N'Unknown'),
       ZoneName = ISNULL(ZoneName, N'Unknown'),
       Country  = ISNULL(Country,  N'Unknown')
WHERE  City IS NULL OR ZoneName IS NULL OR Country IS NULL;

/* ============================== INVOICES =============================== */
-- I06: currency -> ISO code through Currency_Lookup ('EURO' -> 'EUR')
UPDATE i SET CurrencyCode = cl.CurrencyCode
FROM   dbo.stg_Invoices i
JOIN   dbo.Currency_Lookup cl ON cl.SourceCurrency = UPPER(i.CurrencySource);

-- I06: unknown currency -> REJECT the invoice and (L04) all its lines
DECLARE @Rejected TABLE (InvoiceID VARCHAR(25) PRIMARY KEY);
INSERT INTO @Rejected (InvoiceID)
SELECT i.InvoiceID FROM dbo.stg_Invoices i
WHERE  NOT EXISTS (SELECT 1 FROM dbo.Currency_Lookup cl WHERE cl.SourceCurrency = UPPER(i.CurrencySource));

INSERT INTO dbo.stg_InvoicesDQP (invoice_stamp_id, invoice_date, customer, employee, payment_date, currency,
       products_total, shipping_cost, total_for_vat, vat_value, final_total, create_datetime, last_update_datetime, DQP, RunID)
SELECT i.InvoiceID, CONVERT(NVARCHAR(40), i.InvoiceDate, 23), CONVERT(NVARCHAR(20), i.CustomerID), CONVERT(NVARCHAR(20), i.EmployeeID),
       CONVERT(NVARCHAR(40), i.PaymentDate, 23), i.CurrencySource, CONVERT(NVARCHAR(40), i.ProductsTotal), CONVERT(NVARCHAR(40), i.ShippingCost),
       CONVERT(NVARCHAR(40), i.TotalForVAT), CONVERT(NVARCHAR(40), i.VATValue), CONVERT(NVARCHAR(40), i.FinalTotal),
       CONVERT(NVARCHAR(40), i.CreatedAt, 120), CONVERT(NVARCHAR(40), i.UpdatedAt, 120),
       N'I06: unknown currency (not in Currency_Lookup)', @RunID
FROM   dbo.stg_Invoices i JOIN @Rejected r ON r.InvoiceID = i.InvoiceID;

INSERT INTO dbo.stg_InvoiceLinesDQP (invoice_line_stamp_id, invoice_stamp_id, product, quantity, unit_price, line_total, line_vat,
       create_datetime, last_update_datetime, DQP, RunID)
SELECT l.InvoiceLineID, l.InvoiceID, l.ProductID, CONVERT(NVARCHAR(40), l.Quantity), CONVERT(NVARCHAR(40), l.UnitPrice),
       CONVERT(NVARCHAR(40), l.LineTotal), CONVERT(NVARCHAR(40), l.LineVAT),
       CONVERT(NVARCHAR(40), l.CreatedAt, 120), CONVERT(NVARCHAR(40), l.UpdatedAt, 120),
       N'L04: invoice was rejected (I06)', @RunID
FROM   dbo.stg_InvoiceLines l JOIN @Rejected r ON r.InvoiceID = l.InvoiceID;

DELETE l FROM dbo.stg_InvoiceLines l JOIN @Rejected r ON r.InvoiceID = l.InvoiceID;
DELETE i FROM dbo.stg_Invoices     i JOIN @Rejected r ON r.InvoiceID = i.InvoiceID;

-- I04 (rule S1): shipping must be total_for_vat - products_total -> AUTO-CORRECT and note it
UPDATE dbo.stg_Invoices
SET    QualityFlags = CONCAT(QualityFlags, 'I04;'),
       ShippingCost = TotalForVAT - ProductsTotal
WHERE  ABS(ShippingCost - (TotalForVAT - ProductsTotal)) > 0.01;

-- I05: header products total differs from the sum of the lines -> FLAG (the lines are used for the fact)
UPDATE dbo.stg_Invoices SET QualityFlags = CONCAT(QualityFlags, 'I05;')
WHERE  SumLinesTotal IS NOT NULL AND ABS(ProductsTotal - SumLinesTotal) > 0.01;

-- I07: record created before its invoice date -> FLAG
UPDATE dbo.stg_Invoices SET QualityFlags = CONCAT(QualityFlags, 'I07;')
WHERE  CAST(CreatedAt AS DATE) < InvoiceDate;

-- I08: payment date before invoice date -> FLAG
UPDATE dbo.stg_Invoices SET QualityFlags = CONCAT(QualityFlags, 'I08;')
WHERE  PaymentDate < InvoiceDate;

-- I09: created after updated -> FLAG
UPDATE dbo.stg_Invoices SET QualityFlags = CONCAT(QualityFlags, 'I09;')
WHERE  CreatedAt > UpdatedAt;
