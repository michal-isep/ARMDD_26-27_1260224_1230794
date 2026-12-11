-- A9 verification queries: run in SSMS on MoreRhythm_StagingArea after Load Staging Area.
USE MoreRhythm_StagingArea;

-- 1. Fuzzy Grouping output: rows of the same group share KeyOut (expected 3 groups of 2)
SELECT g.KeyOut AS GroupKey, g.CustomerID, g.CustomerNameNorm, g.ZipCode, g.KeyIn, g.Score
FROM   dbo.stg_CustomerFuzzyGroups g
WHERE  g.KeyOut IN (SELECT KeyOut FROM dbo.stg_CustomerFuzzyGroups WHERE KeyIn <> KeyOut)
ORDER BY g.KeyOut, g.KeyIn;

-- 2. Duplicates found: expected 5 -> 26, 18 -> 10, 22 -> 8
SELECT l.SourceCustomerID, s.CustomerName AS SourceName, l.SurvivorCustomerID, v.CustomerName AS SurvivorName,
       l.MatchRule, l.MatchScore, l.RunID
FROM   dbo.CustomerDuplicate_Lookup l
JOIN   dbo.stg_Customers s ON s.CustomerID = l.SourceCustomerID
JOIN   dbo.stg_Customers v ON v.CustomerID = l.SurvivorCustomerID
WHERE  l.SourceCustomerID <> l.SurvivorCustomerID
ORDER BY l.SurvivorCustomerID;

-- 3. Totals: 26 source customers -> 23 real customers
SELECT COUNT(*) AS SourceCustomers, COUNT(DISTINCT SurvivorCustomerID) AS CustomersAfterDedup,
       (SELECT COUNT(*) FROM dbo.CustomerDuplicate_Lookup WHERE MatchRule = 'SELF') AS SelfRows,
       (SELECT COUNT(*) FROM dbo.CustomerDuplicate_Lookup WHERE MatchRule = 'SAME_NIF') AS SameNifRows,
       (SELECT COUNT(*) FROM dbo.CustomerDuplicate_Lookup WHERE MatchRule = 'FUZZY_NAME_ZIP') AS FuzzyRows
FROM   dbo.stg_Customers;

-- 4. Survivors after attribute survivorship (26 gets ContactName from 5, 8 gets Phone from 22)
SELECT CustomerID, SurvivorCustomerID, CustomerName, TaxNumber, IsTaxNumberValid, Phone, Mobile, Email, ContactName, CreatedAt
FROM   dbo.stg_Customers WHERE CustomerID IN (5, 26, 8, 22, 10, 18) ORDER BY SurvivorCustomerID, CustomerID;

-- 5. Sales re-keyed to the survivor (expected 5 invoices)
SELECT InvoiceID, InvoiceDate, CustomerID, SurvivorCustomerID
FROM   dbo.stg_Invoices WHERE CustomerID <> SurvivorCustomerID ORDER BY SurvivorCustomerID;
