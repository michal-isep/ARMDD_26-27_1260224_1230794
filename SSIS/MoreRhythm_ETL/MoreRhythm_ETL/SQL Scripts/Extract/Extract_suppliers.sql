SELECT  CAST(s.number AS NUMERIC(10,0))                            AS SupplierID,
        CAST(LTRIM(RTRIM(s.name)) AS NVARCHAR(55))                 AS SupplierName,
        CAST(NULLIF(LTRIM(RTRIM(s.taxpayer_number)), '') AS VARCHAR(20)) AS TaxNumber,
        CAST(NULLIF(LTRIM(RTRIM(s.phone)), '') AS VARCHAR(60))     AS Phone,
        CAST(NULLIF(LTRIM(RTRIM(s.mobile)), '') AS VARCHAR(45))    AS Mobile,
        CAST(NULLIF(LTRIM(RTRIM(s.email)), '') AS VARCHAR(45))     AS Email,
        CAST(NULLIF(LTRIM(RTRIM(s.contact)), '') AS NVARCHAR(30))  AS ContactName,
        CAST(NULLIF(LTRIM(RTRIM(s.contact_position)), '') AS NVARCHAR(15)) AS ContactPosition,
        CAST(NULLIF(LTRIM(RTRIM(s.address)), '') AS NVARCHAR(55))  AS Address,
        CAST(NULLIF(LTRIM(RTRIM(s.city)), '') AS NVARCHAR(43))     AS City,
        CAST(LEFT(LTRIM(s.zip_code), CHARINDEX(' ', LTRIM(s.zip_code) + ' ') - 1) AS VARCHAR(10)) AS ZipCode,
        CAST(CASE WHEN z.zone LIKE 'Espanha%' THEN 'Espanha' WHEN s.zone IS NULL THEN NULL ELSE 'Portugal' END AS NVARCHAR(30)) AS Country,
        CAST(s.zone AS NUMERIC(5,0))                               AS ZoneCode,
        CAST(LTRIM(RTRIM(z.zone)) AS NVARCHAR(50))                 AS ZoneName,
        CAST(NULLIF(LTRIM(RTRIM(s.type)), '') AS NVARCHAR(20))     AS SupplierType,
        CAST(NULLIF(LTRIM(RTRIM(s.nationality)), '') AS NVARCHAR(20)) AS Nationality,
        CAST(s.days_pay_invoices AS NUMERIC(3,0))                  AS PaymentTerms,
        CAST(CAST(s.create_date AS datetime) + CAST(s.create_time AS datetime) AS datetime2(0))           AS CreatedAt,
        CAST(CAST(s.last_update_date AS datetime) + CAST(s.last_update_time AS datetime) AS datetime2(0)) AS UpdatedAt
FROM    dbo.suplliers s
LEFT JOIN dbo.zones z ON z.code = s.zone
WHERE   CAST(CAST(s.last_update_date AS datetime) + CAST(s.last_update_time AS datetime) AS datetime2(0)) > ?
