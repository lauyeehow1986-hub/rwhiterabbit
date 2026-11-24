# Benchmark vs. OHDSI WhiteRabbit (Java v1.0.0)

## Overview

`rwhiterabbit` was benchmarked head-to-head against the official Java
**OHDSI WhiteRabbit v1.0.0** release (`WhiteRabbit_v1.0.0.zip`,
`103.56 MB`) on the open-source **Synthea EHR CSV Sample** (`16` tables,
**`471,836` rows**, `168` columns, ~`68 MB` uncompressed) with matching
scan parameters:

- `min_cell_count = 5`
- `max_distinct_values = 1000`
- Full-table scan (`ROWS_PER_TABLE = -1` / `sample_rows = NULL`)
- Numeric statistics enabled (`CALCULATE_NUMERIC_STATS = yes`)
- Host platform: Windows 11 x64 (`x86_64-w64-mingw32`), Adoptium OpenJDK
  `25.0.4.7-hotspot`, R `4.5.2`, `duckdb`, `writexl`, `readxl`,
  `jsonlite`.

------------------------------------------------------------------------

## 1. Speed Comparison

Profiling the initial prototype showed that querying unmaterialized
DuckDB `TEMP VIEW`s column-by-column re-parsed CSV files roughly 500
times (`26.91 s`). Upgrading `R/engine_duckdb.R` to use **1-pass
columnar `TEMP TABLE` materialization**, **25-column batched summary
SQL**, **deterministic reservoir sampling (`2,000` rows)** for regex PII
checks on large tables, and **pigeonhole `GROUP BY` short-circuiting**
delivered a **10.1x speedup**, beating Java WhiteRabbit v1.0.0 even when
measuring a cold-start `Rscript` process launch and
[`library(rwhiterabbit)`](https://github.com/lauyeehow1986-hub/rwhiterabbit)
load.

![Bar chart comparing wall-clock execution time in seconds across Java
WhiteRabbit v1.0.0 (3.441 s), rwhiterabbit Baseline (26.91 s),
rwhiterabbit Cold-Start CLI (2.984 s), and rwhiterabbit In-Process (2.67
s).](benchmark_files/figure-html/fig-speed-1.png)

| Engine / Run | Scope | Wall-Clock Time (s) | Speedup vs. Java | Peak OS Working Set (MB) | Memory vs. Java |
|:---|:---|---:|---:|---:|---:|
| **Java WhiteRabbit v1.0.0** | Full CLI (`16` CSVs -\> `ScanReport.xlsx`) | `3.441 s` | `1.00x` | `624.89 MB` | `1.00x` |
| **`rwhiterabbit` (Baseline)** | In-process scan + `ScanReport.xlsx` | `26.91 s` | `0.13x` | `246.30 MB` *(2 scans + exports)* | `2.54x` less |
| **`rwhiterabbit` (Upgraded, Cold-Start CLI)** | **Full process spawn + [`library()`](https://rdrr.io/r/base/library.html) + scan + `ScanReport.xlsx`** | **`2.984 s`** *(2.540 s in R)* | **`1.15x` faster** | **`292.88 MB`** | **`2.13x` less (-53.1%)** |
| **`rwhiterabbit` (Upgraded, In-Process)** | Scan (`2.62 s`) + `ScanReport.xlsx` (`0.05 s`) | **`2.67 s`** | **`1.29x` faster** | `134.30 MB` R heap | — |
| **`rwhiterabbit` (Upgraded, Full Bundle)** | Scan + `ScanReport.xlsx` + `codebook.json` + `report.html` | **`3.73 s`** | — | `318.84 MB` *(2 scans + 4 exports)* | `1.96x` less |

------------------------------------------------------------------------

## 2. Memory Footprint Comparison

Java WhiteRabbit v1.0.0 peaked at `624.89 MB` OS working set, whereas
`rwhiterabbit` completed the full cold-start CLI scan and
`ScanReport.xlsx` export in **`292.88 MB`** (**53.1% less RAM**, or
**2.13x lower** memory usage).

![Bar chart comparing Peak OS Working Set in MB between Java WhiteRabbit
v1.0.0 (624.89 MB) and rwhiterabbit Cold-Start CLI (292.88 MB, 53.1%
less RAM).](benchmark_files/figure-html/fig-memory-1.png)

------------------------------------------------------------------------

## 3. Privacy & PII Leakage Audit

The single largest functional difference occurs on real patient tables.
Java WhiteRabbit v1.0.0 exported unredacted value frequency lists for
**all `25/25` columns** in Synthea’s `patients.csv`, including SSNs,
passport numbers, driver’s license numbers, full names, home addresses,
birthdates, ZIP codes, and latitude/longitude coordinates. By contrast,
`rwhiterabbit` (`"global"` preset) automatically detected and redacted
**`14/25` identifying columns** in `patients.csv` (`64/168` fields
across all `16` tables) with **`0` PII rows leaked** into
`ScanReport.xlsx`, `codebook.json`, or `report.html`.

![Two-panel bar chart showing PII exposure on patients.csv (Java leaks
25 of 25 columns vs rwhiterabbit 0 PII columns leaked) and total PII/ID
fields automatically redacted across 16 tables (Java 0 of 168 vs
rwhiterabbit 64 of 168).](benchmark_files/figure-html/fig-privacy-1.png)

Redacted `patients.csv` columns in `rwhiterabbit`: `Id` (`UUID_GUID` +
high-cardinality), `BIRTHDATE`, `DEATHDATE`, `SSN` (`NATIONAL_ID` +
`US_SSN`), `DRIVERS`, `PASSPORT`, `FIRST`, `LAST`, `MAIDEN`,
`BIRTHPLACE`, `ADDRESS`, `ZIP`, `LAT`, `LON`. Meanwhile, `11`
non-identifying demographic and summary cost fields remained profiled
under k-anonymity cell suppression (`min_cell_count = 5`).

| Metric | Java WhiteRabbit v1.0.0 | `rwhiterabbit` (`"global"` preset) |
|:---|:---|:---|
| **`patients.csv` columns with raw values exposed** | **`25 / 25` (100% leaked)** | **`0` PII columns leaked** (`14/25` redacted; `11` safe fields kept) |
| **Total PII / ID fields redacted across 16 tables** | **`0 / 168`** | **`64 / 168`** automatically flagged & redacted |
| **k-Anonymity (`min_cell_count >= 5`)** | Drops `< 5` cells, no complementary tail guard | Suppresses `< 5` cells + masks `<other/suppressed>` tail if residual `< 5` |
| **PII rows written to safe `ScanReport.xlsx` (`patients`)** | Raw frequency lists for all `25` fields | **`0` PII rows leaked** |

------------------------------------------------------------------------

## 4. Synthea Dataset & Concordance Audit

### Dataset Composition (`16` CSV Tables, `471,836` Rows)

| Table | File Size (MB) | Data Rows (`rwhiterabbit`) | Java Reported `N rows` (`Field Overview`) | Columns |
|:---|---:|---:|---:|---:|
| `observations.csv` | 41.10 | 299,697 | 299,698 | 8 |
| `encounters.csv` | 15.71 | 53,346 | 53,347 | 15 |
| `medications.csv` | 10.38 | 42,989 | 42,990 | 13 |
| `procedures.csv` | 5.43 | 34,981 | 34,982 | 8 |
| `immunizations.csv` | 2.12 | 15,478 | 15,479 | 6 |
| `conditions.csv` | 1.01 | 8,376 | 8,377 | 6 |
| `providers.csv` | 1.00 | 5,855 | 5,856 | 12 |
| `careplans.csv` | 0.64 | 3,483 | 3,484 | 9 |
| `payer_transitions.csv` | 0.33 | 3,801 | 3,802 | 5 |
| `patients.csv` | 0.32 | 1,171 | 1,172 | 25 |
| `organizations.csv` | 0.16 | 1,119 | 1,120 | 11 |
| `imaging_studies.csv` | 0.20 | 855 | 856 | 10 |
| `allergies.csv` | 0.07 | 597 | 598 | 6 |
| `devices.csv` | 0.02 | 78 | 79 | 7 |
| `payers.csv` | \< 0.01 | 10 | 11 | 21 |
| `supplies.csv` | 0.00 | 0 | 1 | 6 |
| **Total (16 tables)** | **~68 MB** | **471,836** | — | **168** |

### Schema, Statistical & Frequency Concordance (Plus Java Bugs Avoided)

| Audit Metric | Java WhiteRabbit v1.0.0 | `rwhiterabbit` v0.1.0 | Concordance / Finding |
|:---|:---|:---|:---|
| **Tables / Columns Discovered** | `16` tables, `168` fields | `16` tables, `168` fields | **100% exact match** (`0` missing/extra) |
| **Null / Empty Completeness (`Fraction empty`)** | Reported on `168` fields | Reported on `168` fields | **`0` fields** with `\|diff\| > 0.001` |
| **Distinct Non-Empty Counts (`N unique values`)** | Counted `""` as `+1` distinct value on `30` nullable cols (`devices.STOP = 1` vs. `0` rows) | Counts distinct non-empty values only | **`0` unexplained diffs** (`30` cols differ by exact `-1`) |
| **Row Counts (`Table Overview` / `Field Overview`)** | Wrote `-1` in `Table Overview`; counted CSV header as row `+1` (`supplies.csv = 1`) | Exact data row counts (`0` on `supplies.csv`, `1,171` on `patients.csv`) | **Avoids Java off-by-one bug** |
| **Coded Value Frequencies** | `conditions.CODE` (114), `observations.CODE` (120), `medications.CODE` (105), `encounters.ENCOUNTERCLASS` (6), `procedures.CODE` (124) | Identical counts on all 5 coded columns | **`0` frequency mismatches** across all `469` code rows |
| **Leading-Zero Code Preservation** | Stripped leading zeros (`immunizations.CODE = 3.0`, `payers.ZIP = 6002.0`) | Preserved `"03"` and `"01013"` as `VARCHAR` | **Preserves exact source codes** |
| **Numeric Statistics (`Mean`, `Min`, `Max`, Quartiles)** | Sampled (`10,000` rows; e.g., `procedures.BASE_COST` median `2397.67`) | **Exact full-table SQL quantiles** across all `34,981` rows (`2337.58`) | Exact population statistics, no sampling error |

------------------------------------------------------------------------

## 5. Interoperability & Feature Matrix

- **Bidirectional Rabbit-in-a-Hat / WhiteRabbit Excel
  Interoperability:**
  [`wr_read_scan_report_xlsx()`](https://lauyeehow1986-hub.github.io/rwhiterabbit/reference/wr_read_scan_report_xlsx.md)
  cleanly imported Java WhiteRabbit’s `ScanReport.xlsx` (`16` tables,
  `168` fields, `20,952` value rows) by filtering Java’s blank separator
  rows and mapping header aliases (`N Fields`, `Average`,
  `Standard Deviation`, `25%`, `75%`, `-1` rows).
- **Synthetic Data Interoperability:**
  [`wr_generate_fake_data()`](https://lauyeehow1986-hub.github.io/rwhiterabbit/reference/wr_generate_fake_data.md)
  synthesized all `16` relational tables directly from Java’s imported
  workbook, including 64-bit integer SNOMED codes tagged `"INT"` without
  32-bit overflow warnings.

| Capability | Java WhiteRabbit v1.0.0 | `rwhiterabbit` v0.1.0 |
|:---|:--:|:--:|
| CSV / TSV / Delimited Text Scanning | Yes | Yes (DuckDB vectorized C++) |
| Parquet & NDJSON Scanning | No | **Yes** |
| Live `DBI` Database SQL Pushdown (`DuckDB`, `SQLite`, `PostgreSQL`, etc.) | JDBC only | **Yes** (native `DBI`) |
| Exact Full-Table Numeric Quantiles (`Min`, `Q25`, `Median`, `Q75`, `Max`, `SD`) | Sampled (`10k`) | **Yes** (exact full scan) |
| Automatic International PII & Hospital ID Redaction | No | **Yes** (`global`, `hipaa`, `sg`, `uk`, `eu`, `au`, `ca`) |
| Complementary k-Anonymity Disclosure Guard | No | **Yes** |
| Rabbit-in-a-Hat `ScanReport.xlsx` Write & Read | Yes | **Yes** (zero-Java `writexl`/`readxl`) |
| Frictionless `JSON` Codebook + [`wr_extract_terms()`](https://lauyeehow1986-hub.github.io/rwhiterabbit/reference/wr_extract_terms.md) (`rusagi` / `SSSOM`) | No | **Yes** |
| Self-Contained Air-Gapped `HTML` Profile Report | No | **Yes** |
| Relational `FakeDataGenerator` (PK/FK Integrity + CSV/Parquet) | Yes | **Yes** |

## Reproducibility

All portable benchmark scripts, INI templates, verified JSON timing
snapshots, and the full report are available in the GitHub repository:

- <https://github.com/lauyeehow1986-hub/rwhiterabbit/tree/main/benchmarks>
