SELECT  CAST(LTRIM(RTRIM(p.reference)) AS VARCHAR(18))             AS ProductID,
        CAST(LTRIM(RTRIM(p.designation)) AS NVARCHAR(60))          AS ProductName,
        CAST(NULLIF(LTRIM(RTRIM(p.family)), '') AS VARCHAR(18))    AS FamilyCode,
        CAST(LTRIM(RTRIM(f.name)) AS NVARCHAR(60))                 AS FamilyName,
        CAST(NULLIF(LTRIM(RTRIM(f.classification)), '') AS NVARCHAR(20)) AS FamilyClassification,
        p.category                                                 AS CategoryCode,
        CAST(LTRIM(RTRIM(cat.Category)) AS NVARCHAR(35))           AS CategoryName,
        CAST(p.supplyer AS NUMERIC(10,0))                          AS SupplierID,
        CAST(NULLIF(LTRIM(RTRIM(p.classification)), '') AS NVARCHAR(20)) AS Classification,
        CAST(p.current_sell_price / 1000000 AS DECIMAL(19,6))      AS CurrentSellPrice,
        CAST(p.last_cost_price / 1000000 AS DECIMAL(19,6))         AS LastCostPrice,
        CAST(p.vat_rate AS DECIMAL(5,2))                           AS VATRate,
        CAST(CAST(p.create_date AS datetime) + CAST(p.create_time AS datetime) AS datetime2(0))           AS CreatedAt,
        CAST(CAST(p.last_update_date AS datetime) + CAST(p.last_update_time AS datetime) AS datetime2(0)) AS UpdatedAt
FROM    dbo.products p
LEFT JOIN dbo.families   f   ON f.reference = p.family
LEFT JOIN dbo.categories cat ON cat.Code    = p.category
WHERE   CAST(CAST(p.last_update_date AS datetime) + CAST(p.last_update_time AS datetime) AS datetime2(0)) > ?
