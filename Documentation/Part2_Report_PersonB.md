### 6. Dimension Loading

#### 6.1 Overview

The dimensions are loaded by the child packages `Load Temporal Dimensions` and `Load Business Dimensions`. They fall into two groups, according to the SCD strategy defined in Part 1 (Section 6.2).

| Dimension | Package | Strategy | Source |
|---|---|---|---|
| DimDate | Load Temporal Dimensions | Direct, static (Type 0) | `Files\DimDate.csv` |
| DimCurrency | Load Business Dimensions | Direct, static (Type 0) | `stg_Currency` |
| DimCustomer | Load Business Dimensions | SCD Type 1 + Type 2 | `stg_Customers` (survivors only) |
| DimProduct | Load Business Dimensions | SCD Type 1 + Type 2 | `stg_Products` |
| DimSupplier | Load Business Dimensions | SCD Type 1 + Type 2 | `stg_Suppliers` |
| DimEmployee | Load Business Dimensions | SCD Type 1 + Type 2 | `stg_Employees` |

#### 6.2 Direct dimensions: DimDate and DimCurrency

These dimensions describe calendar and currency standards, which do not change, so no history is kept (Type 0).

**DimDate** It is not extracted from the operational system. They are loaded from a file generated in the laboratory classes and read through the project parameter `PackagePath` (`@[$Project::PackagePath] + "Files\\DimDate.csv"`), so no absolute path is used.
- `DimDate.csv`, with `DateKey` (YYYYMMDD), `FullDate`, `Year`, `Semester`, `Quarter`, `Month`, `MonthName`, `Week`, `DayNumberOfMonth`, `DayNumberOfYear`, `DayNumberOfWeek`, `DayOfWeek`, `Weekend` and `Season`.
- It is loaded **only if the table is empty** (an Execute SQL Task counts the rows and a precedence constraint skips the data flow otherwise), so the package can run any number of times without duplicating rows.

![Load DimDate](<screenshots/part2/Load DimDate.png>)

*Figure X – Control flow `Load Temporal Dimensions.*

**DimCurrency.** The data flow reads `stg_Currency` (ISO code, name, symbol: EUR – Euro – €, GBP – Pound sterling – £). A **Lookup** on `DimCurrency` by `CurrencyCode` separates the rows:
- *No Match Output* → inserted into `DimCurrency` (new currency);
- *Match Output* → ignored (the currency already exists).

Since a currency never changes, there is no update path. Supporting a new currency only requires a new row in `stg_Currency`.

![Load DimCurrency](<screenshots/part2/Load DimCurrency.png>)

*Figure Y: Data flow `Load DimCurrency`.*

#### 6.3 Slowly Changing Dimensions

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

*Figure Z: Data flow `Load DimProduct` with the SCD transformation.*

**Other SCD dimensions.** DimCustomer, DimSupplier and DimEmployee follow exactly the same pattern, each with its own business key and attribute classification:

| Dimension | Business key | Type 1 (changing) | Type 2 (historical) |
|---|---|---|---|
| DimCustomer | `CustomerID` | Phone, Mobile, ContactName, Email | CustomerName, TaxNumber, Address, City, ZipCode, Zone, Country, CustomerType, Seller, PaymentTerms, Segment |
| DimSupplier | `SupplierID` | Phone, Mobile, Email, ContactName, ContactPosition | SupplierName, Address, City, Zip_code, TaxpayerNumber, Zone, Country, Type, PaymentTerms, Nationality |
| DimEmployee | `EmployeeID` | EmployeeName, Email | Role, Department |

Particularities:
- **DimCustomer** loads only the survivors of the de-duplication (Section 4): the source applies `SurvivorCustomerID = CustomerID`, so 26 source customers become 23 in the dimension, and duplicates never get their own `CustomerKey`.

#### 6.4 Test

| Check | Expected | Result |
|---|---|---|
| 1st run (full load) | all rows inserted | ✔ |
| 2nd run, nothing changed | 0 rows in New, Historical and Changing outputs | ✔ |
| Type 1 change | row updated in place, no new row | ✔ |
| Type 2 change | old row with `IsCurrent = 0` and `ExpiredDate`, new row with `IsCurrent = 1` | ✔ |

![Load 1st Run](<screenshots/part2/1st Run.png>)

*Figure A: 1st run (full load)*

![Load 2nd run](<screenshots/part2/2nd Run.png>)

*Figure B: 2nd run, nothing changed *

![Load Type 1 change](<screenshots/part2/Type 1 change.png>)

*Figure C: Type 1 change*

![Load Type 2 change](<screenshots/part2/Type 2 change.png>)

*Figure D: Type 2 change*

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

*Figure E: Data flow `Load FactCurrencyRate`.*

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

*Figure F: Data flow `Load FactSales`*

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

*Figure G: FactSales rows (1st run)*

![Load 1st Run FactCurrencyRate](<screenshots/part2/1st Run.png>)

*Figure H: FactCurrencyRate rows (1st run FactCurrencyRate)*

![2nd Run FactSales](<screenshots/part2/2nd Run FactSales.png>)

*Figure I: 2nd run, nothing changed (FactSales)*



