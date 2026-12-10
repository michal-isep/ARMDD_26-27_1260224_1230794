IF NOT EXISTS (SELECT name FROM sys.tables WHERE name = 'stg_CustomerMatchBase')
BEGIN
	-- A9: every customer ever extracted (latest version), kept between runs,
	-- so new customers are also compared with customers loaded in earlier runs
	CREATE TABLE dbo.stg_CustomerMatchBase (
	    CustomerID          NUMERIC(10,0) NOT NULL CONSTRAINT PK_stg_CustomerMatchBase PRIMARY KEY,
	    CustomerNameNorm    NVARCHAR(55)  NULL,
	    AddressNorm         NVARCHAR(55)  NULL,
	    ZipCode             VARCHAR(10)   NULL,
	    TaxNumber           VARCHAR(20)   NULL,
	    IsTaxNumberValid    BIT           NULL,
	    PhoneDigits         VARCHAR(20)   NULL,
	    MobileDigits        VARCHAR(20)   NULL,
	    Phone               VARCHAR(20)   NULL,
	    Mobile              VARCHAR(20)   NULL,
	    Email               VARCHAR(45)   NULL,
	    ContactName         NVARCHAR(30)  NULL,
	    Address             NVARCHAR(55)  NULL,
	    Completeness        INT           NOT NULL DEFAULT 0,   -- filled contact/identity fields (0-6)
	    Matchable           BIT           NOT NULL DEFAULT 1,   -- 0 = internal / generic customer
	    CreatedAt           DATETIME2(0)  NULL,
	    UpdatedAt           DATETIME2(0)  NULL,
	    RunID               INT           NULL
	);
END
