# Part 2 screenshots (Person A)

Save each screenshot here with exactly this file name. `Documentation/Part2_Report_PersonA.md` already links to them.

| File | Figure | What to capture |
|---|---|---|
| `a6_project_params.png` | 1 | Visual Studio: `Project.params` open, all 6 parameters visible |
| `a6_solution_explorer.png` | 2 | Solution Explorer: Connection Managers (4) and SSIS Packages (5) expanded |
| `a6_master_package.png` | 3 | `Data Mart ETL Package` after F5, everything green |
| `a6_foreach_settings.png` | 4 | Double-click `Foreach SA Create Table Script` → Collection page (Foreach File Enumerator, `*.sql`, Directory expression) |
| `a6_databases.png` | 5 | SSMS Object Explorer: Tables of `MoreRhythm_StagingArea` (15) and `MoreRhythm_DataMart` (8) |
| `a7_control_flow.png` | 6 | `Load Staging Area` Control Flow after a run, all 11 tasks green |
| `a7_dataflow_invoice_lines.png` | 7 | Data Flow tab → `Extract Invoice Lines` during/after the 1st run, "93 rows" on the arrows |
| `a7_source_parameters.png` | 8 | `Extract Invoice Lines` → OLE DB Source → Parameters… (Parameter0, Parameter1) |
| `a7_run1_counts.png` | 10 | SSMS: row count query after the 1st run (26, 65, 14, 6, 37, 93) |
| `a7_run2_counts.png` | 11 | SSMS: same query after the 2nd run (all 0) |
| `a7_watermarks_runlog.png` | 12 | SSMS: `SELECT * FROM etl_LoadControl` and `SELECT * FROM etl_RunLog ORDER BY RunID DESC` |
| `a7_onerror_handler.png` | 9 | Event Handlers tab: Executable `Load Staging Area`, Event handler `OnError`, task `Mark Run Failed` |
| `a8_control_flow.png` | 13 | `Load Staging Area` Control Flow after a run, all 12 tasks green (with `Cleanse Staging`) |
| `a8_dataflow_products.png` | 14 | Data Flow tab → `Extract Products` during/after the 1st run: 67 rows in, `Valid` 65, `Rejected` 2 |
| `a8_conditional_split.png` | 15 | `Extract Products` → double-click `Check DQP`: output `Rejected`, condition `!ISNULL(DQP)`, default output `Valid` |
| `a8_verify_results.png` | 16 | SSMS: whole result of `SQL Scripts/Tests/A8_Verify.sql` after the 1st run (saved) |
| `a8_verify_run2.png` | 17 | SSMS: `A8_Verify.sql` after the 2nd run: run log 0 / 243, DQP still 2 rows (saved) |
| `a9_control_flow.png` | 18 | `Load Staging Area` Control Flow after a run, all 15 tasks green (zoom out so all fit) |
| `a9_dataflow_fuzzy.png` | 19 | Data Flow tab → `Fuzzy Group Customers` after a run: 22 rows on both arrows |
| `a9_fuzzy_columns.png` | 20 | `Fuzzy Group Customers` → double-click `Fuzzy Grouping` → Columns tab (CustomerNameNorm Fuzzy 0.80, ZipCode Exact) |
| `a9_verify_results.png` | 21 | SSMS: whole result of `SQL Scripts/Tests/A9_Verify.sql` (F5) |
| `a10_control_flow.png` | 22 | `Load Staging Area` Control Flow after a run, all 17 tasks green (zoom out so all fit) |
| `a10_dataflow_rates.png` | 23 | Data Flow tab → `Load Currency Rates` after a run: 1,506 rows on the arrow |
| `a10_flatfile_expression.png` | 24 | Connection Managers → `FF_CurrencyRates` → Properties → Expressions: ConnectionString = `@[$Project::PackagePath] + "Files\\CurrencyRates.csv"` |
| `a10_verify_results.png` | 25 | SSMS: whole result of `SQL Scripts/Tests/A10_Verify.sql` (F5) after a full load |

| `a11_model.png` | 26 | Power BI Model view: FactSales with the relationships to the 6 dimensions |
| `a11_a1.png` | 27 | Power BI page A1 (matrix zone × category) |
| `a11_a1_filters.png` | 28 | Page A1 with the Filters pane open (Semester = 1, Year = 2025) |
| `a11_a2.png` | 29 | Power BI page A2 |
| `a11_a3.png` | 30 | Power BI page A3 |
| `a11_a4.png` | 31 | Power BI page A4 |
| `a11_a9.png` | 32 | Power BI page A9, rows and columns expanded |
| `a11_o1.png` | 33 | Power BI page O1, drilled down to months |
| `a11_o2.png` | 34 | Power BI page O2, Cordas expanded |
| `a11_o3.png` | 35 | Power BI page O3, all levels expanded |
| `a11_o4.png` | 36 | Power BI page O4, all levels expanded |
| `a11_o5.png` | 37 | Power BI page O5 |
