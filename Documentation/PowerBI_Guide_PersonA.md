# Power BI – Person A (analyses 1, 2, 3, 4, 9 + 5 own)

Every analysis has a **check value**. The total in Power BI must be exactly that number. The same numbers come out of
`SQL Scripts\Tests\A11_Expected.sql` in SSMS.

All amounts are in **EUR** (the `...StandardCurrency` columns of `FactSales`).

The finished report is `PowerBI\MoreRhythm_PersonA.pbix` (also as a Power BI project in `PowerBI\pbip\`).
This guide shows how it was built, step by step. The quantity measure is called `Units sold`, because a measure
cannot have the same name as the column `Quantity`.

---

## Part 0 – Set up the model (once)

### 0.1 Load the data

1. Open **Power BI Desktop**.
2. Click **Get data** → **SQL Server**.
3. Fill in:
   - **Server:** `localhost`
   - **Database:** `MoreRhythm_DataMart`
   - **Data Connectivity mode:** **Import**
4. Click **OK**.
5. If it asks how to sign in: choose **Windows** → **Use my current credentials** → **Connect**.
6. If it shows an error about the certificate / encryption: click **OK**. When it asks to connect without
   encryption, click **OK** again.
7. In the **Navigator**, tick these 8 tables:
   `DimCurrency`, `DimCustomer`, `DimDate`, `DimEmployee`, `DimProduct`, `DimSupplier`, `FactCurrencyRate`, `FactSales`.
8. Click **Load**.
9. **File → Save As** → save as `C:\Users\Admin\Documents\ISEP\ARMDD\PowerBI\MoreRhythm_PersonA.pbix`
   (create the folder `PowerBI` if it does not exist).

### 0.2 Relationships

1. On the left, click the **Model view** icon (the third icon, three connected boxes).
2. Every line must go from `FactSales` or `FactCurrencyRate` to a dimension. Check that these exist
   (hover over a line to see its columns):

   | From | To |
   |---|---|
   | FactSales[CustomerKey] | DimCustomer[CustomerKey] |
   | FactSales[ProductKey] | DimProduct[ProductKey] |
   | FactSales[EmployeeKey] | DimEmployee[EmployeeKey] |
   | FactSales[SupplierKey] | DimSupplier[SupplierKey] |
   | FactSales[DateKey] | DimDate[DateKey] |
   | FactSales[CurrencyKey] | DimCurrency[CurrencyKey] |
   | FactCurrencyRate[DateKey] | DimDate[DateKey] |
   | FactCurrencyRate[SourceCurrencyKey] | DimCurrency[CurrencyKey] |

3. **A missing one:** drag the column from the fact table onto the column of the dimension
   (e.g. drag `FactSales.SupplierKey` onto `DimSupplier.SupplierKey`). In the window that opens, check
   **Cardinality = Many to one (*:1)** and **Cross filter direction = Single** → **OK**.
4. **A wrong one** (a line between two **Dim** tables, e.g. on `PaymentTerms` or `Email`): right-click the line →
   **Delete** → **Yes**.

### 0.3 Mark the date table

1. Click the **Table view** icon on the left (the second icon, a grid).
2. On the right, in **Data**, click the table **DimDate**.
3. At the top, **Table tools** → **Mark as date table**.
4. **Date column:** `FullDate` → **OK** (or **Save**).

### 0.4 Sort the month names in calendar order

1. Still in **Table view**, **DimDate**, click the column header **MonthName**.
2. At the top, **Column tools** → **Sort by column** → **Month**.

### 0.5 Hierarchies

Go back to **Report view** (first icon on the left). In the **Data** pane on the right:

| Hierarchy | Table | Levels (in this order) |
|---|---|---|
| `Calendar` | DimDate | Year → Semester → Quarter → MonthName |
| `Quarter-Month` | DimDate | Quarter → MonthName |
| `Product` | DimProduct | CategoryName → FamilyName → ProductDesignation |
| `Customer geography` | DimCustomer | Zone → City → CustomerName |
| `Zone-Customer` | DimCustomer | Zone → CustomerName |
| `Organisation` | DimEmployee | Department → Role → EmployeeName |

How to make one, e.g. `Calendar`:
1. Expand **DimDate**, right-click **Year** → **Create hierarchy**. A new item `Year Hierarchy` appears.
2. Right-click `Year Hierarchy` → **Rename** → type `Calendar` → **Enter**.
3. Right-click **Semester** → **Add to hierarchy** → **Calendar**.
4. Right-click **Quarter** → **Add to hierarchy** → **Calendar**.
5. Right-click **MonthName** → **Add to hierarchy** → **Calendar**.

Make the other five in the same way, each with the levels in the order of the table above
(first level = the column you right-click with **Create hierarchy**).

### 0.6 Measures

For each line: in the **Data** pane right-click **FactSales** → **New measure**, paste the line in the formula bar at
the top, press **Enter**.

```dax
Sales incl VAT = SUM ( FactSales[LineAmountWithVATStandardCurrency] )
```
```dax
Sales excl VAT = SUM ( FactSales[LineAmountWithoutVATStandardCurrency] )
```
```dax
VAT = SUM ( FactSales[VATAmountStandardCurrency] )
```
```dax
Shipping = SUM ( FactSales[ShippingCostAllocatedStandardCurrency] )
```
```dax
Units sold = SUM ( FactSales[Quantity] )
```
```dax
Share of sales % = DIVIDE ( [Sales excl VAT], CALCULATE ( [Sales excl VAT], ALLSELECTED ( DimEmployee ) ) )
```
```dax
Rank in zone =
IF (
    ISINSCOPE ( DimCustomer[CustomerName] ) && NOT ISBLANK ( [Sales incl VAT] ),
    RANKX (
        FILTER ( ALLSELECTED ( DimCustomer[CustomerName] ), NOT ISBLANK ( [Sales incl VAT] ) ),
        [Sales incl VAT], , DESC, DENSE
    )
)
```
```dax
Sales YTD = IF ( NOT ISBLANK ( [Sales incl VAT] ), TOTALYTD ( [Sales incl VAT], DimDate[FullDate] ) )
```
```dax
Sales previous month = IF ( NOT ISBLANK ( [Sales incl VAT] ), CALCULATE ( [Sales incl VAT], DATEADD ( DimDate[FullDate], -1, MONTH ) ) )
```
```dax
MoM growth % = IF ( NOT ISBLANK ( [Sales incl VAT] ), DIVIDE ( [Sales incl VAT] - [Sales previous month], [Sales previous month] ) )
```

After creating `Share of sales %` and `MoM growth %`: click the measure in the Data pane → at the top
**Measure tools** → **Format** → **Percentage**.

Press **Ctrl+S**.

---

## How every analysis page is built

- **New page:** click the **+** at the bottom, next to the page tabs. Double-click the new tab and name it
  (e.g. `A1 Sales H1 2025`).
- **Matrix:** in **Visualizations**, click the **Matrix** icon (the grid with a bold first row and column).
  Drag the corners to make it big.
- **Rows / Columns / Values:** drag the field from the **Data** pane into the box of the same name under
  Visualizations.
- **Page filter:** drag a field into **Filters → Filters on this page**. Click it to open it, choose
  **Basic filtering**, tick the value(s).
- **Drill-down:** on the matrix, the icons at the top right: the **double down arrow** expands all to the next level,
  the **up arrow** goes back up (roll-up).
- **DAX query for the report:** click the **DAX query view** icon on the left (the last icon), paste the query,
  click **Run**, take a screenshot of the query and the result. Go back with the **Report view** icon.

---

## Required analyses

### A1 – Sales incl. VAT, first half of 2025, by geographical area and product category

1. New page `A1`.
2. Matrix: **Rows** `DimCustomer[Zone]`, **Columns** `DimProduct[CategoryName]`, **Values** `Sales incl VAT`.
3. Page filters: `DimDate[Year]` = **2025**, `DimDate[Semester]` = **1**.

✅ **Check:** grand total **48,358.43**. Example: Centro × Ar = **7,826.49**, Norte × Cordas = **8,209.02**.

```dax
EVALUATE
SUMMARIZECOLUMNS (
    DimCustomer[Zone], DimProduct[CategoryName],
    FILTER ( ALL ( DimDate[Year], DimDate[Semester] ), DimDate[Year] = 2025 && DimDate[Semester] = 1 ),
    "Sales incl VAT", [Sales incl VAT]
)
ORDER BY DimCustomer[Zone], DimProduct[CategoryName]
```

### A2 – Shipping costs, February 2025, by customer city and product family

1. New page `A2`.
2. Matrix: **Rows** `DimProduct[FamilyName]`, **Columns** `DimCustomer[City]`, **Values** `Shipping` (families as rows because their names are long).
3. Page filters: `DimDate[Year]` = **2025**, `DimDate[Month]` = **2**.

✅ **Check:** grand total **304.25**. Example: Santarém × cordas family = **38.25**.

```dax
EVALUATE
SUMMARIZECOLUMNS (
    DimCustomer[City], DimProduct[FamilyName],
    FILTER ( ALL ( DimDate[Year], DimDate[Month] ), DimDate[Year] = 2025 && DimDate[Month] = 2 ),
    "Shipping", [Shipping]
)
ORDER BY DimCustomer[City], DimProduct[FamilyName]
```

### A3 – Quantities sold, first quarter of 2025, by supplier and employee

1. New page `A3`.
2. Matrix: **Rows** `DimSupplier[SupplierName]`, **Columns** `DimEmployee[EmployeeName]`, **Values** `Units sold`.
3. Page filters: `DimDate[Year]` = **2025**, `DimDate[Quarter]` = **1**.

✅ **Check:** grand total **263**. Example: Bruno Silva Matos × Jorge Junqueira = **52**.

```dax
EVALUATE
SUMMARIZECOLUMNS (
    DimSupplier[SupplierName], DimEmployee[EmployeeName],
    FILTER ( ALL ( DimDate[Year], DimDate[Quarter] ), DimDate[Year] = 2025 && DimDate[Quarter] = 1 ),
    "Units sold", [Units sold]
)
ORDER BY DimSupplier[SupplierName], DimEmployee[EmployeeName]
```

### A4 – Sales excl. VAT and VAT, 2025, by customer and employee

1. New page `A4`.
2. Matrix: **Rows** `DimCustomer[CustomerName]`, **Columns** `DimEmployee[EmployeeName]`,
   **Values** `Sales excl VAT` and `VAT`.
3. Page filter: `DimDate[Year]` = **2025**.

✅ **Check:** grand totals **39,315.80** (sales excl. VAT) and **9,042.63** (VAT). 23 customers (after de-duplication).

```dax
EVALUATE
SUMMARIZECOLUMNS (
    DimCustomer[CustomerName], DimEmployee[EmployeeName],
    FILTER ( ALL ( DimDate[Year] ), DimDate[Year] = 2025 ),
    "Sales excl VAT", [Sales excl VAT],
    "VAT", [VAT]
)
ORDER BY DimCustomer[CustomerName], DimEmployee[EmployeeName]
```

### A9 – Sales excl. VAT and shipping per customer (roll-up to zone), by month (roll-up to quarter), 2025, categories Ar / Cordas / Membranas

1. New page `A9`.
2. Matrix: **Rows** the hierarchy `Zone-Customer`, **Columns** the hierarchy `Quarter-Month`,
   **Values** `Sales excl VAT` and `Shipping`.
3. Page filters: `DimDate[Year]` = **2025**; `DimProduct[CategoryName]` = **Ar**, **Cordas**, **Membranas**.
4. Show both levels: click the **double down arrow** once on the rows (Zone → customers), then in the matrix
   options at the top right choose **Columns** in "Drill on" and click the double down arrow again (Quarter → months).

✅ **Check:** total sales **33,967.00**, shipping **849.10**.
Zones: Centro 14,734 / Espanha 2,623 / Norte 12,152 / Sul 4,458. Quarters: Q1 25,538 / Q2 8,429.

```dax
EVALUATE
SUMMARIZECOLUMNS (
    DimCustomer[Zone], DimCustomer[CustomerName], DimDate[Quarter], DimDate[MonthName],
    FILTER ( ALL ( DimDate[Year] ), DimDate[Year] = 2025 ),
    TREATAS ( { "Ar", "Cordas", "Membranas" }, DimProduct[CategoryName] ),
    "Sales excl VAT", [Sales excl VAT],
    "Shipping", [Shipping]
)
ORDER BY DimCustomer[Zone], DimCustomer[CustomerName], DimDate[Quarter]
```

---

## Own analyses (easy → hard, all on hierarchies)

### O1 (easy) – Sales excl. VAT over time, drill-down Year → Quarter → Month

1. New page `O1`. Visual: **Clustered column chart**.
2. **X-axis** the hierarchy `Calendar`, **Y-axis** `Sales excl VAT`.
3. Page filter `DimDate[Year]` = **2025**.
4. Click the **double down arrow** at the top of the chart twice (Year → Semester → Quarter → Month).

✅ **Check:** Jan 9,980.80 / Feb 12,175.00 / Mar 5,565.00 / Apr 9,420.00 / May 2,175.00 (total 39,315.80).

```dax
EVALUATE
SUMMARIZECOLUMNS (
    DimDate[Year], DimDate[Quarter], DimDate[Month], DimDate[MonthName],
    FILTER ( ALL ( DimDate[Year] ), DimDate[Year] = 2025 ),
    "Sales excl VAT", [Sales excl VAT]
)
ORDER BY DimDate[Month]
```

### O2 (easy–medium) – Quantity and sales by product, drill-down Category → Family → Product

1. New page `O2`. Visual: **Matrix**.
2. **Rows** the hierarchy `Product`, **Values** `Units sold` and `Sales excl VAT`.
3. Sort by sales: click the header **Sales excl VAT** (descending).
4. Expand **Cordas** with the **+** next to it to show its families, then a family to show its products.

✅ **Check:** Cordas 51 units / 17,202.00 (the best category), Ar 11,541.00, Membranas 5,224.00.
Pilhas sells the most units (112) but only 116.00 – many cheap items.

```dax
EVALUATE
SUMMARIZECOLUMNS (
    ROLLUPADDISSUBTOTAL ( DimProduct[CategoryName], "IsCategoryTotal" ),
    "Units sold", [Units sold],
    "Sales excl VAT", [Sales excl VAT]
)
ORDER BY [Sales excl VAT] DESC
```

### O3 (medium) – Share of sales by organisation, Department → Role → Employee

1. New page `O3`. Visual: **Matrix**.
2. **Rows** the hierarchy `Organisation`, **Values** `Sales excl VAT` and `Share of sales %`.
3. Click the **double down arrow** twice to show all employees.

✅ **Check:** Elvira Cristina P. Andrade 10,374.00 = **26.4 %** (the top seller, an *Administrativo*),
the directors (Direcção) together 35.3 %, total 100 %.

```dax
EVALUATE
SUMMARIZECOLUMNS (
    DimEmployee[Department], DimEmployee[Role], DimEmployee[EmployeeName],
    "Sales excl VAT", [Sales excl VAT],
    "Share of sales %", [Share of sales %]
)
ORDER BY DimEmployee[Department], DimEmployee[Role]
```

### O4 (medium–hard) – Best customers inside each zone, Zone → City → Customer with ranking

1. New page `O4`. Visual: **Matrix**.
2. **Rows** the hierarchy `Customer geography`, **Values** `Sales incl VAT` and `Rank in zone`.
3. Remove the City level for the ranking view: in **Rows**, click the **x** next to **City**
   (the ranking is then per zone). Expand all with the **double down arrow**.

✅ **Check:** number 1 per zone: Centro – Rancho Folclórico da Beira Baixa 5,817.90; Espanha – La Cartuja Musical
3,745.35; Norte – Coro N. Senhora Assunção **9,491.91** (customers 5 and 26 together, thanks to de-duplication);
Sul – Hora a Hora, lda 2,551.02.

```dax
EVALUATE
VAR t =
    SUMMARIZECOLUMNS ( DimCustomer[Zone], DimCustomer[CustomerName], "Sales", [Sales incl VAT] )
RETURN
    ADDCOLUMNS (
        t,
        "Rank in zone",
            VAR z = DimCustomer[Zone]
            VAR s = [Sales]
            RETURN COUNTROWS ( FILTER ( t, DimCustomer[Zone] = z && [Sales] > s ) ) + 1
    )
ORDER BY DimCustomer[Zone], [Rank in zone]
```

### O5 (hard) – Running total and month-over-month growth (time intelligence)

1. New page `O5`. Visual: **Line and clustered column chart**.
2. **X-axis** `DimDate[MonthName]`, **Column y-axis** `Sales incl VAT`, **Line y-axis** `Sales YTD`.
3. Add a **Table** visual next to it with `DimDate[MonthName]`, `Sales incl VAT`, `Sales previous month`,
   `MoM growth %`.
4. Page filter `DimDate[Year]` = **2025**.

✅ **Check:** YTD Jan 12,276.38 → May **48,358.43**; growth Feb +22.0 %, Mar −54.3 %, Apr +69.3 %, May −76.9 %
(May has only one day of sales, 1 May).

```dax
EVALUATE
SUMMARIZECOLUMNS (
    DimDate[Month], DimDate[MonthName],
    FILTER ( ALL ( DimDate[Year] ), DimDate[Year] = 2025 ),
    "Sales incl VAT", [Sales incl VAT],
    "Sales YTD", [Sales YTD],
    "MoM growth %", [MoM growth %]
)
ORDER BY DimDate[Month]
```

---

## Screenshots to save (in `Documentation\screenshots\part2\`)

| File | What |
|---|---|
| `a11_model.png` | Model view with all relationships |
| `a11_a1.png` … `a11_a9.png` | each required analysis page (`a11_a1`, `a11_a2`, `a11_a3`, `a11_a4`, `a11_a9`) |
| `a11_o1.png` … `a11_o5.png` | each own analysis page |
| `a11_dax_a1.png` … | optional: the DAX query view with query + result |
