SELECT  c.number                                                      AS CustomerID,
        CAST(LTRIM(RTRIM(c.name)) AS NVARCHAR(55))                    AS CustomerName,
        CAST(NULLIF(LTRIM(RTRIM(c.taxpayer_number)), '') AS VARCHAR(20)) AS TaxNumber,
        CAST(NULLIF(LTRIM(RTRIM(c.phone)), '') AS VARCHAR(20))        AS Phone,
        CAST(NULLIF(LTRIM(RTRIM(c.mobile)), '') AS VARCHAR(20))       AS Mobile,
        CAST(NULLIF(LTRIM(RTRIM(c.contact)), '') AS NVARCHAR(30))     AS ContactName,
        CAST(NULLIF(LTRIM(RTRIM(c.email)), '') AS VARCHAR(45))        AS Email,
        CAST(NULLIF(LTRIM(RTRIM(c.address)), '') AS NVARCHAR(55))     AS Address,
        CAST(NULLIF(LTRIM(RTRIM(c.clity)), '') AS NVARCHAR(43))       AS City,
        CAST(LEFT(LTRIM(c.zip_code), CHARINDEX(' ', LTRIM(c.zip_code) + ' ') - 1) AS VARCHAR(10)) AS ZipCode,
        CAST(NULLIF(LTRIM(RTRIM(SUBSTRING(LTRIM(c.zip_code), CHARINDEX(' ', LTRIM(c.zip_code) + ' ') + 1, 100))), '') AS NVARCHAR(40)) AS ZipLocality,
        CAST(CASE WHEN z.zone LIKE 'Espanha%' THEN 'Espanha' WHEN c.zone IS NULL THEN NULL ELSE 'Portugal' END AS NVARCHAR(30)) AS Country,
        CAST(c.zone AS NUMERIC(5,0))                                  AS ZoneCode,
        CAST(LTRIM(RTRIM(z.zone)) AS NVARCHAR(50))                    AS ZoneName,
        CAST(LTRIM(RTRIM(c.type)) AS NVARCHAR(20))                    AS CustomerType,
        CAST(LTRIM(RTRIM(c.segment)) AS NVARCHAR(25))                 AS Segment,
        CAST(c.seller AS NUMERIC(4,0))                                AS SellerCode,
        CAST(c.days_pay_invoices AS NUMERIC(3,0))                     AS DaysToPay,
        CAST(NULLIF(LTRIM(RTRIM(c.BBAN)), '') AS VARCHAR(28))         AS BBAN,
        CAST(CAST(c.create_date AS datetime) + CAST(c.create_time AS datetime) AS datetime2(0))           AS CreatedAt,
        CAST(CAST(c.last_update_date AS datetime) + CAST(c.last_update_time AS datetime) AS datetime2(0)) AS UpdatedAt,
        -- A8: reject rule (NULL = valid row, otherwise the row goes to stg_CustomersDQP)
        CAST(CASE WHEN NULLIF(LTRIM(RTRIM(c.name)), '') IS NULL
                  THEN N'C01: customer name is missing' END AS NVARCHAR(200)) AS DQP
FROM    dbo.customers c
LEFT JOIN dbo.zones z ON z.code = c.zone
WHERE   CAST(CAST(c.last_update_date AS datetime) + CAST(c.last_update_time AS datetime) AS datetime2(0)) > ?
