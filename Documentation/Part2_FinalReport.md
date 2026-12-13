<div class="cover">
<p class="school">Instituto Superior de Engenharia do Porto<br>Departamento de Engenharia Informática</p>
<p class="course">MSc in Informatics Engineering<br><b>Armazéns de Dados (ARMDD)</b><br>2026/2027 – 1st semester</p>
<h1 class="title">MoreRhythm Data Mart</h1>
<p class="subtitle">Practical Work – Part 2<br>ETL with Integration Services, Analysis Services and Power BI</p>
<p class="authors">André Gonçalves – 1230794<br> Michal Binek – 1260224</p>
<p class="date">Porto, December 2026</p>
</div>

<style>
  table {
    font-size: 8.5px !important;
    width: 100% !important;
    table-layout: fixed !important;
    word-wrap: break-word !important;
    overflow-wrap: break-word !important;
  }
  th, td {
    padding: 4px 6px !important;
    overflow: hidden !important;
  }
</style>

## Introduction

The report of Part 1 (revised version) is included at the beginning of this document; Part 2 starts after it.

Part 1 designed the MoreRhythm data mart: the architecture, the dimensional model, the Staging Area, the mapping
from the source and the data quality rules. This report describes **Part 2**, the implementation:

* the **Integration Services** project that extracts the operational data incrementally into the Staging Area,
  cleans it (with error tables for the rejected rows), removes duplicate customers, allocates the shipping costs
  to the invoice lines and converts every amount to euro;
* the packages that load the dimensions (with slowly changing dimensions) and the fact tables of the Data Mart;
* the **Analysis Services** project and the **Power BI** analyses built on the Data Mart.

The project has no absolute paths: servers, database names and the project folder come from project parameters.
All SQL scripts, packages and the Power BI files are in the GitHub repository `ARMDD_26-27_1260224_1230794`.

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

## 6. Dimension Loading

### 6.1 Overview

The dimensions are loaded by the child packages `Load Temporal Dimensions` and `Load Business Dimensions`. They fall into two groups, according to the SCD strategy defined in Part 1 (Section 6.2).

| Dimension | Package | Strategy | Source |
|---|---|---|---|
| DimDate | Load Temporal Dimensions | Direct, static (Type 0) | `Files\DimDate.csv` |
| DimCurrency | Load Business Dimensions | Direct, static (Type 0) | `stg_Currency` |
| DimCustomer | Load Business Dimensions | SCD Type 1 + Type 2 | `stg_Customers` (survivors only) |
| DimProduct | Load Business Dimensions | SCD Type 1 + Type 2 | `stg_Products` |
| DimSupplier | Load Business Dimensions | SCD Type 1 + Type 2 | `stg_Suppliers` |
| DimEmployee | Load Business Dimensions | SCD Type 1 + Type 2 | `stg_Employees` |

### 6.2 Direct dimensions: DimDate and DimCurrency

These dimensions describe calendar and currency standards, which do not change, so no history is kept (Type 0).

**DimDate** It is not extracted from the operational system. They are loaded from a file generated in the laboratory classes and read through the project parameter `PackagePath` (`@[$Project::PackagePath] + "Files\\DimDate.csv"`), so no absolute path is used.
- `DimDate.csv`, with `DateKey` (YYYYMMDD), `FullDate`, `Year`, `Semester`, `Quarter`, `Month`, `MonthName`, `Week`, `DayNumberOfMonth`, `DayNumberOfYear`, `DayNumberOfWeek`, `DayOfWeek`, `Weekend` and `Season`.
- It is loaded **only if the table is empty** (an Execute SQL Task counts the rows and a precedence constraint skips the data flow otherwise), so the package can run any number of times without duplicating rows.

![Load DimDate](<screenshots/part2/Load DimDate.png>)

*Figure 26 – Control flow `Load Temporal Dimensions`.*

**DimCurrency.** The data flow reads `stg_Currency` (ISO code, name, symbol: EUR – Euro – €, GBP – Pound sterling – £). A **Lookup** on `DimCurrency` by `CurrencyCode` separates the rows:
- *No Match Output* → inserted into `DimCurrency` (new currency);
- *Match Output* → ignored (the currency already exists).

Since a currency never changes, there is no update path. Supporting a new currency only requires a new row in `stg_Currency`.

![Load DimCurrency](<screenshots/part2/Load DimCurrency.png>)

*Figure 27: Data flow `Load DimCurrency`.*

### 6.3 Slowly Changing Dimensions

DimCustomer, DimProduct, DimSupplier and DimEmployee use the SSIS **Slowly Changing Dimension** transformation, configured as defined in the Part 1 report (Section 6.2). The transformation compares each staging row with the dimension through the **business key** and sends it to one of three outputs:

| Output | When | Action |
|---|---|---|
| New Output | business key does not exist | insert a new row (`IsCurrent = 1`) |
| Changing Attribute Updates (Type 1) | a *changing* attribute differs | overwrite the value in place |
| Historical Attribute Inserts (Type 2) | a *historical* attribute differs | expire the current row, insert a new version |

**Detailed example: DimProduct.** The business key is `ProductID`. The attributes were classified as follows: `StandardUnitPrice` is *changing* (Type 1), because the price paid in each sale is already stored in `FactSales`; `ProductDesignation`, `CategoryName`, `FamilyReference`, `FamilyName`, `Classification` and `VATRate` are *historical* (Type 2), because a product that moves between categories or families must keep its past sales in the old one.

The data flow works as follows:
1. The `Product` source reads `stg_Products`.
2. **New Output** goes directly to the *Union All*.
3. **Historical Attribute Inserts** goes through *Set Old Record Expired Date* (a Derived Column that sets `ExpiredDate` to the load date) and *Expire Old Record* (an OLE DB Command that sets `IsCurrent = 0` and `ExpiredDate` on the current version), and then to the *Union All*, so the new version is inserted too.
4. **Changing Attribute Updates** goes to *Update DimProduct* (OLE DB Command).
5. After the *Union All*, *Set New Record Effective Date* sets `EffectiveDate` and `IsCurrent = 1` (and `ExpiredDate = NULL`) of the new rows, a *Data Conversion* aligns the data types with the dimension, and *Insert into DimProduct* writes them.

![Load DimProduct](<screenshots/part2/Load DimProduct.png>)

*Figure 28: Data flow `Load DimProduct` with the SCD transformation.*

**Other SCD dimensions.** DimCustomer, DimSupplier and DimEmployee follow exactly the same pattern, each with its own business key and attribute classification:

| Dimension | Business key | Type 1 (changing) | Type 2 (historical) |
|---|---|---|---|
| DimCustomer | `CustomerID` | Phone, Mobile, ContactName, Email | CustomerName, TaxNumber, Address, City, ZipCode, Zone, Country, CustomerType, Seller, PaymentTerms, Segment |
| DimSupplier | `SupplierID` | Phone, Mobile, Email, ContactName, ContactPosition | SupplierName, Address, City, Zip_code, TaxpayerNumber, Zone, Country, Type, PaymentTerms, Nationality |
| DimEmployee | `EmployeeID` | EmployeeName, Email | Role, Department |

Particularities:
- **DimCustomer** loads only the survivors of the de-duplication (Section 4): the source applies `SurvivorCustomerID = CustomerID`, so 26 source customers become 23 in the dimension, and duplicates never get their own `CustomerKey`.

### 6.4 Test

| Check | Expected | Result |
|---|---|---|
| 1st run (full load) | all rows inserted | ✔ |
| 2nd run, nothing changed | 0 rows in New, Historical and Changing outputs | ✔ |
| Type 1 change | row updated in place, no new row | ✔ |
| Type 2 change | old row with `IsCurrent = 0` and `ExpiredDate`, new row with `IsCurrent = 1` | ✔ |

![Load 1st Run](<screenshots/part2/1st Run.png>)

*Figure 29: 1st run (full load)*

![Load 2nd run](<screenshots/part2/2nd Run.png>)

*Figure 30: 2nd run, nothing changed *

![Load Type 1 change](<screenshots/part2/Type 1 change.png>)

*Figure 31: Type 1 change*

![Load Type 2 change](<screenshots/part2/Type 2 change.png>)

*Figure 32: Type 2 change*

## 7. Fact Loading

### 7.1 Overview

The fact tables are loaded by the child package `Load Facts`, after all the dimensions, because every fact row needs the surrogate keys of the dimensions. `FactCurrencyRate` is loaded first, because `FactSales` uses its rates.

| Fact table | Grain | Source | Business key |
|---|---|---|---|
| FactCurrencyRate | one exchange rate per day and currency | `stg_CurrencyRate` | `DateKey` + `SourceCurrencyKey` + `DestinationCurrencyKey` |
| FactSales | one invoice line | `stg_InvoiceLines` + `stg_Invoices` + `stg_Products` | all foreign keys + degenerate dimensions (`InvoiceID`, `InvoiceLineID`) |

Both data flows follow the same pattern:

1. **Surrogate key lookups**: each business value of the staging row is replaced by the key of the dimension.
2. **Fact already exist?**: a Lookup on the fact table by its business key.
   - *No Match Output* → the row is new and is inserted.
   - *Match Output* → the row already exists and goes to the next step.
3. **Fact equal?**: a second Lookup that compares the measures of the row with the stored ones.
   - *No Match Output* → at least one measure changed, so the row is updated.
   - *Match Output* → nothing changed and the row is ignored.

This makes the load **incremental and idempotent**: a second run without changes inserts and updates nothing, which is what the brief asks for ("only new data is loaded, and existing data is updated if it has changed").

### 7.2 FactCurrencyRate

![Load FactCurrencyRate](<screenshots/part2/Load FactCurrencyRate.png>)

*Figure 33: Data flow `Load FactCurrencyRate`.*

| Step | Component | What it does |
|---|---|---|
| 1 | OLE DB Source | reads `stg_CurrencyRate` (`CurrencyCode`, `RateDate`, `RateToEUR`) |
| 2 | Data Conversion | aligns the data types with the lookup columns |
| 3 | Lookup DateKey | `RateDate` → `DimDate.DateKey` |
| 4 | Lookup CurrencyKey | `CurrencyCode` → `SourceCurrencyKey` (`DimCurrency`) |
| 5 | Derived Column | `SourceDestinationExchangeRate = RateToEUR`; `DestinationSourceExchangeRate = ROUND(1 / RateToEUR, 6)` |
| 6 | Data Conversion 1 | converts both rates to `DECIMAL(18,6)`, the type of the table |
| 7 | Lookup euro CurrencyKey | finds the key of EUR → `DestinationCurrencyKey` (the standard currency) |
| 8 | Fact already Exist? | Lookup by `DateKey` + `SourceCurrencyKey` + `DestinationCurrencyKey` |
| 9 | Insert FactCurrencyRate | new rates (*No Match*) |
| 10 | Fact Equal? / Update FactCurrencyRate | existing rate whose value changed (*No Match* of the comparison) → OLE DB Command `UPDATE` |

The rates are stored in both directions, because the brief asks for the possibility of analysing in several currencies.

### 7.3 FactSales

The source query joins three staging tables:

- `stg_InvoiceLines`: the grain and the measures (quantity, prices, VAT, allocated shipping, in the original currency and in EUR);
- `stg_Invoices`: invoice date, currency, customer (`SurvivorCustomerID`) and employee;
- `stg_Products`: used **only to obtain the `SupplierID`** of the product, because the supplier is not stored in the invoice.

![Load FactSales](<screenshots/part2/Load FactSales.png>)

*Figure 34: Data flow `Load FactSales`*

**Surrogate key lookups**

| Lookup | Matched with | Notes |
|---|---|---|
| Lookup DateKey | `InvoiceDate` → `DimDate.DateKey` | |
| Lookup CurrencyKey | `CurrencyCode` → `DimCurrency.CurrencyKey` | |
| Lookup CustomerKey | `SurvivorCustomerID` → `DimCustomer` | |
| Lookup ProductKey | `ProductID` → `DimProduct` | |
| Lookup EmployeeKey | `EmployeeID` → `DimEmployee` | |
| Lookup SupplierKey | `SupplierID` → `DimSupplier` | *No Match Output* → Derived Column `SupplierKey null` sets `SupplierKey = -1` (Unknown supplier, rule P03); both outputs are joined by a **Union All** |

**Measures.** After the Union All:

1. **Lookup InverseRate** gets from FactCurrencyRate the exchange rate of the invoice currency on the invoice date (DateKey + CurrencyKey), using the last rate published on or before that date.
2. **Derived Column** calculates the *OriginalCurrency* measures: `UnitPrice`, `LineAmountWithoutVAT`, `VATAmount`, `LineAmountWithVAT` and `ShippingCostAllocated`, each one multiplied by the rate, for example `LineAmountWithoutVATOriginalCurrency * InverseRate`.
3. **Data Conversion 1** aligns the data types with NUMERIC(19,6).

**Insert or update.** The business key is the combination of all the foreign keys (`CustomerKey`, `ProductKey`, `EmployeeKey`, `SupplierKey`, `DateKey`, `CurrencyKey`) and the degenerate dimensions (`InvoiceID`, `InvoiceLineID`).

- **Fact Already Exist?**: Lookup on `FactSales` by this key. *No Match Output* → **FactSales** (insert).
- **Fact Equal?**: for the existing rows, a second Lookup compares all the measures. *No Match Output* → **Update FactSales** (OLE DB Command).

### 7.4 Test

| Check | Expected | Result |
|---|---|---|
| FactSales rows (1st run) | 93 (all invoice lines) | ✔ |
| FactCurrencyRate rows (1st run) | 1 506 | ✔ |
| 2nd run, nothing changed | 0 inserted, 0 updated | ✔ |

![Load 1st Run FactSales](<screenshots/part2/1st Run FactSales.png>)

*Figure 35: FactSales rows (1st run)*

![Load 1st Run FactCurrencyRate](<screenshots/part2/1st Run FactCurrencyRate.png>)

*Figure 36: FactCurrencyRate rows (1st run FactCurrencyRate)*

![2nd Run FactSales](<screenshots/part2/2nd Run FactSales.png>)

*Figure 37: 2nd run, nothing changed (FactSales)*

## 8. Analysis Services (SSAS)

### 8.1 Project

The folder `SSAS\MoreRhythm_SSAS` contains an Analysis Services project (`MoreRhythm_SSAS.smproj`, model file
`Model.bim`). It builds a semantic model (cube) on top of `MoreRhythm_DataMart`, so the data can be analysed by
measures, dimensions and hierarchies from Excel, SSMS or Power BI without writing SQL.

The Analysis Services instance on the development server runs in **Tabular** mode, so the project is a tabular model
(compatibility level 1600, SQL Server 2022 and later). It contains the same elements as a multidimensional cube:

| Multidimensional concept | In this project |
|---|---|
| Data source | `MoreRhythm_DataMart` (OLE DB, `localhost`, Windows authentication, service account) |
| Data source view | the 8 tables of the Data Mart, imported with `SELECT * FROM dbo.<table>` |
| Dimensions | DimDate, DimCustomer, DimProduct, DimEmployee, DimSupplier, DimCurrency |
| Measure groups | FactSales, FactCurrencyRate |
| Dimension usage | relationships fact → dimension on the surrogate keys (many-to-one) |
| Hierarchies | defined in each dimension table (Section 1.3) |

![SSAS model diagram](screenshots/part2/ssas_diagram.png)

*Figure 38 – Model diagram of `MoreRhythm_SSAS` in Visual Studio: FactSales and FactCurrencyRate with their dimensions.*

### 8.2 Relationships

| From (many) | To (one) | Note |
|---|---|---|
| FactSales[CustomerKey], [ProductKey], [EmployeeKey], [SupplierKey], [DateKey], [CurrencyKey] | the six dimensions | star schema |
| FactCurrencyRate[DateKey] | DimDate[DateKey] | |
| FactCurrencyRate[SourceCurrencyKey] | DimCurrency[CurrencyKey] | active |
| FactCurrencyRate[DestinationCurrencyKey] | DimCurrency[CurrencyKey] | inactive (role-playing; only one path to a table can be active) |

The surrogate keys are hidden in the fact tables, so users only see business attributes. `DimDate` is marked as the
date table (key `FullDate`), `MonthName` is sorted by `Month` and `DayOfWeek` by `DayNumberOfWeek`.

### 8.3 Hierarchies

| Dimension | Hierarchy | Levels |
|---|---|---|
| DimDate | Calendar | Year → Semester → Quarter → MonthName → FullDate |
| DimDate | Year-Week | Year → Week → FullDate |
| DimDate | Year-Quarter-Month | Year → Quarter → MonthName |
| DimProduct | Category-Product | CategoryName → ProductDesignation |
| DimProduct | Family-Product | FamilyName → ProductDesignation |
| DimProduct | Product | CategoryName → FamilyName → ProductDesignation |
| DimCustomer | Customer type-Customer | CustomerType → CustomerName |
| DimCustomer | Zone-Customer | Zone → CustomerName |
| DimCustomer | Customer geography | Zone → City → CustomerName |
| DimSupplier | Supplier zone-Supplier | Zone → SupplierName |
| DimEmployee | Organisation | Department → Role → EmployeeName |

These are the drill paths needed by the analyses A1–A10 (e.g. A9: zone → customer and quarter → month; A10: supplier
zone → supplier).

### 8.4 Measures

| Folder | Measure | Expression |
|---|---|---|
| Sales (EUR) | Sales incl VAT | `SUM ( FactSales[LineAmountWithVATStandardCurrency] )` |
| Sales (EUR) | Sales excl VAT | `SUM ( FactSales[LineAmountWithoutVATStandardCurrency] )` |
| Sales (EUR) | VAT | `SUM ( FactSales[VATAmountStandardCurrency] )` |
| Sales (EUR) | Shipping | `SUM ( FactSales[ShippingCostAllocatedStandardCurrency] )` |
| Sales (EUR) | Average unit price | `AVERAGE ( FactSales[UnitPriceStandardCurrency] )` |
| Sales (original currency) | Sales incl VAT / Sales excl VAT / VAT / Shipping (original currency) | the same sums on the `...OriginalCurrency` columns |
| Counts | Units sold | `SUM ( FactSales[Quantity] )` |
| Counts | Invoice lines | `COUNTROWS ( FactSales )` |
| Counts | Invoices | `DISTINCTCOUNT ( FactSales[InvoiceID] )` |
| Time | Sales YTD | `TOTALYTD ( [Sales incl VAT], DimDate[FullDate] )` (only where there are sales) |
| Currency | Average rate / Average inverse rate | `AVERAGE` of the two rate columns of FactCurrencyRate |

The measures exist in the standard currency (EUR) and in the original currency of the invoice, the two
representations of every amount in `FactSales` (Part 1).

### 8.5 Deployment, processing and test

The project deploys to the server `localhost`, database `MoreRhythm_SSAS` (project properties). Processing
(*Process All*) reads all tables from the Data Mart. The Analysis Services service account
`NT Service\MSSQLServerOLAPService` has read access (`db_datareader`) to `MoreRhythm_DataMart`.

![SSAS processing](screenshots/part2/ssas_process.png)

*Figure 39 – Process All: the 8 tables loaded (51 500 dates, 23 customers, 65 products, 93 sales lines, 1 506 rates).*

The cube was queried with DAX (SSMS, connection to Analysis Services) and compared with SQL on the Data Mart:

| Check | Cube | SQL on the Data Mart |
|---|---|---|
| Invoice lines / invoices | 93 / 37 | 93 / 37 |
| Sales incl VAT / excl VAT / VAT | 48 358.43 / 39 315.80 / 9 042.63 | same |
| Shipping | 982.895 | 982.895 |
| Sales incl VAT 2025 by zone: Centro / Norte / Sul / Espanha | 19 665.24 / 18 209.90 / 6 737.94 / 3 745.35 | same |
| A9: sales excl VAT 2025, categories Ar, Cordas, Membranas | 33 967.00 | same |
| A8: VAT, spring 2025 | 3 946.80 | same |
| Sales YTD Jan → May 2025 | 12 276.38 → 27 251.63 → 34 096.58 → 45 683.18 → 48 358.43 | same |

Example query (SSMS → Connect → Analysis Services → `localhost` → New Query on `MoreRhythm_SSAS`):

```
EVALUATE
SUMMARIZECOLUMNS ( DimCustomer[Zone], FILTER ( ALL ( DimDate[Year] ), DimDate[Year] = 2025 ),
                   "Sales incl VAT", [Sales incl VAT] )
```

## 9. Analyses in Power BI

### 9.1 The model

The report `PowerBI/MoreRhythm_PersonA.pbix` (also kept as a Power BI project in `PowerBI/pbip/`, a text format that
works well with Git) reads the Data Mart `MoreRhythm_DataMart` in **Import** mode, after a full run of the ETL
(`Data Mart ETL Package`): 93 sales lines, 23 customers, 65 products, 14 suppliers, 6 employees.

It imports the fact table `FactSales` and the dimensions `DimDate`, `DimCustomer`, `DimProduct`, `DimEmployee`,
`DimSupplier` and `DimCurrency`. `FactCurrencyRate` is not needed: the amounts in `FactSales` are already in EUR.
Each dimension has a *many-to-one* relationship with `FactSales` on its surrogate key, with single filter
direction (a star schema). The keys in `FactSales` are hidden, so the user only sees descriptive fields.

![Power BI model](screenshots/part2/a11_model.png)

*Figure 40 – Model view: `FactSales` in the middle, one relationship to each dimension.*

Other settings:

- `DimDate` is marked as the **date table** (key `FullDate`), which makes the time-intelligence functions work.
- `MonthName` is **sorted by** `Month`, so the months appear January, February, … and not alphabetically.
- Numeric attributes of the dimensions (year, quarter, IDs) do not summarize; all totals come from measures.

**Hierarchies** (the roll-up and drill-down paths of the analyses):

| Hierarchy | Table | Levels |
|---|---|---|
| Calendar | DimDate | Year → Semester → Quarter → MonthName |
| Quarter-Month | DimDate | Quarter → MonthName |
| Product | DimProduct | CategoryName → FamilyName → ProductDesignation |
| Customer geography | DimCustomer | Zone → City → CustomerName |
| Zone-Customer | DimCustomer | Zone → CustomerName |
| Organisation | DimEmployee | Department → Role → EmployeeName |

**Measures** (all in EUR, the standard currency):

| Measure | DAX |
|---|---|
| Sales incl VAT | `SUM ( FactSales[LineAmountWithVATStandardCurrency] )` |
| Sales excl VAT | `SUM ( FactSales[LineAmountWithoutVATStandardCurrency] )` |
| VAT | `SUM ( FactSales[VATAmountStandardCurrency] )` |
| Shipping | `SUM ( FactSales[ShippingCostAllocatedStandardCurrency] )` |
| Units sold | `SUM ( FactSales[Quantity] )` |
| Share of sales % | `DIVIDE ( [Sales excl VAT], CALCULATE ( [Sales excl VAT], ALLSELECTED ( DimEmployee ) ) )` |
| Rank in zone | `IF ( ISINSCOPE ( DimCustomer[CustomerName] ) && NOT ISBLANK ( [Sales incl VAT] ), RANKX ( FILTER ( ALLSELECTED ( DimCustomer[CustomerName] ), NOT ISBLANK ( [Sales incl VAT] ) ), [Sales incl VAT], , DESC, DENSE ) )` |
| Sales YTD | `IF ( NOT ISBLANK ( [Sales incl VAT] ), TOTALYTD ( [Sales incl VAT], DimDate[FullDate] ) )` |
| Sales previous month | `IF ( NOT ISBLANK ( [Sales incl VAT] ), CALCULATE ( [Sales incl VAT], DATEADD ( DimDate[FullDate], -1, MONTH ) ) )` |
| MoM growth % | `IF ( NOT ISBLANK ( [Sales incl VAT] ), DIVIDE ( [Sales incl VAT] - [Sales previous month], [Sales previous month] ) )` |

The quantity measure is called *Units sold* because a measure cannot have the same name as the column `Quantity`.
The time measures return nothing for months without sales, so charts and tables stop at the last month with data.

Every number in this chapter was also checked with SQL directly on the Data Mart (`SQL Scripts/Tests/A11_Expected.sql`)
and with DAX queries on the model; all results are the same.

### 9.2 Required analyses

Each analysis is one report page with a **matrix** and **page filters** for the period (and the categories in A9).

**A1 – Sales incl. VAT, first semester 2025, by geographical zone and product category.**
Filters `Year = 2025`, `Semester = 1`. Total **48 358.43 €**; Centro sells the most (19 665.24 €), Cordas is the
strongest category (21 158.46 €).

![A1](screenshots/part2/a11_a1.png)

*Figure 41 – A1: zone × category, sales incl. VAT.*

![A1 filters](screenshots/part2/a11_a1_filters.png)

*Figure 42 – The same page with the Filters pane: the period is set by page filters (Semester = 1, Year = 2025).*

**A2 – Shipping costs, February 2025, by customer city and product family.** Filters `Year = 2025`, `Month = 2`.
The cities are the columns, because the family names are long. Total **304.25 €**.

![A2](screenshots/part2/a11_a2.png)

*Figure 43 – A2: product family × customer city, allocated shipping.*

**A3 – Quantities sold, first quarter 2025, by supplier and employee.** Filters `Year = 2025`, `Quarter = 1`.
Total **263 units**; the largest cell is Bruno Silva Matos × Jorge Junqueira (52).

![A3](screenshots/part2/a11_a3.png)

*Figure 44 – A3: supplier × employee, units sold.*

**A4 – Sales excl. VAT and VAT, 2025, by customer and employee.** Filter `Year = 2025`. Two measures per employee.
Total **39 315.80 €** without VAT and **9 042.63 €** VAT.

![A4](screenshots/part2/a11_a4.png)

*Figure 45 – A4: customer × employee, sales excl. VAT and VAT.*

**A9 – Sales excl. VAT and shipping per customer with roll-up to zone, per month with roll-up to quarter, 2025,
categories Ar, Cordas and Membranas.** Filters `Year = 2025`, `CategoryName in (Ar, Cordas, Membranas)`. Rows use the
hierarchy *Zone-Customer*, columns the hierarchy *Quarter-Month*, so the matrix shows the subtotal of each zone and of
each quarter. Total **33 967.00 €** sales and **849.10 €** shipping (Q1 25 538.00 €, Q2 8 429.00 €).

![A9](screenshots/part2/a11_a9.png)

*Figure 46 – A9: customers grouped by zone × months grouped by quarter.*

### 9.3 Own analyses (from simple to complex)

**O1 – Sales over time with drill-down (simple).** Column chart on the hierarchy *Calendar*, drilled down from Year to
Month with *Expand all down one level*: the axis shows month, quarter, semester and year together. February is the
best month (12 175.00 €); May has only one day of sales.

![O1](screenshots/part2/a11_o1.png)

*Figure 47 – O1: sales excl. VAT, Year → Semester → Quarter → Month.*

**O2 – Products: category → family → product (simple–medium).** Matrix on the hierarchy *Product*, sorted by sales.
Cordas brings the most money (17 202.00 € from 51 units); Pilhas sells the most units (112) but only 116.00 € —
many cheap items. Expanding Cordas shows its best product, the Guitarra portuguesa (4 724.00 €).

![O2](screenshots/part2/a11_o2.png)

*Figure 48 – O2: units and sales by product hierarchy, Cordas expanded.*

**O3 – Share of sales by organisation (medium).** Matrix on the hierarchy *Organisation* with the measure
*Share of sales %*. Because it uses `ALLSELECTED`, the share is always of the total that is visible.
Elvira Cristina P. Andrade sells 26.4 % alone; the two directors together 35.3 %.

![O3](screenshots/part2/a11_o3.png)

*Figure 49 – O3: Department → Role → Employee with share of sales.*

**O4 – Best customers inside each zone (medium–complex).** Matrix on *Zone-Customer* with *Rank in zone*. `RANKX`
over `ALLSELECTED` customers ranks the customers again inside each zone. The number 1 of Norte, Coro N. Senhora
Assunção (9 491.91 €), is the customer that A9 de-duplicated (customers 5 and 26 together).

![O4](screenshots/part2/a11_o4.png)

*Figure 50 – O4: customers ranked inside each zone.*

**O5 – Running total and month-over-month growth (complex).** Combo chart with monthly sales (columns) and the
year-to-date total (line, `TOTALYTD`), and a table with the previous month (`DATEADD`) and the growth. The running
total reaches 48 358.43 € in May; growth: February +22.0 %, March −54.3 %, April +69.3 %, May −76.9 %.

![O5](screenshots/part2/a11_o5.png)

*Figure 51 – O5: monthly sales, year-to-date total and month-over-month growth.*

### 9.4 Check of the results

| Analysis | Power BI | SQL on the Data Mart |
|---|---|---|
| A1 total / Centro × Ar / Norte × Cordas | 48 358.43 / 7 826.49 / 8 209.02 | same |
| A2 total | 304.25 | same |
| A3 total / Bruno Silva Matos × Jorge Junqueira | 263 / 52 | same |
| A4 sales excl. VAT / VAT | 39 315.80 / 9 042.63 | same |
| A9 sales / shipping | 33 967.00 / 849.10 | same |
| O3 Elvira | 26.4 % | same |
| O5 YTD May | 48 358.43 | same |

## 10. Analyses in Power BI – second part

### 10.1 Model additions

The model, relationships and the base measures (`Sales incl VAT`, `Sales excl VAT`, `VAT`, `Shipping`,
`Units sold`) are those of the previous chapter (model of the first part of the analyses). For the analyses below, the following hierarchies were added:

| Hierarchy | Table | Levels | Used in |
|---|---|---|---|
| Category-Product | DimProduct | CategoryName → ProductDesignation | A5 |
| Family-Product | DimProduct | FamilyName → ProductDesignation | A6, A10 |
| Customer type | DimCustomer | CustomerType → CustomerName | A7 |
| Supplier zone | DimSupplier | Zone → SupplierName | A10 |
| Classification-Family | DimProduct | Classification → FamilyName | P1 |

### 10.2 Required analyses

**A5 – Sales incl. VAT on the last day of each month, 2025, by product category, drill-down to product.**
Filters `Year = 2025` and last day of the month (`FullDate = EOMONTH(FullDate)`). Columns: `MonthName`; rows: hierarchy *Category-Product*; value: *Sales incl VAT*.
Last days with sales: 31 Jan, 28 Feb, 31 Mar, 30 Apr.

![A5](screenshots/part2/b12_a5.png)

*Figure 52 – A5: category × month-end, with the product level expanded.*

**A6 – Sales incl. VAT to customers in the North, week 6 of 2025, by product family, drill-down to product.**
Filters `Year = 2025`, `Week = 6`, `Zone = Norte`. The sample has no invoice in week 6 (the
invoices are dated 31 Jan, 28 Feb, 31 Mar, 30 Apr and 1 May), so the page is empty; the figure shows the
same page for week 5 (1 982.51 €), which proves the drill-down.

![A6](screenshots/part2/b12_a6.png)

*Figure 53 – A6: product family → product, North, shown for week 5 (week 6 has no sales).*

**A7 – Sales for the first four months of 2025 by customer and product, roll-up only to customer type.**
Filters `Year = 2025`, `Month = "January, February, March, April"`. Rows: hierarchy *Customer type*; columns/second level: product.
Total **45 683,18€**; the customer type with the most sales is "Cliente Final" (27 080,91 €).

![A7](screenshots/part2/b12_a7.png)

*Figure 54 – A7: customer type → customer × product.*

**A8 – VAT invoiced in spring 2025, by customer city and product family.**
Filter `Season` to Spring and `Year` to 2025. Total VAT **3 946,80 €**; Bairro Alem Rio has the most VAT (532,68 €).

![A8](screenshots/part2/b12_a8.png)

*Figure 55 – A8: customer city × product family, VAT.*

**A10 – Sales incl. VAT and quantities at weekends, Q2 2025, families Acessórios, Amplificadores and Teclados,
by supplier zone (drill to supplier) and customer zone (drill to customer).**
Filters `Year = 2025`, `Quarter = 2`, `WeekDay = "Sunday" and "Saturday"`, `FamilyName in (...)`. Rows: *Supplier zone*; columns:
*Zone-Customer*. The sample has no sales at weekends: all invoice dates are working days (Fri, Fri, Mon, Wed,
Thu), and the families Amplificadores and Teclados do not exist in the data, so the result is empty. The figure shows the same page without these two filters.

![A10](screenshots/part2/b12_a10.png)

*Figure 56 – A10: supplier zone and customer zone, Q2 2025, without the weekend and family filters.*

### 10.3 Own analyses

**P1 – Sales over time by customer zone (simple).** Column chart on the *Date* hierarchy
(Year → Quarter → Month → Day) with the customer zone as legend. Sales concentrate on the invoice dates
(31 Jan, 28 Feb, 31 Mar, 30 Apr and 1 May). Norte leads in February; Sul grows from January to
April.

![P1](screenshots/part2/Own_Analysis_1.png)

*Figure 57 – P1: sales incl. VAT by month and customer zone.*

**P2 – Sales by department, role and employee (medium).** Column chart on the *Organisation* hierarchy,
with drill-down from department to employee. Administrativo sells the most (20 984,78 € incl. VAT), followed by Direcção
(17 072,40 €) and Armazenagem (10 301,25 €).

![P2](screenshots/part2/Own_Analysis_2.png)

*Figure 58 – P2: sales incl. VAT by Department → Role → Employee.*

**P3 – Sales share by classification and family (simple).** Treemap on the hierarchy
*Classification → Family*. Instrumentos accounts for the large majority of sales; Aparelhos, Acessórios, Pilhas
and Peças share the rest.

![P3](screenshots/part2/Own_Analysis_3.png)

*Figure 59 – P3: share of sales incl. VAT by classification and family.*

**P4 – Product category mix inside each customer zone (medium).** 100 % stacked columns: axis `Zone`, legend
`CategoryName`. Cordas make up most of the sales in every zone; Norte is the only zone with a large share
of Leitor de Mp3, and Espanha has no Membranas.

![P4](screenshots/part2/Own_Analysis_4.png)

*Figure 60 – P4: category mix by customer zone.*

**P5 – Quantity sold vs sales value by customer type (complex).** Scatter chart with units sold on the x axis,
sales incl. VAT on the y axis and one bubble per customer, coloured by type (Cliente Final, Revendedor,
Funcionário). It shows that a few high-value items matter more than the high-volume cheap items.

![P5](screenshots/part2/Own_Analysis_5.png)

*Figure 61 – P5: units sold vs sales by customer type.*

### 10.4 Check of the results

| Analysis | Power BI | SQL on the Data Mart |
|---|---|---|
| A5 sales on the last day of each month, 2025 | 45 683,18 | same |
| A6 North, week 6 / week 5 | empty / 1 982,51 | same |
| A7 January–April total / Cliente Final | 45 683,18 / 27 080,91 | same |
| A8 VAT, spring 2025 / Bairro Alem Rio | 3 946,80 / 532,68 | same |
| A10 weekends, Q2 2025 | empty | same |
| P2 Administrativo / Direcção / Armazenagem (incl. VAT) | 20 984,78 / 17 072,40 / 10 301,25 | same |

## 11. Optimizations

The sample database is small, but the ETL was designed to stay fast when the volume grows. The techniques used and
their expected benefit:

| Technique | Where | Benefit |
|---|---|---|
| **Incremental extraction with watermarks** | `Load Staging Area`, `etl_LoadControl` | only rows changed since the last successful run are read; a run without changes extracts 0 rows instead of the whole source |
| **Transient staging tables** (truncate at the start of each run) | `stg_` tables | every later step (cleansing, matching, dimension and fact loading) works only on the changed rows, not on the whole history |
| **Fast load** (`TABLOCK, CHECK_CONSTRAINTS`, one commit per batch) | all OLE DB Destinations | bulk insert with minimal logging instead of row-by-row inserts |
| **Conversions in the source query** (trim, empty → NULL, exact `CAST` to the destination types) | extraction queries | no Data Conversion components and fewer buffer copies in the Staging Area data flows |
| **Set-based SQL** for cleansing, de-duplication, shipping allocation and EUR conversion | `Cleanse Staging`, `Match Customers`, `Allocate Shipping and EUR` | one `UPDATE` per rule on all rows of the run instead of a row-by-row script or OLE DB Command |
| **Blocking in the fuzzy matching** (exact `ZipCode` + fuzzy name) | `Fuzzy Group Customers` | customers are only compared inside the same zip code, so the number of comparisons grows much more slowly than n² |
| **Lookups with full cache** | fact loading (surrogate keys, *Fact already exist?*, *Fact equal?*) | the dimension keys are read into memory once; each fact row is matched in memory instead of querying the database |
| **Insert only new facts, update only changed facts** | `Load Facts` | unchanged rows are ignored, so a re-run writes nothing |
| **DimDate loaded only once** | `Load Temporal Dimensions` (*Is DimDate Empty?*) | the 51 500 calendar rows are not reloaded on every run |
| **SCD wizard on the changed rows only** | `Load Business Dimensions` | the dimension comparison only processes the customers/products/suppliers/employees of the current run |
| **Delay Validation = True** on every control flow component | all packages | validation is done when the task runs, so tables created at the start of the run (Create DBs) do not make the package fail during validation |
| **Tabular in-memory model** | SSAS | aggregations are computed in memory with columnar compression; queries return in milliseconds |

**Test.** On the test server the full load of new databases takes about 20–40 seconds; the second run, with no changes
in the source, extracts, inserts and updates 0 rows.

## 12. Conclusions

The Integration Services project loads the MoreRhythm data mart from an empty server in one run of the master
package, and every later run only processes what changed in the source. The tests on new databases gave the
expected result: 26 source customers become 23 after the de-duplication, all 93 invoice lines reach `FactSales`
with their shipping share and EUR amounts (shipping 982.895, sales incl. VAT 48 358.43), no fact row points to a
missing dimension row, and a second run without changes extracts, inserts and updates nothing.

The main decisions of Part 1 were kept: a Staging Area with error tables for rejected rows, fuzzy matching to remove
duplicate customers, shipping allocated in proportion to the line totals, the euro as standard currency with the
rate of the invoice date, and slowly changing dimensions (Type 1 and Type 2). No absolute path is used: servers,
databases and the project folder come from project parameters.

The Analysis Services model offers the same Data Mart as a cube with measures in EUR and in the original currency and
the hierarchies needed by the analyses; its totals are equal to those of the Data Mart.

The Power BI analyses answer the questions of the brief and the team's own questions, and their totals were checked
against SQL queries on the Data Mart. Some required analyses are empty in this sample (no sales in week 6 or at
weekends); the report shows them with the filters relaxed to prove that the pages work.
