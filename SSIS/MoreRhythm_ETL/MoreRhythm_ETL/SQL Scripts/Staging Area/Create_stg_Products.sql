IF NOT EXISTS (SELECT name FROM sys.tables WHERE name = 'stg_Products')
BEGIN
	CREATE TABLE dbo.stg_Products (
	    ProductID           VARCHAR(18)    NOT NULL CONSTRAINT PK_stg_Products PRIMARY KEY,
	    ProductName         NVARCHAR(60)   NOT NULL,
	    FamilyCode          VARCHAR(18)    NULL,
	    FamilyName          NVARCHAR(60)   NULL,
	    FamilyClassification NVARCHAR(20)  NULL,
	    CategoryCode        INT            NULL,
	    CategoryName        NVARCHAR(35)   NULL,
	    SupplierID          NUMERIC(10,0)  NULL,
	    Classification      NVARCHAR(20)   NULL,
	    CurrentSellPrice    DECIMAL(19,6)  NULL,        -- divided by 1,000,000 (scale error in source)
	    LastCostPrice       DECIMAL(19,6)  NULL,        -- divided by 1,000,000
	    VATRate             DECIMAL(5,2)   NULL,
	    CreatedAt           DATETIME2(0)   NULL,
	    UpdatedAt           DATETIME2(0)   NULL,
	    RunID               INT            NULL
	);
END
