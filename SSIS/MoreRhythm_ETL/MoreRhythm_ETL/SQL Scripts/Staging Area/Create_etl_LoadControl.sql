IF NOT EXISTS (SELECT name FROM sys.tables WHERE name = 'etl_LoadControl')
BEGIN
	CREATE TABLE dbo.etl_LoadControl (
	    SourceTable      VARCHAR(50)  NOT NULL CONSTRAINT PK_etl_LoadControl PRIMARY KEY,
	    LastUpdatedAt    DATETIME2(0) NOT NULL CONSTRAINT DF_etl_LoadControl_Last DEFAULT '1900-01-01',
	    LastRunID        INT          NULL,
	    LastRunTime      DATETIME2(0) NULL
	);
	INSERT INTO dbo.etl_LoadControl (SourceTable)
	VALUES ('customers'),('invoices'),('invoices_lines'),('products'),('suplliers'),('employees');
END
