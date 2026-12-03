IF NOT EXISTS (SELECT name FROM sys.tables WHERE name = 'stg_Employees')
BEGIN
	CREATE TABLE dbo.stg_Employees (
	    EmployeeID          NUMERIC(6,0)   NOT NULL CONSTRAINT PK_stg_Employees PRIMARY KEY,
	    EmployeeCode        VARCHAR(20)    NOT NULL,
	    EmployeeName        NVARCHAR(30)   NOT NULL,
	    EmployeeGroup       NVARCHAR(20)   NULL,
	    Department          NVARCHAR(20)   NULL,
	    ManagerID           NUMERIC(6,0)   NULL,
	    ManagerName         NVARCHAR(30)   NULL,
	    Email               VARCHAR(100)   NULL,
	    CreatedAt           DATETIME2(0)   NULL,
	    UpdatedAt           DATETIME2(0)   NULL,
	    RunID               INT            NULL
	);
END
