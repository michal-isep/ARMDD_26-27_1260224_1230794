TRUNCATE TABLE dbo.stg_Customers;
TRUNCATE TABLE dbo.stg_Products;
TRUNCATE TABLE dbo.stg_Suppliers;
TRUNCATE TABLE dbo.stg_Employees;
TRUNCATE TABLE dbo.stg_Invoices;
TRUNCATE TABLE dbo.stg_InvoiceLines;
-- A10: the rate file is small and always reloaded in full
TRUNCATE TABLE dbo.stg_CurrencyRate;
