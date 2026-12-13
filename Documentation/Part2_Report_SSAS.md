## 1. Analysis Services (SSAS)

### 1.1 Project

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

*Figure 1 – Model diagram of `MoreRhythm_SSAS` in Visual Studio: FactSales and FactCurrencyRate with their dimensions.*

### 1.2 Relationships

| From (many) | To (one) | Note |
|---|---|---|
| FactSales[CustomerKey], [ProductKey], [EmployeeKey], [SupplierKey], [DateKey], [CurrencyKey] | the six dimensions | star schema |
| FactCurrencyRate[DateKey] | DimDate[DateKey] | |
| FactCurrencyRate[SourceCurrencyKey] | DimCurrency[CurrencyKey] | active |
| FactCurrencyRate[DestinationCurrencyKey] | DimCurrency[CurrencyKey] | inactive (role-playing; only one path to a table can be active) |

The surrogate keys are hidden in the fact tables, so users only see business attributes. `DimDate` is marked as the
date table (key `FullDate`), `MonthName` is sorted by `Month` and `DayOfWeek` by `DayNumberOfWeek`.

### 1.3 Hierarchies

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

### 1.4 Measures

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

### 1.5 Deployment, processing and test

The project deploys to the server `localhost`, database `MoreRhythm_SSAS` (project properties). Processing
(*Process All*) reads all tables from the Data Mart. The Analysis Services service account
`NT Service\MSSQLServerOLAPService` has read access (`db_datareader`) to `MoreRhythm_DataMart`.

![SSAS processing](screenshots/part2/ssas_process.png)

*Figure 2 – Process All: the 8 tables loaded (51 500 dates, 23 customers, 65 products, 93 sales lines, 1 506 rates).*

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
