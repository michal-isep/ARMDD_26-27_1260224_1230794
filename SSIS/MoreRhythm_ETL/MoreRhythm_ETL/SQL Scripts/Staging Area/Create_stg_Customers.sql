IF NOT EXISTS (SELECT name FROM sys.tables WHERE name = 'stg_Customers')
BEGIN
	CREATE TABLE dbo.stg_Customers (
	    CustomerID          NUMERIC(10,0) NOT NULL,     -- customers.number
	    SurvivorCustomerID  NUMERIC(10,0) NULL,         -- filled by de-duplication
	    CustomerName        NVARCHAR(55)  NOT NULL,     -- trimmed, proper case
	    CustomerNameNorm    NVARCHAR(55)  NULL,         -- upper, no accents/punctuation/legal suffix (matching key)
	    TaxNumber           VARCHAR(20)   NULL,         -- trimmed; NULL when placeholder (blank/zeros)
	    IsTaxNumberValid    BIT           NULL,         -- PT NIF modulo-11 check digit
	    Phone               VARCHAR(20)   NULL,         -- digits only
	    Mobile              VARCHAR(20)   NULL,         -- digits only
	    ContactName         NVARCHAR(30)  NULL,
	    Email               VARCHAR(45)   NULL,         -- NULL when invalid format
	    Address             NVARCHAR(55)  NULL,
	    City                NVARCHAR(43)  NULL,         -- customers.clity
	    ZipCode             VARCHAR(10)   NULL,         -- "NNNN-NNN" (PT) or foreign postal code
	    ZipLocality         NVARCHAR(40)  NULL,         -- text after the zip code
	    Country             NVARCHAR(30)  NULL,         -- derived: Portugal / Espanha (from zone)
	    ZoneCode            NUMERIC(5,0)  NULL,
	    ZoneName            NVARCHAR(50)  NULL,         -- zones.zone (Norte, Centro, Sul, Ilhas, Espanha)
	    CustomerType        NVARCHAR(20)  NOT NULL,     -- Cliente Final, Revendedor, Funcionário, Interno
	    Segment             NVARCHAR(25)  NOT NULL,     -- Alto, Médio, Baixo
	    SellerCode          NUMERIC(4,0)  NULL,
	    DaysToPay           NUMERIC(3,0)  NULL,
	    BBAN                VARCHAR(28)   NULL,
	    CreatedAt           DATETIME2(0)  NOT NULL,     -- create_date + create_time
	    UpdatedAt           DATETIME2(0)  NOT NULL,     -- last_update_date + last_update_time
	    RunID               INT           NULL,
	    CONSTRAINT PK_stg_Customers PRIMARY KEY (CustomerID)
	);
END
