IF NOT EXISTS (SELECT name FROM sys.tables WHERE name = 'stg_InvoiceLinesDQP')
BEGIN
	CREATE TABLE dbo.stg_InvoiceLinesDQP (
	    DQPID               INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_stg_InvoiceLinesDQP PRIMARY KEY,
	    invoice_line_stamp_id NVARCHAR(40) NULL,
	    invoice_stamp_id    NVARCHAR(40)   NULL,
	    product             NVARCHAR(40)   NULL,
	    quantity            NVARCHAR(40)   NULL,
	    unit_price          NVARCHAR(40)   NULL,
	    line_total          NVARCHAR(40)   NULL,
	    line_vat            NVARCHAR(40)   NULL,
	    create_datetime     NVARCHAR(40)   NULL,
	    last_update_datetime NVARCHAR(40)  NULL,
	    DQP                 NVARCHAR(200)  NOT NULL,     -- e.g. 'L02: product not found'
	    DQPDate             DATETIME       NOT NULL CONSTRAINT DF_stg_InvoiceLinesDQP_Date DEFAULT GETDATE(),
	    RunID               INT            NULL
	);
END
