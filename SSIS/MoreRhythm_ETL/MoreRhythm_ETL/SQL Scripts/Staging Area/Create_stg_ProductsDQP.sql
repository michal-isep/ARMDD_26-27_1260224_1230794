IF NOT EXISTS (SELECT name FROM sys.tables WHERE name = 'stg_ProductsDQP')
BEGIN
	CREATE TABLE dbo.stg_ProductsDQP (
	    DQPID               INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_stg_ProductsDQP PRIMARY KEY,
	    reference           NVARCHAR(40)   NULL,
	    designation         NVARCHAR(100)  NULL,
	    family              NVARCHAR(40)   NULL,
	    category            NVARCHAR(20)   NULL,
	    supplyer            NVARCHAR(20)   NULL,
	    current_sell_price  NVARCHAR(40)   NULL,
	    vat_rate            NVARCHAR(20)   NULL,
	    DQP                 NVARCHAR(200)  NOT NULL,     -- e.g. 'P01: product without designation/family/category'
	    DQPDate             DATETIME       NOT NULL CONSTRAINT DF_stg_ProductsDQP_Date DEFAULT GETDATE(),
	    RunID               INT            NULL
	);
END
