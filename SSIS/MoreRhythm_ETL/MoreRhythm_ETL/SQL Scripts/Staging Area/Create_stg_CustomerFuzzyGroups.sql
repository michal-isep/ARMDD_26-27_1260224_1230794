IF NOT EXISTS (SELECT name FROM sys.tables WHERE name = 'stg_CustomerFuzzyGroups')
BEGIN
	-- A9: output of the SSIS Fuzzy Grouping (one row per matchable customer)
	CREATE TABLE dbo.stg_CustomerFuzzyGroups (
	    CustomerID          NUMERIC(10,0) NOT NULL,
	    CustomerNameNorm    NVARCHAR(55)  NULL,
	    ZipCode             VARCHAR(10)   NULL,
	    KeyIn               INT           NULL,    -- _key_in : id of the row
	    KeyOut              INT           NULL,    -- _key_out: id of the group's canonical row
	    Score               REAL          NULL     -- _score  : similarity to the canonical row (1 = identical)
	);
END
