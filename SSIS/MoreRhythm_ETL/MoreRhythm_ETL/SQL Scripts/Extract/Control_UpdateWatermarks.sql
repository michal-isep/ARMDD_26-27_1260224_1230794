DECLARE @RunID INT = ?;
UPDATE lc
SET    LastUpdatedAt = ISNULL(x.MaxUpdatedAt, lc.LastUpdatedAt),
       LastRunID     = @RunID,
       LastRunTime   = SYSDATETIME()
FROM   dbo.etl_LoadControl lc
LEFT JOIN (
        SELECT 'customers'      AS SourceTable, MAX(UpdatedAt) AS MaxUpdatedAt FROM dbo.stg_Customers
  UNION ALL SELECT 'products',       MAX(UpdatedAt) FROM dbo.stg_Products
  UNION ALL SELECT 'suplliers',      MAX(UpdatedAt) FROM dbo.stg_Suppliers
  UNION ALL SELECT 'employees',      MAX(UpdatedAt) FROM dbo.stg_Employees
  UNION ALL SELECT 'invoices',       MAX(UpdatedAt) FROM dbo.stg_Invoices
  UNION ALL SELECT 'invoices_lines', MAX(UpdatedAt) FROM dbo.stg_InvoiceLines
) x ON x.SourceTable = lc.SourceTable;
