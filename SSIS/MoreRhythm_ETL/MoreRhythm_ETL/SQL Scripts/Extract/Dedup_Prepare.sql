-- A9 step 1: standardise the extracted customers and keep them in the match base.
-- The base keeps every customer ever extracted, so later runs also compare new customers with old ones.
DECLARE @RunID INT = ?;
TRUNCATE TABLE dbo.stg_CustomerFuzzyGroups;

WITH s AS (
    SELECT c.CustomerID, c.CustomerNameNorm, c.ZipCode, c.TaxNumber, c.IsTaxNumberValid,
           c.Phone, c.Mobile, c.Email, c.ContactName, c.Address, c.CreatedAt, c.UpdatedAt,
           -- phones: digits only (spaces, +, -, ., brackets removed)
           NULLIF(REPLACE(TRANSLATE(c.Phone,  '+-.()/', '      '), ' ', ''), '') AS PhoneDigits,
           NULLIF(REPLACE(TRANSLATE(c.Mobile, '+-.()/', '      '), ' ', ''), '') AS MobileDigits,
           -- address: upper case, no accents/punctuation, abbreviations expanded, single spaces
           LEFT(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(
               REPLACE(REPLACE(REPLACE(
                   ' ' + REPLACE(REPLACE(REPLACE(
                       TRANSLATE(UPPER(c.Address),
                                 N'ÁÀÂÃÄÉÈÊËÍÌÎÏÓÒÔÕÖÚÙÛÜÇÑ.,;:-''"&()/ºª',
                                 N'AAAAAEEEEIIIIOOOOOUUUUCN             '),
                       ' ', '<>'), '><', ''), '<>', ' ') + ' ',
               ' R ', ' RUA '), ' AV ', ' AVENIDA '), ' AVDA ', ' AVENIDA '),
               ' ', '<>'), '><', ''), '<>', ' '))), 55) AS AddressNorm,
           -- filled identity / contact fields, used to choose the survivor
             CASE WHEN c.TaxNumber   IS NULL THEN 0 ELSE 1 END + CASE WHEN c.Phone   IS NULL THEN 0 ELSE 1 END
           + CASE WHEN c.Mobile      IS NULL THEN 0 ELSE 1 END + CASE WHEN c.Email   IS NULL THEN 0 ELSE 1 END
           + CASE WHEN c.ContactName IS NULL THEN 0 ELSE 1 END + CASE WHEN c.Address IS NULL THEN 0 ELSE 1 END AS Completeness,
           -- internal branches and generic cash customers are never merged
           CASE WHEN c.CustomerType = N'Interno' OR c.CustomerNameNorm LIKE N'VENDAS A DINHEIRO%' THEN 0 ELSE 1 END AS Matchable
    FROM dbo.stg_Customers c
)
MERGE dbo.stg_CustomerMatchBase AS t
USING s ON t.CustomerID = s.CustomerID
WHEN MATCHED THEN UPDATE SET
     CustomerNameNorm = s.CustomerNameNorm, AddressNorm = s.AddressNorm, ZipCode = s.ZipCode,
     TaxNumber = s.TaxNumber, IsTaxNumberValid = s.IsTaxNumberValid, PhoneDigits = s.PhoneDigits,
     MobileDigits = s.MobileDigits, Phone = s.Phone, Mobile = s.Mobile, Email = s.Email,
     ContactName = s.ContactName, Address = s.Address, Completeness = s.Completeness,
     Matchable = s.Matchable, CreatedAt = s.CreatedAt, UpdatedAt = s.UpdatedAt, RunID = @RunID
WHEN NOT MATCHED THEN INSERT
     (CustomerID, CustomerNameNorm, AddressNorm, ZipCode, TaxNumber, IsTaxNumberValid, PhoneDigits, MobileDigits,
      Phone, Mobile, Email, ContactName, Address, Completeness, Matchable, CreatedAt, UpdatedAt, RunID)
     VALUES (s.CustomerID, s.CustomerNameNorm, s.AddressNorm, s.ZipCode, s.TaxNumber, s.IsTaxNumberValid, s.PhoneDigits,
      s.MobileDigits, s.Phone, s.Mobile, s.Email, s.ContactName, s.Address, s.Completeness, s.Matchable,
      s.CreatedAt, s.UpdatedAt, @RunID);
