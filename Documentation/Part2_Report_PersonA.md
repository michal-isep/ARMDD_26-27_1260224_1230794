# MoreRhythm Data Mart – Part 2 Report: sections by Person A (1260224)

> Scope: SSIS project setup and master package (A6), incremental extraction into the Staging Area (A7),
> data cleansing and DQP tables (A8), customer de-duplication (A9), shipping allocation and conversion to EUR (A10).
> Related files: `SSIS/MoreRhythm_ETL/MoreRhythm_ETL/` (`Project.params`, `Data Mart ETL Package.dtsx`,
> `Load Staging Area.dtsx`, `SQL Scripts/Staging Area/`, `SQL Scripts/Data Mart/`, `SQL Scripts/Extract/`).

---

## 1. SSIS Project Setup

### 1.1 Project parameters

All values that change between environments are stored as **project parameters**, so every package
reads them from one place and nothing is hard-coded. Changing the server or a database name only
requires editing `Project.params`.

| Parameter | Value (development) | Used by |
|---|---|---|
| `ServerName` | `localhost` | CM_StagingArea, CM_DataMart, master |
| `StagingAreaDBName` | `MoreRhythm_StagingArea` | CM_StagingArea, Create Staging Area Database |
| `DataMartDBName` | `MoreRhythm_DataMart` | CM_DataMart, Create Data Mart Database |
| `PackagePath` | project folder (ends with `\`) | Foreach loops (location of the SQL scripts) |
| `SourceServerName` | `localhost` | CM_MoreRhythm |
| `SourceDBName` | `MoreRhythm` | CM_MoreRhythm |

![Project parameters](screenshots/part2/a6_project_params.png)

*Figure 1 – Project parameters (`Project.params`).*

Each team member keeps their own `PackagePath` locally. The file is excluded from commits with
`git update-index --skip-worktree`, so the two development machines never overwrite each other's path.

### 1.2 Connection managers

Four **project-level** connection managers are shared by all packages. Their server and database
properties are bound to the parameters above (*Parameterize…*), so they always follow `Project.params`.

| Connection manager | Type | Database | Purpose |
|---|---|---|---|
| `CM_MoreRhythm` | OLE DB | `MoreRhythm` | source (operational system) |
| `CM_StagingArea` | OLE DB | `MoreRhythm_StagingArea` | staging area |
| `CM_DataMart` | OLE DB | `MoreRhythm_DataMart` | data mart |
| `master` | ADO.NET | `master` | creating the databases |

![Connection managers and packages](screenshots/part2/a6_solution_explorer.png)

*Figure 2 – Solution Explorer: project connection managers and the SSIS packages.*

### 1.3 Master package

`Data Mart ETL Package.dtsx` is the **master package**: it creates the databases if they do not exist
and then calls one child package per ETL stage with *Execute Package Tasks*. Each child package has
one owner, so the two team members never edit the same file.

| Child package | Stage | Owner |
|---|---|---|
| `Load Staging Area` | source → staging area | Person A |
| `Load Temporal Dimensions` | DimDate | Person B |
| `Load Business Dimensions` | DimCustomer, DimProduct, DimEmployee, DimSupplier, DimCurrency | Person B |
| `Load Facts` | FactSales, FactCurrencyRate | Person B |

![Master package](screenshots/part2/a6_master_package.png)

*Figure 3 – `Data Mart ETL Package`: the Create DBs container followed by the four child packages.*

### 1.4 Creating the databases and tables

The **Create DBs** sequence container makes the ETL runnable on an empty server:

1. **Create Staging Area Database / Create Data Mart Database** (Execute SQL Task on `master`):
   ```sql
   IF DB_ID(@DBName) IS NULL
       EXEC('CREATE DATABASE [' + @DBName + '] COLLATE Latin1_General_CI_AS')
   ```
   `@DBName` is mapped to `$Project::StagingAreaDBName` / `$Project::DataMartDBName`.
   The collation is fixed to the one of the source database. Without it, a server installed in
   another language (e.g. Polish, code page 1250) creates the databases with a different code page,
   and SSIS refuses to load Portuguese text (`ã`, `õ`, `ç`) from the source (code page 1252).
2. **Foreach SA / DM Create Table Script** (Foreach File Enumerator): loops over every `*.sql` file in
   `PackagePath + "SQL Scripts\Staging Area"` and `"SQL Scripts\Data Mart"`. The file name is stored in
   `User::SAScriptFilename` / `User::DMScriptFilename`, and an inner Execute SQL Task runs it through a
   file connection whose `ConnectionString` is set by an expression to that variable.

There is one script per table, and every script starts with
`IF NOT EXISTS (SELECT name FROM sys.tables WHERE name = '...')`, so the package can run any number
of times without errors and without losing data. Adding a new table only requires adding a new file
to the folder; the package does not change.

![Foreach loop settings](screenshots/part2/a6_foreach_settings.png)

*Figure 4 – Foreach loop: folder taken from the `PackagePath` parameter, all `*.sql` files.*

![Created databases](screenshots/part2/a6_databases.png)

*Figure 5 – SSMS: the staging area (15 tables) and the data mart (8 tables) created by the package.*

---

## 2. Load Staging Area – Incremental Extraction

### 2.1 Control flow

`Load Staging Area.dtsx` copies the six source tables into the staging area. Only rows that changed
since the last successful run are extracted (**incremental extraction**).

![Load Staging Area control flow](screenshots/part2/a7_control_flow.png)

*Figure 6 – Control flow of `Load Staging Area`.*

| Step | Task | What it does |
|---|---|---|
| 1 | Start Run Log | inserts a `RUNNING` row in `etl_RunLog` and stores the new `RunID` in `User::RunID` |
| 2 | Get Watermarks | reads the last extracted timestamp of each table from `etl_LoadControl` into `User::WM_*` |
| 3 | Truncate Staging | empties the six transient `stg_` tables |
| 4–9 | Extract Customers … Extract Invoice Lines | one data flow per source table |
| 10 | Update Watermarks | stores the newest `UpdatedAt` of each table as its new watermark |
| 11 | End Run Log | sets the run to `SUCCESS` and stores the number of extracted rows |

### 2.2 Watermarks

The source has no change tracking, but every table has `last_update_date` and `last_update_time`.
They are combined into one timestamp and compared with the table's watermark:

```sql
WHERE CAST(CAST(last_update_date AS datetime) + CAST(last_update_time AS datetime) AS datetime2(0)) > ?
```

The `?` is mapped to the table's watermark variable (e.g. `User::WM_Customers`).

- The watermarks are moved forward only in step 10, after **all** data flows succeeded. If a run
  fails, they stay where they were and the next run extracts the same rows again, so no change is lost.
- An invoice line is extracted when the line **or its invoice** changed (two parameters,
  `WM_InvoiceLines` and `WM_Invoices`), so a changed invoice always arrives with all its lines.

### 2.3 Data flows

Every data flow has these three components (A8 adds a reject branch to four of them, see 3.2):

1. **OLE DB Source** on `CM_MoreRhythm`: SQL command with the watermark parameter.
2. **Derived Column**: adds `RunID = @[User::RunID]`, so every staging row can be traced to its run.
3. **OLE DB Destination** on `CM_StagingArea`: fast load into the `stg_` table.

![Extract Invoice Lines data flow](screenshots/part2/a7_dataflow_invoice_lines.png)

*Figure 7 – Data flow `Extract Invoice Lines` during the first run (93 rows).*

![Source parameters](screenshots/part2/a7_source_parameters.png)

*Figure 8 – Parameters of the invoice lines source: `Parameter0 = WM_InvoiceLines`, `Parameter1 = WM_Invoices`.*

Already during extraction the queries:

- join the lookup tables of the source: zones (customers, suppliers), families and categories
  (products), and the employee's manager (self-join on `chief`, used for the employee hierarchy);
- trim all text and convert empty strings to `NULL`;
- combine date and time into one `datetime2` value (`CreatedAt`, `UpdatedAt`);
- split the customer/supplier zip code into `ZipCode` and `ZipLocality`, and derive `Country` from the zone;
- divide product prices by 1,000,000 (scale error in the source) and apply `ABS()` to line
  quantities and amounts (sign errors);
- cast every column to the exact type of the staging table (`VARCHAR`/`NVARCHAR`, length, precision),
  so the data flow needs no conversion components.

The full queries are in `SQL Scripts/Extract/`. Rows that cannot be corrected automatically (e.g. the
two products without any data, `Z001` and `CORSR`) are handled by the cleansing step and the DQP tables.

The supplier extraction also takes the contact data needed by `DimSupplier` (phone, mobile, e-mail,
contact name and position, address, and `PaymentTerms` from `days_pay_invoices`). Because the source
only stores the currency as text (`EURO`), the staging table `stg_Currency` provides the name and symbol
of each ISO currency for `DimCurrency` (EUR – Euro – €, GBP – Pound sterling – £).

### 2.4 Run log and error handling

Every run is recorded in `etl_RunLog`. An **OnError event handler** on the package runs the task
*Mark Run Failed* when any task fails:

```sql
UPDATE dbo.etl_RunLog SET EndTime = SYSDATETIME(), Status = 'FAILED'
WHERE RunID = ? AND Status = 'RUNNING';
```

Without it, a failed run would stay `RUNNING` forever, because *End Run Log* is never reached.

![OnError event handler](screenshots/part2/a7_onerror_handler.png)

*Figure 9 – OnError event handler of `Load Staging Area`.*

### 2.5 Test

The package was run twice. Before the first run all watermarks were reset to `1900-01-01`.

| Run | customers | products | suppliers | employees | invoices | invoice lines | Status |
|---|---:|---:|---:|---:|---:|---:|---|
| 1st (full load) | 26 | 65 | 14 | 6 | 37 | 93 | SUCCESS, 241 rows |
| 2nd (no changes in the source) | 0 | 0 | 0 | 0 | 0 | 0 | SUCCESS, 0 rows |
| with a deliberately broken task | – | – | – | – | – | – | FAILED |

![Row counts after the first run](screenshots/part2/a7_run1_counts.png)

*Figure 10 – Staging row counts after the first run.*

![Row counts after the second run](screenshots/part2/a7_run2_counts.png)

*Figure 11 – Staging row counts after the second run: nothing changed, so nothing was extracted.*

![Watermarks and run log](screenshots/part2/a7_watermarks_runlog.png)

*Figure 12 – `etl_LoadControl` (one watermark per table) and `etl_RunLog` (one row per run).*

Products: 65 of the 67 source rows reach `stg_Products`. The other two (`Z001`, `CORSR`) have no data at all
and are rejected to `stg_ProductsDQP` by the cleansing rules (Section 3).

---

## 3. Data Cleansing and Error Tables (DQP)

### 3.1 Three treatments

Every data quality rule of the Part 1 report (Section 7.1) gives one of three results for a row:

| Treatment | Meaning | Example from the data |
|---|---|---|
| **AUTO-CORRECT** | the value can be repaired with certainty; the row is kept | customer 24 has tax number `0` → `NULL` (no tax number) |
| **FLAG** | the value is suspicious but the row is usable; it is kept and marked | invoice `ADM06013159092…`: header total 145, lines 140 → `QualityFlags = 'I05;'` |
| **REJECT** | the row cannot be repaired; it goes to a `stg_*DQP` table and never reaches the Data Mart | products `Z001` and `CORSR` have no designation, family or category |

The rules are implemented in two places of `Load Staging Area`:

- **rejections** inside the data flows, before the row is written (Section 3.2), because a rejected row
  often breaks a `NOT NULL` column of the staging table;
- **corrections and flags** in one new Execute SQL Task, **Cleanse Staging**, which runs after all data
  flows (Section 3.3).

![Load Staging Area with Cleanse Staging](screenshots/part2/a8_control_flow.png)

*Figure 13 – Control flow after A8: the new task Cleanse Staging runs between the extraction and Update Watermarks.*

### 3.2 Rejections: Conditional Split and DQP tables

Each extraction query computes one extra column, `DQP`. It is `NULL` for a valid row and contains the
rule code and a description for a row that must be rejected, for example:

```sql
CAST(CASE WHEN designation IS NULL AND family IS NULL AND category IS NULL
          THEN N'P01: product without designation/family/category' END AS NVARCHAR(200)) AS DQP
```

In the data flow a **Conditional Split** (`Check DQP`) sends the row to one of two outputs:

| Output | Condition | Destination |
|---|---|---|
| `Rejected` | `!ISNULL(DQP)` | Derived Column `DQP Text Columns` (all values converted to text) → `stg_<Table>DQP` |
| `Valid` (default) | otherwise | `stg_<Table>` as before |

The DQP tables store every column as text, so a wrong value can always be saved for analysis, plus
the `DQP` message, the date (`DQPDate`) and the `RunID`. They are **not** truncated by the next run:
they are the history of all rejected rows.

| Data flow | Reject rules in the query | Rejected on the sample |
|---|---|---:|
| Extract Customers | C01 name missing | 0 |
| Extract Products | P01 no designation / family / category | **2** (`Z001`, `CORSR`) |
| Extract Invoices | I01 date missing or in the future, I02 invoice without lines, I03 customer or employee not found | 0 |
| Extract Invoice Lines | L02 product not found or rejected, L03 quantity × price ≠ total, L04 invoice rejected | 0 |

The rules with 0 rows protect the Data Mart from future data.

The products `Z001` and `CORSR` have no update timestamp. In the products query a missing timestamp
counts as `1900-01-02`, so they are read once, by the first (full) load, and are not rejected again by
every later run. For the same reason, Update Watermarks also takes the rejected rows into account.

![Extract Products data flow](screenshots/part2/a8_dataflow_products.png)

*Figure 14 – Data flow `Extract Products` in the first run: 67 rows read, 65 valid, 2 rejected.*

![Conditional Split](screenshots/part2/a8_conditional_split.png)

*Figure 15 – Conditional Split `Check DQP`: rows with a DQP message go to the `Rejected` output.*

### 3.3 Corrections and flags: Cleanse Staging

`Cleanse Staging` runs one short `UPDATE` per rule on the rows of the current run
(script `SQL Scripts/Extract/Cleanse_Staging.sql`). Its only parameter is `User::RunID`.

| Rule | Treatment | What the task does | Rows on the sample |
|---|---|---|---:|
| C02 | AUTO-CORRECT | tax number made only of zeros → `NULL` | 4 (customers 2, 20, 24, 25) |
| C03 | AUTO-CORRECT | e-mail without `name@domain.tld` → `NULL` | 1 (customer 5, `coro.sapo.pt`) |
| C04 | AUTO-CORRECT | zone missing → `ZoneName`, `Country = 'Unknown'` | 2 (customers 2, 20) |
| C08 | AUTO-CORRECT | city missing → taken from the zip text, else `'Unknown'` | 3 (21 → `Alcobendas`; 2, 20 → `Unknown`) |
| C07 | FLAG | Portuguese tax number check digit (modulo 11) → `IsTaxNumberValid` | 6 valid, 16 invalid, 4 without number |
| – | for A9 | `CustomerNameNorm`: upper case, no accents or punctuation, `N.` → `NOSSA`, legal suffixes (`LDA`, `S.A.`) removed | all 26 |
| S02 | AUTO-CORRECT | supplier city / zone missing → `'Unknown'` | 3 (suppliers 3, 10, 13) |
| I06 | AUTO-CORRECT | currency through `Currency_Lookup` (`EURO` → `EUR`) | 37 |
| I06 | REJECT | currency not in `Currency_Lookup` → invoice to `stg_InvoicesDQP`, its lines to `stg_InvoiceLinesDQP` (L04) | 0 |
| I04 | AUTO-CORRECT | shipping = `TotalForVAT − ProductsTotal` (rule S1), noted as `I04;` | 2 |
| I05 | FLAG | header products total ≠ sum of the lines → `I05;` | 2 |
| I07 | FLAG | record created before the invoice date → `I07;` | 1 |
| I08, I09 | FLAG | payment before invoice date; created after updated | 0 |
| L01 | AUTO-CORRECT | negative quantity / price made positive (in the query), noted as `L01;` | 4 |
| L05 | AUTO-CORRECT / FLAG | missing VAT recomputed from the product rate; VAT that does not match the rate flagged | 0 |

`CustomerNameNorm` already shows why it is needed: customers 5 (*Coro Nossa Senhora Assunção*) and
26 (*Coro N. Senhora Assunção*) both become `CORO NOSSA SENHORA ASSUNCAO`, which the de-duplication (A9) uses.

### 3.4 Run log and test

`End Run Log` now fills all three counters: `RowsLoaded` (rows in the `stg_` tables),
`RowsRejected` (rows of this run in the DQP tables) and `RowsExtracted` (the sum of both).

| Run | RowsExtracted | RowsRejected | RowsLoaded | Status |
|---|---:|---:|---:|---|
| 1st (full load) | 243 | 2 | 241 | SUCCESS |
| 2nd (no changes) | 0 | 0 | 0 | SUCCESS |

After the second run `stg_ProductsDQP` still has 2 rows: rejected rows are not read and rejected again.
The verification queries are in `SQL Scripts/Tests/A8_Verify.sql`; Figure 16 shows all their results.

![A8 verification after the first run](screenshots/part2/a8_verify_results.png)

*Figure 16 – Results of `A8_Verify.sql` after the first (full) run, from top to bottom: run log
(243 = 241 loaded + 2 rejected), the two rejected products in `stg_ProductsDQP`, row count of each DQP
table, corrected customers (C02, C03, C04, C08, C07, `CustomerNameNorm`), corrected suppliers (S02),
invoices with `QualityFlags` (I04, I05, I07, `EURO` → `EUR`) and invoice lines with a corrected sign (L01).*

![A8 verification after the second run](screenshots/part2/a8_verify_run2.png)

*Figure 17 – After the second run: nothing changed in the source, so 0 rows were extracted and the
`stg_` tables are empty (they are emptied at the start of every run). The DQP tables keep their history:
still the same 2 products from run 21, no duplicates.*

---

## 4. Customer De-duplication

### 4.1 The problem

The same real customer sometimes exists two or three times in the source, because it was registered
again with a small difference. If nothing is done, the Data Mart counts one customer as two, and its
sales are split between them. Three cases exist in the data:

| Customers | Name in the source | What is the same | What differs |
|---|---|---|---|
| 10 and 18 | *Eira e Beira, lda* (twice) | everything, including the tax number | only the record (created twice) |
| 5 and 26 | *Coro Nossa Senhora Assunção* / *Coro N. Senhora Assunção* | zip code, phone, address | `N.` abbreviation, two digits of the tax number swapped |
| 8 and 22 | *Luz e Som, lda* / *Luz e Som Lda.* | zip code, address | punctuation, two digits of the tax number swapped |

The rules were defined in the Part 1 report (Section 7.2). A9 implements them in `Load Staging Area`
with three new tasks after Cleanse Staging.

![Load Staging Area with de-duplication](screenshots/part2/a9_control_flow.png)

*Figure 18 – Control flow after A9: Prepare Customer Matching → Fuzzy Group Customers → Match Customers.*

| Task | Type | What it does |
|---|---|---|
| Prepare Customer Matching | Execute SQL | copies the extracted customers into `stg_CustomerMatchBase` in a standard form |
| Fuzzy Group Customers | Data Flow (**Fuzzy Grouping**) | groups customers with the same zip code and a similar name |
| Match Customers | Execute SQL | confirms the duplicates, chooses the survivor, fills `CustomerDuplicate_Lookup`, re-keys the sales |

### 4.2 Standardisation

To compare two customers, both are first written in the same form (A8 already made `CustomerNameNorm`):

| Field | Rule | Example |
|---|---|---|
| `CustomerNameNorm` | upper case, no accents or punctuation, `N.` → `NOSSA`, `LDA` / `S.A.` removed | *Coro N. Senhora Assunção* → `CORO NOSSA SENHORA ASSUNCAO` |
| `AddressNorm` | the same, plus `R.` → `RUA`, `Av.` → `AVENIDA` | *R. Almirante Pinheiro Azevedo* → `RUA ALMIRANTE PINHEIRO AZEVEDO` |
| `PhoneDigits` | digits only | `245 475 457` → `245475457` |
| `Completeness` | number of filled fields among tax number, phone, mobile, e-mail, contact, address | customer 26 → 5 |
| `Matchable` | internal branches (`Interno`) and the generic cash customer are never merged | customers 2, 20, 24, 25 → 0 |

`stg_CustomerMatchBase` is **not** emptied between runs: it keeps the last version of every customer
ever extracted. So in an incremental run a new customer is also compared with the old ones.

### 4.3 Fuzzy Grouping

The data flow *Fuzzy Group Customers* reads the matchable customers and sends them through the SSIS
**Fuzzy Grouping** transformation:

| Column | Match type | Minimum similarity |
|---|---|---|
| `CustomerNameNorm` | Fuzzy | 0.80 |
| `ZipCode` | Exact | – |

Requiring the same zip code is the **blocking** step of the rules: only customers in the same zip code are
compared, so the number of comparisons stays small on large data. Fuzzy Grouping gives every row a
`_key_in` (its own id) and a `_key_out` (the id of the first row of its group); rows with the same
`_key_out` belong together. The result is written to `stg_CustomerFuzzyGroups`.

![Fuzzy Group Customers data flow](screenshots/part2/a9_dataflow_fuzzy.png)

*Figure 19 – Data flow `Fuzzy Group Customers`: 22 matchable customers in, 22 rows with their group key out.*

![Fuzzy Grouping columns](screenshots/part2/a9_fuzzy_columns.png)

*Figure 20 – Fuzzy Grouping editor: `CustomerNameNorm` fuzzy with minimum similarity 0.80, `ZipCode` exact.*

On the sample it finds exactly three groups: {5, 26}, {8, 22} and {10, 18}.

### 4.4 Matching rules

*Match Customers* turns the groups into confirmed duplicate pairs:

- **M1 – same tax number** (`SAME_NIF`, score 1): two matchable customers with the same tax number are
  the same customer. Pair {10, 18}.
- **M2 – fuzzy** (`FUZZY_NAME_ZIP`): same Fuzzy Grouping group **and** at least one extra piece of
  evidence, so that two different people with a similar name in the same zip code are not merged:
  the tax numbers differ in at most 2 digits, or the same phone, mobile or e-mail, or at least 80 % of the
  address words are the same. Pairs {5, 26} (tax number differs in 2 digits, same phone, same address) and
  {8, 22} (tax number differs in 2 digits, address words 4 of 5).

Pairs are then joined into groups (if A = B and B = C, then {A, B, C} is one customer), by repeating an
update until no group changes.

### 4.5 Survivor and survivorship

In each group one record is kept, the **survivor**, chosen in this order:

1. a customer that was already a survivor in an earlier run (its Data Mart key stays the same);
2. a valid tax number check digit;
3. the most complete record;
4. the record created first;
5. the lowest id.

| Group | Survivor | Why |
|---|---|---|
| {10, 18} | **10** | equally complete, 10 was created first |
| {5, 26} | **26** | more complete (e-mail and mobile; customer 5's e-mail was invalid) |
| {8, 22} | **8** | equally complete, 8 was created first |

Empty fields of the survivor are then filled from the other members (**survivorship**), most recently
updated first: customer 26 gets the contact name *Maria* from 5, customer 8 gets the phone from 22.

### 4.6 CustomerDuplicate_Lookup and the sales

Every customer gets one row in `CustomerDuplicate_Lookup`: `SourceCustomerID → SurvivorCustomerID`,
with `MatchRule` `SELF`, `SAME_NIF` or `FUZZY_NAME_ZIP`, the score and the `RunID`. An existing row is
**never changed** by a later run, so a customer key in the Data Mart never moves.

The task then fills `SurvivorCustomerID` in `stg_Customers` and in `stg_Invoices`. The Data Mart uses it:

- `DimCustomer` loads only survivors (`SurvivorCustomerID = CustomerID`): **26 → 23 customers**;
- `FactSales` looks up the customer with `SurvivorCustomerID`, so the 5 invoices of customers 5, 18
  and 22 count for their survivor.

### 4.7 Test

| Check | Expected | Result |
|---|---|---|
| groups found by Fuzzy Grouping | {5, 26}, {8, 22}, {10, 18} | ✔ |
| `CustomerDuplicate_Lookup` | 23 SELF, 1 SAME_NIF (18 → 10), 2 FUZZY_NAME_ZIP (5 → 26, 22 → 8) | ✔ |
| customers after de-duplication | 23 of 26 | ✔ |
| invoices re-keyed | 5 | ✔ |
| second full load | same 26 rows, nothing added or changed | ✔ |
| incremental run without changes | 0 rows, lookup unchanged | ✔ |

The queries are in `SQL Scripts/Tests/A9_Verify.sql`.

![A9 verification](screenshots/part2/a9_verify_results.png)

*Figure 21 – Results of `A9_Verify.sql`: the three Fuzzy Grouping groups, the duplicates with their
survivor and rule, 26 → 23 customers, the survivors after survivorship and the 5 re-keyed invoices.*

---

## 5. Shipping Allocation and Conversion to EUR

### 5.1 The problem

Two things in the source do not fit the Data Mart directly:

- **Shipping** is stored once per invoice, but the fact table `FactSales` has one row per invoice **line**.
  The shipping cost must be divided over the lines, and the parts must add up exactly to the invoice.
- The Data Mart uses the **euro** as standard currency (the company plans a branch in the UK). Every amount
  must exist in the original currency and in EUR, converted with the rate of the **invoice date**.

A10 adds two tasks to `Load Staging Area`, after the de-duplication:

![Load Staging Area with A10](screenshots/part2/a10_control_flow.png)

*Figure 22 – Control flow after A10: Load Currency Rates → Allocate Shipping and EUR (17 tasks).*

| Task | Type | What it does |
|---|---|---|
| Load Currency Rates | Data Flow | `Files\CurrencyRates.csv` → `stg_CurrencyRate` |
| Allocate Shipping and EUR | Execute SQL | rate per invoice, shipping per line, all EUR measures |

### 5.2 Exchange rates

The source has no exchange rates. The rates come from the **European Central Bank** (euro foreign exchange
reference rates, file `eurofxref-hist.csv`: one row per working day since 1999, one column per currency, value =
units of the currency for 1 €). From it, `Files\CurrencyRates.csv` keeps the currencies of the business
(EUR and GBP) from 2024 onwards, in the form the Data Mart needs:

| CurrencyCode | RateDate | RateToEUR |
|---|---|---|
| EUR | 2025-01-31 | 1.000000 |
| GBP | 2025-01-31 | 1.196058 |

`RateToEUR` is the value of **1 unit of the currency in euro**, so `RateToEUR = 1 / ECB rate`
(ECB on 2025-01-31: 1 € = 0.83608 £ → 1 £ = 1 / 0.83608 = 1.196058 €). An amount in EUR is then simply `amount × RateToEUR`.
The file has 1 506 rows (753 days × 2 currencies). The table has a check `RateToEUR > 0`.

The data flow reads the file with a **Flat File connection manager** (`FF_CurrencyRates`). Its path is not fixed:
an expression builds it from the project parameter, `@[$Project::PackagePath] + "Files\\CurrencyRates.csv"`, so the
project works on any computer. The file uses a point as decimal separator, so the connection uses the locale
English (United States) and does not depend on the regional settings of the computer. Because it is a small
reference file, it is reloaded in full in every run (`stg_CurrencyRate` is emptied by *Truncate Staging*).

![Load Currency Rates data flow](screenshots/part2/a10_dataflow_rates.png)

*Figure 23 – Data flow `Load Currency Rates`: 1 506 rates loaded.*

![Flat file path expression](screenshots/part2/a10_flatfile_expression.png)

*Figure 24 – The path of `FF_CurrencyRates` comes from the project parameter `PackagePath`.*

**Rate of the invoice date.** The ECB publishes no rates on weekends and holidays. The rate used is the last
one published **on or before** the invoice date (a Saturday invoice uses Friday's rate). EUR invoices always get 1.
An invoice in a foreign currency with no rate at all is **rejected** (new rule **I09**) to `stg_InvoicesDQP`, with
its lines (L04), in the same way as an unknown currency (I06).

### 5.3 Shipping allocation

Rule S1 (A8) has already corrected the shipping of two invoices (`shipping_cost` → `total_for_vat − products_total`).
The corrected shipping is divided over the lines **in proportion to the line total**:

`ShippingAllocated = ROUND(ShippingCost × LineTotal / SUM(LineTotal of the invoice), 6)`

Rounding can leave a tiny difference, so the **rest goes to the largest line** of the invoice. Then the lines always
add up exactly to the invoice. If all lines of an invoice were 0, the shipping is split equally.

Example, invoice `ADM06013159066,541488606` (shipping 51.45, lines total 2 058):

| Line total | Share | ShippingAllocated |
|---|---|---|
| 1 322 | 64.24 % | 33.05 |
| 680 | 33.04 % | 17.00 |
| 56 | 2.72 % | 1.40 |
| **2 058** | | **51.45** |

### 5.4 EUR measures

Every amount is kept in the original currency and in EUR (rounded to 6 decimals):

| Original | EUR | Formula |
|---|---|---|
| `UnitPrice` | `UnitPriceEUR` | `UnitPrice × ExchangeRateToEUR` |
| `LineTotal` | `LineTotalEUR` | `LineTotal × ExchangeRateToEUR` |
| `LineVAT` | `LineVATEUR` | `LineVAT × ExchangeRateToEUR` |
| `LineTotal + LineVAT` | `LineTotalWithVATEUR` | `(LineTotal + LineVAT) × ExchangeRateToEUR` |
| `ShippingAllocated` | `ShippingAllocatedEUR` | `ShippingAllocated × ExchangeRateToEUR`, rest to the largest line |
| `ShippingCost` (invoice) | `ShippingCostEUR` | `ShippingCost × ExchangeRateToEUR` |

These are the pairs *original currency / standard currency* of `FactSales`.

### 5.5 Incremental loads: always the whole invoice

The allocation needs **all lines** of an invoice. Before A10, if only one line changed in the source, only that line
was extracted (without its invoice and the other lines), so its share could not be computed. Now an invoice counts as
changed when the invoice **or any of its lines** changed (`UpdatedAt` of the invoice = the latest of both), and all its
lines are extracted with it. The watermark moves to that time, so the invoice is not read again in the next run.

### 5.6 Test

| Check | Expected | Result |
|---|---|---|
| rates loaded | EUR and GBP, 753 days each | ✔ |
| shipping of the lines = shipping of the invoices | 982.895 = 982.895 (also in EUR), 0 invoices different | ✔ |
| lines without EUR values | 0 of 93 | ✔ |
| GBP invoice (simulated) | rate of its own date, 51.45 £ → 61.537184 €, lines add up exactly | ✔ |
| foreign currency without rate (simulated) | invoice and its 3 lines rejected with I09 / L04 | ✔ |
| incremental run, nothing changed | 0 rows | ✔ |
| incremental run, one line changed | the invoice and all its 3 lines extracted, shipping split again | ✔ |
| next run | 0 rows (not read again) | ✔ |

The issue planned the check "allocated shipping = 990.395". That is the total of `shipping_cost` **before** rule S1.
After the correction of the two invoices (27.70 → 25.20 and 26.275 → 21.275, together −7.50), the invoice shipping is
**982.895**, and the allocation matches it exactly.

The queries are in `SQL Scripts/Tests/A10_Verify.sql`.

![A10 verification](screenshots/part2/a10_verify_results.png)

*Figure 25 – Results of `A10_Verify.sql`: rates, shipping check, the two S1 invoices and their lines, EUR measures.*
