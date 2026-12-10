DECLARE @RunID INT = ?;
DECLARE @Rejected INT =
        (SELECT COUNT(*) FROM dbo.stg_CustomersDQP    WHERE RunID = @RunID)
      + (SELECT COUNT(*) FROM dbo.stg_ProductsDQP     WHERE RunID = @RunID)
      + (SELECT COUNT(*) FROM dbo.stg_InvoicesDQP     WHERE RunID = @RunID)
      + (SELECT COUNT(*) FROM dbo.stg_InvoiceLinesDQP WHERE RunID = @RunID);
DECLARE @Loaded INT =
        (SELECT COUNT(*) FROM dbo.stg_Customers)
      + (SELECT COUNT(*) FROM dbo.stg_Products)
      + (SELECT COUNT(*) FROM dbo.stg_Suppliers)
      + (SELECT COUNT(*) FROM dbo.stg_Employees)
      + (SELECT COUNT(*) FROM dbo.stg_Invoices)
      + (SELECT COUNT(*) FROM dbo.stg_InvoiceLines);
UPDATE dbo.etl_RunLog
SET    EndTime = SYSDATETIME(), Status = 'SUCCESS',
       RowsExtracted = @Loaded + @Rejected,   -- everything read from the source
       RowsRejected  = @Rejected,             -- sent to the stg_*DQP tables (A8)
       RowsLoaded    = @Loaded                -- kept in the stg_* tables
WHERE  RunID = @RunID;
