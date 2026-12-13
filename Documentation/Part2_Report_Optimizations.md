## 1. Optimizations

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
