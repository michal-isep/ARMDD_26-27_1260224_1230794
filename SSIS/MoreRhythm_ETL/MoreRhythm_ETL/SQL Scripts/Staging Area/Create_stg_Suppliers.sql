IF NOT EXISTS (SELECT name FROM sys.tables WHERE name = 'stg_Suppliers')
BEGIN
	CREATE TABLE dbo.stg_Suppliers (
	    SupplierID          NUMERIC(10,0)  NOT NULL CONSTRAINT PK_stg_Suppliers PRIMARY KEY,
	    SupplierName        NVARCHAR(55)   NOT NULL,
	    TaxNumber           VARCHAR(20)    NULL,
	    City                NVARCHAR(43)   NULL,
	    ZipCode             VARCHAR(10)    NULL,
	    Country             NVARCHAR(30)   NULL,
	    ZoneCode            NUMERIC(5,0)   NULL,
	    ZoneName            NVARCHAR(50)   NULL,
	    SupplierType        NVARCHAR(20)   NULL,
	    Nationality         NVARCHAR(20)   NULL,
	    CreatedAt           DATETIME2(0)   NULL,
	    UpdatedAt           DATETIME2(0)   NULL,
	    RunID               INT            NULL
	);
END
