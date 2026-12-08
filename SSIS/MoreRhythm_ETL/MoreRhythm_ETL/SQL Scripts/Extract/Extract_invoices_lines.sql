-- Parameter0 = WM_InvoiceLines, Parameter1 = WM_Invoices
-- a line is extracted when the line itself OR its invoice changed
SELECT  CAST(LTRIM(RTRIM(l.invoice_line_stamp_id)) AS VARCHAR(25)) AS InvoiceLineID,
        CAST(LTRIM(RTRIM(l.invoice_stamp_id)) AS VARCHAR(25))      AS InvoiceID,
        CAST(LTRIM(RTRIM(l.product)) AS VARCHAR(18))               AS ProductID,
        CAST(ABS(l.quantity)   AS DECIMAL(14,4))                   AS Quantity,
        CAST(ABS(l.unit_price) AS DECIMAL(19,6))                   AS UnitPrice,
        CAST(ABS(l.line_total) AS DECIMAL(19,6))                   AS LineTotal,
        CAST(ABS(l.line_vat)   AS DECIMAL(19,6))                   AS LineVAT,
        CAST(CASE WHEN l.line_total = 0 THEN NULL
                  ELSE ROUND(ABS(l.line_vat) / ABS(l.line_total) * 100, 2) END AS DECIMAL(5,2)) AS VATRate,
        CAST(CAST(l.create_date AS datetime) + CAST(l.create_time AS datetime) AS datetime2(0))           AS CreatedAt,
        CAST(CAST(l.last_update_date AS datetime) + CAST(l.last_update_time AS datetime) AS datetime2(0)) AS UpdatedAt
FROM    dbo.invoices_lines l
JOIN    dbo.invoices i ON i.invoice_stamp_id = l.invoice_stamp_id
WHERE   CAST(CAST(l.last_update_date AS datetime) + CAST(l.last_update_time AS datetime) AS datetime2(0)) > ?
   OR   CAST(CAST(i.last_update_date AS datetime) + CAST(i.last_update_time AS datetime) AS datetime2(0)) > ?
