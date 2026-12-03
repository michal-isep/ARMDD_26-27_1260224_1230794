IF NOT EXISTS (SELECT name FROM sys.tables WHERE name = 'stg_Invoices')
BEGIN
	CREATE TABLE dbo.stg_Invoices (
	    InvoiceID           VARCHAR(25)    NOT NULL,    -- invoices.invoice_stamp_id (trimmed)
	    InvoiceDate         DATE           NOT NULL,
	    CustomerID          NUMERIC(10,0)  NOT NULL,    -- source customer id
	    SurvivorCustomerID  NUMERIC(10,0)  NULL,        -- after de-duplication
	    EmployeeID          NUMERIC(6,0)   NOT NULL,
	    PaymentDate         DATE           NULL,
	    CurrencySource      VARCHAR(11)    NOT NULL,    -- as in source (e.g. 'EURO')
	    CurrencyCode        CHAR(3)        NOT NULL,    -- ISO code (EUR, GBP, ...)
	    ExchangeRateToEUR   DECIMAL(19,10) NOT NULL,
	    ProductsTotal       DECIMAL(19,6)  NOT NULL,    -- original currency (header value)
	    ShippingCost        DECIMAL(19,6)  NOT NULL,    -- original currency (after correction rule S1)
	    TotalForVAT         DECIMAL(19,6)  NOT NULL,
	    VATValue            DECIMAL(19,6)  NOT NULL,
	    FinalTotal          DECIMAL(19,6)  NOT NULL,
	    SumLinesTotal       DECIMAL(19,6)  NULL,        -- SUM(line_total) - used for allocation
	    ShippingCostEUR     DECIMAL(19,6)  NULL,
	    QualityFlags        VARCHAR(200)   NULL,        -- auto-corrected issues (audit trail)
	    CreatedAt           DATETIME2(0)   NOT NULL,
	    UpdatedAt           DATETIME2(0)   NOT NULL,
	    RunID               INT            NULL,
	    CONSTRAINT PK_stg_Invoices PRIMARY KEY (InvoiceID)
	);
END
