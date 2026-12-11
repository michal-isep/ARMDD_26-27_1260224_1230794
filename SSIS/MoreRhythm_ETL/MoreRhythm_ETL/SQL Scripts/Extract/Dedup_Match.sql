-- A9 step 3: decide the duplicates, choose one survivor per group and re-key the staging rows.
-- Input: stg_CustomerMatchBase + stg_CustomerFuzzyGroups (written by the Fuzzy Grouping data flow).
DECLARE @RunID INT = ?;

/* ---------- 1. candidate pairs ---------- */
CREATE TABLE #Pairs (A NUMERIC(10,0), B NUMERIC(10,0), MatchRule NVARCHAR(30), Score DECIMAL(5,4));

-- M1: same tax number (blocking on NIF) -> duplicate, score 1
INSERT INTO #Pairs (A, B, MatchRule, Score)
SELECT a.CustomerID, b.CustomerID, N'SAME_NIF', 1
FROM   dbo.stg_CustomerMatchBase a
JOIN   dbo.stg_CustomerMatchBase b ON b.TaxNumber = a.TaxNumber AND b.CustomerID > a.CustomerID
WHERE  a.Matchable = 1 AND b.Matchable = 1 AND a.TaxNumber IS NOT NULL;

-- M2: Fuzzy Grouping put them in one group (same zip code, name similarity >= 0.80) ...
SELECT CASE WHEN g.CustomerID < k.CustomerID THEN g.CustomerID ELSE k.CustomerID END AS A,
       CASE WHEN g.CustomerID < k.CustomerID THEN k.CustomerID ELSE g.CustomerID END AS B,
       CAST(g.Score AS DECIMAL(5,4)) AS Score
INTO   #Fuzzy
FROM   dbo.stg_CustomerFuzzyGroups g
JOIN   dbo.stg_CustomerFuzzyGroups k ON k.KeyIn = g.KeyOut      -- k = canonical row of the group
WHERE  g.KeyIn <> g.KeyOut;

-- ... and at least one more piece of evidence:
--     tax numbers differ in at most 2 digits, same phone / mobile / e-mail, or address words overlap >= 80 %
WITH words AS (
    SELECT DISTINCT m.CustomerID, w.value AS Word
    FROM   dbo.stg_CustomerMatchBase m CROSS APPLY STRING_SPLIT(m.AddressNorm, ' ') w
    WHERE  w.value <> ''
), addr AS (
    SELECT f.A, f.B,
           CAST((SELECT COUNT(*) FROM words x JOIN words y ON y.Word = x.Word AND y.CustomerID = f.B WHERE x.CustomerID = f.A) AS DECIMAL(9,4))
         / NULLIF((SELECT COUNT(DISTINCT Word) FROM words z WHERE z.CustomerID IN (f.A, f.B)), 0) AS AddressSimilarity
    FROM   #Fuzzy f
)
INSERT INTO #Pairs (A, B, MatchRule, Score)
SELECT f.A, f.B, N'FUZZY_NAME_ZIP', f.Score
FROM   #Fuzzy f
JOIN   dbo.stg_CustomerMatchBase a ON a.CustomerID = f.A
JOIN   dbo.stg_CustomerMatchBase b ON b.CustomerID = f.B
JOIN   addr ad ON ad.A = f.A AND ad.B = f.B
WHERE  NOT EXISTS (SELECT 1 FROM #Pairs p WHERE p.A = f.A AND p.B = f.B)
  AND (   (LEN(a.TaxNumber) = 9 AND LEN(b.TaxNumber) = 9
           AND (SELECT COUNT(*) FROM (VALUES (1),(2),(3),(4),(5),(6),(7),(8),(9)) d(i)
                WHERE SUBSTRING(a.TaxNumber, d.i, 1) <> SUBSTRING(b.TaxNumber, d.i, 1)) <= 2)
       OR a.PhoneDigits  = b.PhoneDigits
       OR a.MobileDigits = b.MobileDigits
       OR a.Email        = b.Email
       OR ad.AddressSimilarity >= 0.80);

/* ---------- 2. groups: transitive closure (A~B and B~C -> {A,B,C}) ---------- */
SELECT CustomerID, CustomerID AS GroupID INTO #Grp FROM dbo.stg_CustomerMatchBase;
WHILE 1 = 1
BEGIN
    UPDATE g SET GroupID = x.MinGroup
    FROM   #Grp g
    JOIN  (SELECT n.CustomerID, MIN(o.GroupID) AS MinGroup
           FROM   #Grp n
           JOIN   #Pairs p ON n.CustomerID IN (p.A, p.B)
           JOIN   #Grp o ON o.CustomerID = CASE WHEN p.A = n.CustomerID THEN p.B ELSE p.A END
           GROUP BY n.CustomerID) x ON x.CustomerID = g.CustomerID
    WHERE  x.MinGroup < g.GroupID;
    IF @@ROWCOUNT = 0 BREAK;
END;

/* ---------- 3. survivor of each group ---------- */
-- 1) already a survivor in an earlier run (keeps the Data Mart key stable), 2) valid NIF check digit,
-- 3) most complete, 4) created first, 5) lowest id
SELECT GroupID, CustomerID AS SurvivorID
INTO   #Survivor
FROM  (SELECT g.GroupID, g.CustomerID,
              ROW_NUMBER() OVER (PARTITION BY g.GroupID ORDER BY
                  CASE WHEN EXISTS (SELECT 1 FROM dbo.CustomerDuplicate_Lookup l
                                    WHERE l.SourceCustomerID = g.CustomerID AND l.SurvivorCustomerID = g.CustomerID) THEN 0 ELSE 1 END,
                  CASE WHEN m.IsTaxNumberValid = 1 THEN 0 ELSE 1 END,
                  m.Completeness DESC, m.CreatedAt, g.CustomerID) AS rn
       FROM   #Grp g JOIN dbo.stg_CustomerMatchBase m ON m.CustomerID = g.CustomerID) r
WHERE  rn = 1;

/* ---------- 4. map every new customer to its survivor (existing entries are never re-pointed) ---------- */
INSERT INTO dbo.CustomerDuplicate_Lookup (SourceCustomerID, SurvivorCustomerID, MatchRule, MatchScore, RunID)
SELECT g.CustomerID, s.SurvivorID,
       CASE WHEN g.CustomerID = s.SurvivorID THEN N'SELF'
            WHEN EXISTS (SELECT 1 FROM #Pairs p WHERE g.CustomerID IN (p.A, p.B) AND p.MatchRule = N'SAME_NIF') THEN N'SAME_NIF'
            ELSE N'FUZZY_NAME_ZIP' END,
       CASE WHEN g.CustomerID = s.SurvivorID THEN 1
            ELSE (SELECT MAX(p.Score) FROM #Pairs p WHERE g.CustomerID IN (p.A, p.B)) END,
       @RunID
FROM   #Grp g
JOIN   #Survivor s ON s.GroupID = g.GroupID
WHERE  NOT EXISTS (SELECT 1 FROM dbo.CustomerDuplicate_Lookup l WHERE l.SourceCustomerID = g.CustomerID);

/* ---------- 5. re-key the staging rows ---------- */
UPDATE c SET SurvivorCustomerID = l.SurvivorCustomerID
FROM   dbo.stg_Customers c JOIN dbo.CustomerDuplicate_Lookup l ON l.SourceCustomerID = c.CustomerID;

UPDATE i SET SurvivorCustomerID = ISNULL(l.SurvivorCustomerID, i.CustomerID)
FROM   dbo.stg_Invoices i LEFT JOIN dbo.CustomerDuplicate_Lookup l ON l.SourceCustomerID = i.CustomerID;

/* ---------- 6. survivorship per attribute ---------- */
-- an empty field of the survivor is filled from the other members, most recently updated first
UPDATE c
SET    Phone       = COALESCE(c.Phone,       (SELECT TOP 1 m.Phone       FROM dbo.CustomerDuplicate_Lookup l JOIN dbo.stg_CustomerMatchBase m ON m.CustomerID = l.SourceCustomerID
                                              WHERE l.SurvivorCustomerID = c.CustomerID AND l.SourceCustomerID <> c.CustomerID AND m.Phone       IS NOT NULL ORDER BY m.UpdatedAt DESC)),
       Mobile      = COALESCE(c.Mobile,      (SELECT TOP 1 m.Mobile      FROM dbo.CustomerDuplicate_Lookup l JOIN dbo.stg_CustomerMatchBase m ON m.CustomerID = l.SourceCustomerID
                                              WHERE l.SurvivorCustomerID = c.CustomerID AND l.SourceCustomerID <> c.CustomerID AND m.Mobile      IS NOT NULL ORDER BY m.UpdatedAt DESC)),
       Email       = COALESCE(c.Email,       (SELECT TOP 1 m.Email       FROM dbo.CustomerDuplicate_Lookup l JOIN dbo.stg_CustomerMatchBase m ON m.CustomerID = l.SourceCustomerID
                                              WHERE l.SurvivorCustomerID = c.CustomerID AND l.SourceCustomerID <> c.CustomerID AND m.Email       IS NOT NULL ORDER BY m.UpdatedAt DESC)),
       ContactName = COALESCE(c.ContactName, (SELECT TOP 1 m.ContactName FROM dbo.CustomerDuplicate_Lookup l JOIN dbo.stg_CustomerMatchBase m ON m.CustomerID = l.SourceCustomerID
                                              WHERE l.SurvivorCustomerID = c.CustomerID AND l.SourceCustomerID <> c.CustomerID AND m.ContactName IS NOT NULL ORDER BY m.UpdatedAt DESC)),
       Address     = COALESCE(c.Address,     (SELECT TOP 1 m.Address     FROM dbo.CustomerDuplicate_Lookup l JOIN dbo.stg_CustomerMatchBase m ON m.CustomerID = l.SourceCustomerID
                                              WHERE l.SurvivorCustomerID = c.CustomerID AND l.SourceCustomerID <> c.CustomerID AND m.Address     IS NOT NULL ORDER BY m.UpdatedAt DESC))
FROM   dbo.stg_Customers c
WHERE  c.SurvivorCustomerID = c.CustomerID;

DROP TABLE #Pairs; DROP TABLE #Fuzzy; DROP TABLE #Grp; DROP TABLE #Survivor;
