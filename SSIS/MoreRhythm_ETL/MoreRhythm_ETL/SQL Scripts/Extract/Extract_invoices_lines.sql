-- Parameter0 = WM_InvoiceLines, Parameter1 = WM_Invoices
-- a line is extracted when the line itself OR its invoice changed
-- A10: the invoice also counts as changed when any of its lines changed -> all lines of a changed invoice
--      are extracted, so the shipping allocation always sees the whole invoice
SELECT  CAST(LTRIM(RTRIM(l.invoice_line_stamp_id)) AS VARCHAR(25)) AS InvoiceLineID,
        CAST(LTRIM(RTRIM(l.invoice_stamp_id)) AS VARCHAR(25))      AS InvoiceID,
        CAST(LTRIM(RTRIM(l.product)) AS VARCHAR(18))               AS ProductID,
        CAST(ABS(l.quantity)   AS DECIMAL(14,4))                   AS Quantity,
        CAST(ABS(l.unit_price) AS DECIMAL(19,6))                   AS UnitPrice,
        CAST(ABS(l.line_total) AS DECIMAL(19,6))                   AS LineTotal,
        -- L05: missing VAT is recomputed from the product VAT rate
        CAST(COALESCE(ABS(l.line_vat), ROUND(ABS(l.line_total) * p.vat_rate / 100, 2)) AS DECIMAL(19,6)) AS LineVAT,
        CAST(CASE WHEN l.line_total = 0 THEN NULL
                  ELSE ROUND(COALESCE(ABS(l.line_vat), ABS(l.line_total) * p.vat_rate / 100) / ABS(l.line_total) * 100, 2)
             END AS DECIMAL(5,2)) AS VATRate,
        CAST(CAST(l.create_date AS datetime) + CAST(l.create_time AS datetime) AS datetime2(0))           AS CreatedAt,
        CAST(CAST(l.last_update_date AS datetime) + CAST(l.last_update_time AS datetime) AS datetime2(0)) AS UpdatedAt,
        -- A8: corrections noted for the audit trail
        CAST(NULLIF(CONCAT(
             CASE WHEN l.quantity < 0 OR l.unit_price < 0 THEN 'L01;' END,
             CASE WHEN l.line_vat IS NULL THEN 'L05-recomputed;'
                  WHEN p.vat_rate IS NOT NULL AND ABS(ABS(l.line_vat) - ABS(l.line_total) * p.vat_rate / 100) > 0.01
                  THEN 'L05;' END), '') AS VARCHAR(200)) AS QualityFlags,
        -- A8: reject rules (NULL = valid row, otherwise the row goes to stg_InvoiceLinesDQP)
        CAST(CASE WHEN p.reference IS NULL THEN N'L02: product not found'
                  WHEN NULLIF(LTRIM(RTRIM(p.designation)), '') IS NULL THEN N'L02: product was rejected (P01)'
                  WHEN ABS(ABS(l.quantity) * ABS(l.unit_price) - ABS(l.line_total)) > 0.01
                  THEN N'L03: quantity x unit price does not match line total'
                  WHEN i.invoice_date IS NULL OR i.invoice_date > CAST(GETDATE() AS date)
                    OR c.number IS NULL OR e.number IS NULL
                  THEN N'L04: invoice was rejected' END AS NVARCHAR(200)) AS DQP
FROM    dbo.invoices_lines l
JOIN    dbo.invoices i ON i.invoice_stamp_id = l.invoice_stamp_id
LEFT JOIN dbo.products  p ON RTRIM(p.reference) = RTRIM(l.product)
LEFT JOIN dbo.customers c ON c.number = i.customer
LEFT JOIN dbo.employees e ON e.number = i.employee
WHERE   CAST(CAST(l.last_update_date AS datetime) + CAST(l.last_update_time AS datetime) AS datetime2(0)) > ?
   OR   GREATEST(CAST(CAST(i.last_update_date AS datetime) + CAST(i.last_update_time AS datetime) AS datetime2(0)),
                 (SELECT MAX(CAST(CAST(x.last_update_date AS datetime) + CAST(x.last_update_time AS datetime) AS datetime2(0)))
                  FROM dbo.invoices_lines x WHERE x.invoice_stamp_id = i.invoice_stamp_id)) > ?
