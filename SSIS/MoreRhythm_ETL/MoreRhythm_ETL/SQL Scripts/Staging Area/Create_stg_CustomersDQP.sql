IF NOT EXISTS (SELECT name FROM sys.tables WHERE name = 'stg_CustomersDQP')
BEGIN
	CREATE TABLE dbo.stg_CustomersDQP (
	    DQPID               INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_stg_CustomersDQP PRIMARY KEY,
	    number              NVARCHAR(20)   NULL,
	    name                NVARCHAR(100)  NULL,
	    taxpayer_number     NVARCHAR(40)   NULL,
	    phone               NVARCHAR(60)   NULL,
	    mobile              NVARCHAR(45)   NULL,
	    contact             NVARCHAR(60)   NULL,
	    email               NVARCHAR(100)  NULL,
	    address             NVARCHAR(100)  NULL,
	    clity               NVARCHAR(60)   NULL,
	    zip_code            NVARCHAR(60)   NULL,
	    zone                NVARCHAR(20)   NULL,
	    type                NVARCHAR(40)   NULL,
	    seller              NVARCHAR(20)   NULL,
	    segment             NVARCHAR(40)   NULL,
	    create_datetime     NVARCHAR(40)   NULL,
	    last_update_datetime NVARCHAR(40)  NULL,
	    DQP                 NVARCHAR(200)  NOT NULL,     -- e.g. 'C01: customer name is missing'
	    DQPDate             DATETIME       NOT NULL CONSTRAINT DF_stg_CustomersDQP_Date DEFAULT GETDATE(),
	    RunID               INT            NULL
	);
END
