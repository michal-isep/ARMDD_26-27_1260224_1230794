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

> Figure X: Control flow `Load Temporal Dimensions`. *[screenshot]*

**DimCurrency.** The data flow reads `stg_Currency` (ISO code, name, symbol: EUR – Euro – €, GBP – Pound sterling – £). A **Lookup** on `DimCurrency` by `CurrencyCode` separates the rows:
- *No Match Output* → inserted into `DimCurrency` (new currency);
- *Match Output* → ignored (the currency already exists).

Since a currency never changes, there is no update path. Supporting a new currency only requires a new row in `stg_Currency`.

> Figure Y: Data flow `Load DimCurrency`. *[screenshot]*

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

> Figure Z: Data flow `Load DimProduct` with the SCD transformation. *[screenshot]*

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
| 1st run (full load) | all rows inserted | [ ] |
| 2nd run, nothing changed | 0 rows in New, Historical and Changing outputs | [ ] |
| Type 1 change in staging (e.g. a product price) | row updated in place, no new row | [ ] |
| Type 2 change in staging (e.g. a product family) | old row with `IsCurrent = 0` and `ExpiredDate`, new row with `IsCurrent = 1` | [ ] |
| DimCustomer row count | 23 | [ ] |
| DimCurrency row count | 2 (EUR, GBP) | [ ] |
