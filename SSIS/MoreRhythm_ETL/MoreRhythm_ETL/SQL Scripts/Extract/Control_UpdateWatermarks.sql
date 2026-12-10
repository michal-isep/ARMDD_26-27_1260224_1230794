DECLARE @RunID INT = ?;
UPDATE lc
SET    LastUpdatedAt = ISNULL(x.MaxUpdatedAt, lc.LastUpdatedAt),
       LastRunID     = @RunID,
       LastRunTime   = SYSDATETIME()
FROM   dbo.etl_LoadControl lc
LEFT JOIN (
  SELECT SourceTable, MAX(MaxUpdatedAt) AS MaxUpdatedAt FROM (
        SELECT 'customers'      AS SourceTable, MAX(UpdatedAt) AS MaxUpdatedAt FROM dbo.stg_Customers
  UNION ALL SELECT 'products',       MAX(UpdatedAt) FROM dbo.stg_Products
  UNION ALL SELECT 'suplliers',      MAX(UpdatedAt) FROM dbo.stg_Suppliers
  UNION ALL SELECT 'employees',      MAX(UpdatedAt) FROM dbo.stg_Employees
  UNION ALL SELECT 'invoices',       MAX(UpdatedAt) FROM dbo.stg_Invoices
  UNION ALL SELECT 'invoices_lines', MAX(UpdatedAt) FROM dbo.stg_InvoiceLines
  -- A8: rejected rows were read too, so they also move the watermark (otherwise they are re-read every run)
  UNION ALL SELECT 'customers',      MAX(TRY_CAST(last_update_datetime AS datetime2(0))) FROM dbo.stg_CustomersDQP    WHERE RunID = @RunID
  UNION ALL SELECT 'invoices',       MAX(TRY_CAST(last_update_datetime AS datetime2(0))) FROM dbo.stg_InvoicesDQP     WHERE RunID = @RunID
  UNION ALL SELECT 'invoices_lines', MAX(TRY_CAST(last_update_datetime AS datetime2(0))) FROM dbo.stg_InvoiceLinesDQP WHERE RunID = @RunID
) x0
GROUP BY SourceTable
) x ON x.SourceTable = lc.SourceTable;
