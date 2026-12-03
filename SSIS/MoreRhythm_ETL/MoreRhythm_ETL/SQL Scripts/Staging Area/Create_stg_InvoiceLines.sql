IF NOT EXISTS (SELECT name FROM sys.tables WHERE name = 'stg_InvoiceLines')
BEGIN
	CREATE TABLE dbo.stg_InvoiceLines (
	    InvoiceLineID       VARCHAR(25)    NOT NULL,    -- invoices_lines.invoice_line_stamp_id
	    InvoiceID           VARCHAR(25)    NOT NULL,
	    ProductID           VARCHAR(18)    NOT NULL,    -- products.reference (trimmed)
	    Quantity            DECIMAL(14,4)  NOT NULL,    -- ABS() applied (sign errors)
	    UnitPrice           DECIMAL(19,6)  NOT NULL,    -- ABS() applied, original currency
	    LineTotal           DECIMAL(19,6)  NOT NULL,    -- excl. VAT, original currency
	    LineVAT             DECIMAL(19,6)  NOT NULL,
	    VATRate             DECIMAL(5,2)   NULL,        -- LineVAT / LineTotal * 100
	    ShippingAllocated   DECIMAL(19,6)  NULL,        -- share of invoice shipping (see report)
	    -- EUR-standardised measures (amount * ExchangeRateToEUR)
	    UnitPriceEUR        DECIMAL(19,6)  NULL,
	    LineTotalEUR        DECIMAL(19,6)  NULL,
	    LineVATEUR          DECIMAL(19,6)  NULL,
	    LineTotalWithVATEUR DECIMAL(19,6)  NULL,
	    ShippingAllocatedEUR DECIMAL(19,6) NULL,
	    QualityFlags        VARCHAR(200)   NULL,
	    CreatedAt           DATETIME2(0)   NOT NULL,
	    UpdatedAt           DATETIME2(0)   NOT NULL,
	    RunID               INT            NULL,
	    CONSTRAINT PK_stg_InvoiceLines PRIMARY KEY (InvoiceLineID)
	);
	CREATE INDEX IX_stg_InvoiceLines_Invoice ON dbo.stg_InvoiceLines (InvoiceID);
END
