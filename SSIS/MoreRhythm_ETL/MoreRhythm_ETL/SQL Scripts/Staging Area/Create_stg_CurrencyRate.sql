IF NOT EXISTS (SELECT name FROM sys.tables WHERE name = 'stg_CurrencyRate')
BEGIN
	CREATE TABLE dbo.stg_CurrencyRate (
	    CurrencyCode     NCHAR(3)       NOT NULL,
	    RateDate         DATE           NOT NULL,
	    RateToEUR        DECIMAL(18,6)  NOT NULL CONSTRAINT CK_stg_CurrencyRate_Pos CHECK (RateToEUR > 0),
	    CONSTRAINT PK_stg_CurrencyRate PRIMARY KEY (CurrencyCode, RateDate)
	);
END
