SELECT  CAST(e.number AS NUMERIC(6,0))                             AS EmployeeID,
        CAST(LTRIM(RTRIM(e.code)) AS VARCHAR(20))                  AS EmployeeCode,
        CAST(LTRIM(RTRIM(e.name)) AS NVARCHAR(30))                 AS EmployeeName,
        CAST(LTRIM(RTRIM(e.[group])) AS NVARCHAR(20))              AS EmployeeGroup,
        CAST(LTRIM(RTRIM(e.departament)) AS NVARCHAR(20))          AS Department,
        CAST(e.chief AS NUMERIC(6,0))                              AS ManagerID,
        CAST(LTRIM(RTRIM(m.name)) AS NVARCHAR(30))                 AS ManagerName,
        CAST(NULLIF(LTRIM(RTRIM(e.email)), '') AS VARCHAR(100))    AS Email,
        CAST(CAST(e.create_date AS datetime) + CAST(e.create_time AS datetime) AS datetime2(0))           AS CreatedAt,
        CAST(CAST(e.last_update_date AS datetime) + CAST(e.last_update_time AS datetime) AS datetime2(0)) AS UpdatedAt
FROM    dbo.employees e
LEFT JOIN dbo.employees m ON m.number = e.chief
WHERE   CAST(CAST(e.last_update_date AS datetime) + CAST(e.last_update_time AS datetime) AS datetime2(0)) > ?
