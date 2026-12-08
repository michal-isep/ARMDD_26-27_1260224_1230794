SELECT  MAX(CASE WHEN SourceTable = 'customers'      THEN CAST(LastUpdatedAt AS datetime) END) AS WM_Customers,
        MAX(CASE WHEN SourceTable = 'products'       THEN CAST(LastUpdatedAt AS datetime) END) AS WM_Products,
        MAX(CASE WHEN SourceTable = 'suplliers'      THEN CAST(LastUpdatedAt AS datetime) END) AS WM_Suppliers,
        MAX(CASE WHEN SourceTable = 'employees'      THEN CAST(LastUpdatedAt AS datetime) END) AS WM_Employees,
        MAX(CASE WHEN SourceTable = 'invoices'       THEN CAST(LastUpdatedAt AS datetime) END) AS WM_Invoices,
        MAX(CASE WHEN SourceTable = 'invoices_lines' THEN CAST(LastUpdatedAt AS datetime) END) AS WM_InvoiceLines
FROM dbo.etl_LoadControl;
