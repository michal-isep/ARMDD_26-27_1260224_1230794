IF NOT EXISTS (SELECT name FROM sys.tables WHERE name = 'stg_Suppliers')
BEGIN
	CREATE TABLE dbo.stg_Suppliers (
	    SupplierID          NUMERIC(10,0)  NOT NULL CONSTRAINT PK_stg_Suppliers PRIMARY KEY,
	    SupplierName        NVARCHAR(55)   NOT NULL,
	    TaxNumber           VARCHAR(20)    NULL,
	    Phone               VARCHAR(60)    NULL,
	    Mobile              VARCHAR(45)    NULL,
	    Email               VARCHAR(45)    NULL,
	    ContactName         NVARCHAR(30)   NULL,
	    ContactPosition     NVARCHAR(15)   NULL,
	    Address             NVARCHAR(55)   NULL,
	    City                NVARCHAR(43)   NULL,
	    ZipCode             VARCHAR(10)    NULL,
	    Country             NVARCHAR(30)   NULL,
	    ZoneCode            NUMERIC(5,0)   NULL,
	    ZoneName            NVARCHAR(50)   NULL,
	    SupplierType        NVARCHAR(20)   NULL,
	    Nationality         NVARCHAR(20)   NULL,
	    PaymentTerms        NUMERIC(3,0)   NULL,        -- days_pay_invoices
	    CreatedAt           DATETIME2(0)   NULL,
	    UpdatedAt           DATETIME2(0)   NULL,
	    RunID               INT            NULL
	);
END
-- columns added after the first version: add them to databases created before
IF COL_LENGTH('dbo.stg_Suppliers', 'Phone') IS NULL
	ALTER TABLE dbo.stg_Suppliers ADD
	    Phone           VARCHAR(60)  NULL,
	    Mobile          VARCHAR(45)  NULL,
	    Email           VARCHAR(45)  NULL,
	    ContactName     NVARCHAR(30) NULL,
	    ContactPosition NVARCHAR(15) NULL,
	    Address         NVARCHAR(55) NULL,
	    PaymentTerms    NUMERIC(3,0) NULL;
