IF NOT EXISTS (SELECT name FROM sys.tables WHERE name = 'CustomerDuplicate_Lookup')
BEGIN
	CREATE TABLE dbo.CustomerDuplicate_Lookup (
	    SourceCustomerID    NUMERIC(10,0) NOT NULL CONSTRAINT PK_CustomerDuplicate_Lookup PRIMARY KEY,
	    SurvivorCustomerID  NUMERIC(10,0) NOT NULL,
	    MatchRule           NVARCHAR(30)  NOT NULL,   -- SELF | SAME_NIF | FUZZY_NAME_ZIP
	    MatchScore          DECIMAL(5,4)  NULL,       -- similarity from SSIS Fuzzy Grouping
	    RunID               INT           NULL
	);
END
