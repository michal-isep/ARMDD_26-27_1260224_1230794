IF NOT EXISTS (SELECT name FROM sys.tables WHERE name = 'etl_RunLog')
BEGIN
	CREATE TABLE dbo.etl_RunLog (
	    RunID            INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_etl_RunLog PRIMARY KEY,
	    PackageName      NVARCHAR(128)     NOT NULL,
	    StartTime        DATETIME2(0)      NOT NULL CONSTRAINT DF_etl_RunLog_Start DEFAULT SYSDATETIME(),
	    EndTime          DATETIME2(0)      NULL,
	    Status           VARCHAR(10)       NOT NULL CONSTRAINT DF_etl_RunLog_Status DEFAULT 'RUNNING'
	                     CONSTRAINT CK_etl_RunLog_Status CHECK (Status IN ('RUNNING','SUCCESS','FAILED')),
	    RowsExtracted    INT               NULL,
	    RowsRejected     INT               NULL,
	    RowsLoaded       INT               NULL
	);
END
