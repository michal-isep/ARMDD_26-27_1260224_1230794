IF NOT EXISTS (SELECT name FROM sys.tables WHERE name = 'Currency_Lookup')
BEGIN
	CREATE TABLE dbo.Currency_Lookup (
	    SourceCurrency   NVARCHAR(11)   NOT NULL CONSTRAINT PK_Currency_Lookup PRIMARY KEY,  -- invoices.currency
	    CurrencyCode     NCHAR(3)       NOT NULL
	);
	INSERT INTO dbo.Currency_Lookup (SourceCurrency, CurrencyCode)
	VALUES (N'EURO', N'EUR'), (N'EUR', N'EUR'), (N'LIBRA', N'GBP'), (N'GBP', N'GBP');   -- future UK branch
END
