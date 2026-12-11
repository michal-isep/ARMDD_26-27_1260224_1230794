SELECT  CAST(LTRIM(RTRIM(i.invoice_stamp_id)) AS VARCHAR(25))     AS InvoiceID,
        i.invoice_date                                             AS InvoiceDate,
        CAST(i.customer AS NUMERIC(10,0))                          AS CustomerID,
        CAST(i.employee AS NUMERIC(6,0))                           AS EmployeeID,
        i.payment_date                                             AS PaymentDate,
        CAST(LTRIM(RTRIM(i.currency)) AS VARCHAR(11))              AS CurrencySource,
        CAST(CASE UPPER(LTRIM(RTRIM(i.currency))) WHEN 'EURO' THEN 'EUR' WHEN 'LIBRA' THEN 'GBP'
             ELSE LEFT(UPPER(LTRIM(RTRIM(i.currency))), 3) END AS CHAR(3)) AS CurrencyCode,
        CAST(1 AS DECIMAL(19,10))                                  AS ExchangeRateToEUR,   -- real rate set in A10
        CAST(i.products_total AS DECIMAL(19,6))                    AS ProductsTotal,
        CAST(i.shipping_cost  AS DECIMAL(19,6))                    AS ShippingCost,
        CAST(i.total_for_vat  AS DECIMAL(19,6))                    AS TotalForVAT,
        CAST(i.vat_value      AS DECIMAL(19,6))                    AS VATValue,
        CAST(i.final_total    AS DECIMAL(19,6))                    AS FinalTotal,
        CAST((SELECT SUM(ABS(l.line_total)) FROM dbo.invoices_lines l
              WHERE l.invoice_stamp_id = i.invoice_stamp_id) AS DECIMAL(19,6)) AS SumLinesTotal,
        CAST(CAST(i.create_date AS datetime) + CAST(i.create_time AS datetime) AS datetime2(0))           AS CreatedAt,
        -- A10: last change of the invoice OR any of its lines, so a changed invoice is always extracted complete
        GREATEST(CAST(CAST(i.last_update_date AS datetime) + CAST(i.last_update_time AS datetime) AS datetime2(0)),
                 (SELECT MAX(CAST(CAST(x.last_update_date AS datetime) + CAST(x.last_update_time AS datetime) AS datetime2(0)))
                  FROM dbo.invoices_lines x WHERE x.invoice_stamp_id = i.invoice_stamp_id)) AS UpdatedAt,
        -- A8: reject rules (NULL = valid row, otherwise the row goes to stg_InvoicesDQP)
        CAST(CASE WHEN i.invoice_date IS NULL OR i.invoice_date > CAST(GETDATE() AS date)
                  THEN N'I01: invoice date is missing or in the future'
                  WHEN NOT EXISTS (SELECT 1 FROM dbo.invoices_lines l WHERE l.invoice_stamp_id = i.invoice_stamp_id)
                  THEN N'I02: invoice without lines'
                  WHEN c.number IS NULL THEN N'I03: customer not found'
                  WHEN e.number IS NULL THEN N'I03: employee not found' END AS NVARCHAR(200)) AS DQP
FROM    dbo.invoices i
LEFT JOIN dbo.customers c ON c.number = i.customer
LEFT JOIN dbo.employees e ON e.number = i.employee
WHERE   GREATEST(CAST(CAST(i.last_update_date AS datetime) + CAST(i.last_update_time AS datetime) AS datetime2(0)),
                 (SELECT MAX(CAST(CAST(x.last_update_date AS datetime) + CAST(x.last_update_time AS datetime) AS datetime2(0)))
                  FROM dbo.invoices_lines x WHERE x.invoice_stamp_id = i.invoice_stamp_id)) > ?
