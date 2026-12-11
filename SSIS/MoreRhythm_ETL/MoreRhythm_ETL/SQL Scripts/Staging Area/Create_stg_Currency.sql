IF NOT EXISTS (SELECT name FROM sys.tables WHERE name = 'stg_Currency')
BEGIN
	-- Currencies that can appear in the sales (the source only stores the text, e.g. 'EURO').
	-- Name and symbol for DimCurrency; CurrencyCode is the business key (stg_Invoices.CurrencyCode).
	CREATE TABLE dbo.stg_Currency (
	    CurrencyCode     CHAR(3)        NOT NULL CONSTRAINT PK_stg_Currency PRIMARY KEY,   -- ISO 4217
	    CurrencyName     NVARCHAR(50)   NOT NULL,
	    Symbol           NVARCHAR(5)    NULL
	);
	-- symbols as character codes (8364 = euro sign, 163 = pound sign), safe in any file encoding
	INSERT INTO dbo.stg_Currency (CurrencyCode, CurrencyName, Symbol)
	VALUES ('EUR', N'Euro', NCHAR(8364)),
	       ('GBP', N'Pound sterling', NCHAR(163));   -- future UK branch (see Currency_Lookup)
END
