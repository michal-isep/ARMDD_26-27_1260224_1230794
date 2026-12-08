UPDATE dbo.etl_RunLog
SET EndTime = SYSDATETIME(), Status = 'SUCCESS',
    RowsExtracted = (SELECT COUNT(*) FROM dbo.stg_Customers)
                  + (SELECT COUNT(*) FROM dbo.stg_Products)
                  + (SELECT COUNT(*) FROM dbo.stg_Suppliers)
                  + (SELECT COUNT(*) FROM dbo.stg_Employees)
                  + (SELECT COUNT(*) FROM dbo.stg_Invoices)
                  + (SELECT COUNT(*) FROM dbo.stg_InvoiceLines)
WHERE RunID = ?;
