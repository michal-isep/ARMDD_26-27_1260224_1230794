SELECT CustomerID, CustomerNameNorm, ZipCode
FROM   dbo.stg_CustomerMatchBase
WHERE  Matchable = 1 AND CustomerNameNorm IS NOT NULL AND ZipCode IS NOT NULL AND ZipCode <> ''
