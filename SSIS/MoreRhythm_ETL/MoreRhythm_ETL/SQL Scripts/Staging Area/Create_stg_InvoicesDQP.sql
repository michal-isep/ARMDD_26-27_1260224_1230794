IF NOT EXISTS (SELECT name FROM sys.tables WHERE name = 'stg_InvoicesDQP')
BEGIN
	CREATE TABLE dbo.stg_InvoicesDQP (
	    DQPID               INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_stg_InvoicesDQP PRIMARY KEY,
	    invoice_stamp_id    NVARCHAR(40)   NULL,
	    invoice_date        NVARCHAR(40)   NULL,
	    customer            NVARCHAR(20)   NULL,
	    employee            NVARCHAR(20)   NULL,
	    payment_date        NVARCHAR(40)   NULL,
	    currency            NVARCHAR(20)   NULL,
	    products_total      NVARCHAR(40)   NULL,
	    shipping_cost       NVARCHAR(40)   NULL,
	    total_for_vat       NVARCHAR(40)   NULL,
	    vat_value           NVARCHAR(40)   NULL,
	    final_total         NVARCHAR(40)   NULL,
	    create_datetime     NVARCHAR(40)   NULL,
	    last_update_datetime NVARCHAR(40)  NULL,
	    DQP                 NVARCHAR(200)  NOT NULL,     -- e.g. 'I03: customer not found'
	    DQPDate             DATETIME       NOT NULL CONSTRAINT DF_stg_InvoicesDQP_Date DEFAULT GETDATE(),
	    RunID               INT            NULL
	);
END
