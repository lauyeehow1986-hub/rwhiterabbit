# Benchmark Report: `rwhiterabbit` vs. Original OHDSI WhiteRabbit (Java v1.0.0)

**Date:** 2026-11-24  
**Host Platform:** Windows 11 x64 (`x86_64-w64-mingw32`), Adoptium OpenJDK `25.0.4.7-hotspot`, R `4.5.2`, `duckdb`, `writexl`, `readxl`, `jsonlite`

---

## 1. Benchmark Setup & Open-Source Dataset

- **Reference Baseline:** Official [OHDSI WhiteRabbit v1.0.0](https://github.com/OHDSI/WhiteRabbit/releases) (`WhiteRabbit_v1.0.0.zip`, `103.56 MB`), executed headless via `org.ohdsi.whiterabbit.WhiteRabbitMain -ini WhiteRabbit.ini` (`ROWS_PER_TABLE = -1`, `MIN_CELL_COUNT = 5`, `MAX_DISTINCT_VALUES = 1000`, `CALCULATE_NUMERIC_STATS = yes`, `NUMERIC_STATS_SAMPLER_SIZE = 10000`).
- **Candidate:** `rwhiterabbit` v0.1.0 ([DESCRIPTION](../DESCRIPTION)), executed via [run_benchmark.R](run_benchmark.R) and [run_coldstart.R](run_coldstart.R) with matching settings (`min_cell_count = 5L`, `max_distinct_values = 1000L`, `sample_rows = NULL`, `pii_profile = wr_pii_profile("global")`).
- **Dataset:** Open-source **Synthea EHR CSV Sample** (`synthea_sample_data_csv_apr2020.zip` — **16 CSV tables**, **471,836 data rows**, **168 columns**, ~68 MB uncompressed):

| Table | File Size (MB) | Data Rows (`rwhiterabbit`) | Java Reported `N rows` (Field Overview) | Columns |
| :--- | ---: | ---: | ---: | ---: |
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
| `payers.csv` | < 0.01 | 10 | 11 | 21 |
| `supplies.csv` | 0.00 | 0 | 1 | 6 |
| **Total (16 tables)** | **~68 MB** | **471,836** | — | **168** |

---

## 2. Speed & Memory Comparison

Baseline profiling revealed that querying unmaterialized DuckDB `TEMP VIEW`s column-by-column caused ~500 redundant CSV parses (`26.91 s`). Upgrading `rwhiterabbit` ([R/engine_duckdb.R](../R/engine_duckdb.R)) to materialize each CSV once into a columnar DuckDB `TEMP TABLE`, batch 25 columns per summary SQL pass, use deterministic reservoir-sampled regex probes (`2,000` rows on tables `> 2,000` rows), skip impossible `GROUP BY`s via the pigeonhole bound, and scale threads outside CRAN checks delivered a **10.1x speedup** — outperforming Java WhiteRabbit v1.0.0 on both **speed** and **memory**:

| Engine / Run | Scope | Wall-Clock Time (s) | Speedup vs Java | Peak OS Working Set (MB) | Memory vs Java |
| :--- | :--- | ---: | ---: | ---: | ---: |
| **Java WhiteRabbit v1.0.0** | Full CLI (`16` CSVs -> `ScanReport.xlsx`) | `3.441 s` | `1.00x` | `624.89 MB` | `1.00x` |
| **`rwhiterabbit` (Baseline)** | In-process scan + `ScanReport.xlsx` | `26.91 s` | `0.13x` | `246.30 MB` *(2 scans + exports)* | `2.54x` less |
| **`rwhiterabbit` (Upgraded, Cold-Start CLI)** | **Full process spawn + `library()` + scan + `ScanReport.xlsx`** | **`2.984 s`** *(2.540 s in R)* | **`1.15x` faster** | **`292.88 MB`** | **`2.13x` less (-53.1%)** |
| **`rwhiterabbit` (Upgraded, In-Process)** | Scan (`2.62 s`) + `ScanReport.xlsx` (`0.05 s`) | **`2.67 s`** | **`1.29x` faster** | `134.30 MB` R heap | — |
| **`rwhiterabbit` (Upgraded, Full Bundle)** | Scan + `ScanReport.xlsx` + `codebook.json` + `report.html` | **`3.73 s`** | — | `318.84 MB` *(2 scans + 4 exports)* | `1.96x` less |

---

## 3. Schema, Statistical & Frequency Concordance (plus Java Bugs Avoided)

Audited via [compare_reports.R](compare_reports.R):

| Audit Metric | Java WhiteRabbit v1.0.0 | `rwhiterabbit` (Upgraded) | Concordance / Finding |
| :--- | :--- | :--- | :--- |
| **Tables / Columns Discovered** | `16` tables, `168` fields | `16` tables, `168` fields | **100% exact match** (`0` missing/extra) |
| **Null / Empty Completeness (`Fraction empty`)** | Reported on `168` fields | Reported on `168` fields | **`0` fields** with `\|diff\| > 0.001` |
| **Distinct Non-Empty Counts (`N unique values`)** | Counted `""` as `+1` unique value on `30` nullable cols (`devices.STOP = 1` vs `0` rows) | Counts distinct non-empty values only | **`0` unexplained diffs** (`30` cols differ by exact `-1`) |
| **Row Counts (`Table Overview` / `Field Overview`)** | Wrote `-1` in `Table Overview`; counted CSV header as row `+1` (`supplies.csv = 1`) | Exact data row counts (`0` on `supplies.csv`, `1,171` on `patients.csv`) | **`rwhiterabbit` avoids Java off-by-one bug** |
| **Coded Value Frequencies** | `conditions.CODE` (114), `observations.CODE` (120), `medications.CODE` (105), `encounters.ENCOUNTERCLASS` (6), `procedures.CODE` (124) | Identical counts on all 5 coded columns | **`0` frequency mismatches** across all `469` code rows |
| **Leading-Zero Code Preservation** | Stripped leading zeros (`immunizations.CODE = 3.0`, `payers.ZIP = 6002.0`) | Preserved `"03"` and `"01013"` as `VARCHAR` | **`rwhiterabbit` preserves exact source codes** |
| **Numeric Statistics (`Mean`, `Min`, `Max`, Quartiles)** | Sampled (`10,000` rows; e.g. `procedures.BASE_COST` median `2397.67`) | **Exact full-table SQL quantiles** across all `34,981` rows (`2337.58`) | Exact population statistics, no sampling error |

---

## 4. Privacy & PII Leakage Audit

On Synthea's `patients.csv` (`25` columns) and across all `16` tables:

| Metric | Java WhiteRabbit v1.0.0 | `rwhiterabbit` (Upgraded, `"global"` preset) |
| :--- | :--- | :--- |
| **`patients.csv` columns with raw values exposed** | **`25 / 25` (100% leaked)** — raw SSNs, Passports, Drivers, Names, Addresses, Birthdates, ZIPs, GPS coords | **`0` PII columns leaked** (`14 / 25` identifying columns redacted; `11` safe demographic/cost fields retained) |
| **Total PII / ID fields redacted across 16 tables** | **`0 / 168`** (zero PII protection) | **`64 / 168`** automatically flagged & redacted |
| **k-Anonymity (`min_cell_count >= 5`)** | Drops `< 5` cells, no complementary tail check | Enforces `min_cell_count` + suppresses `<other/suppressed>` tail if `residual < min_cell_count` |
| **PII rows written to safe `ScanReport.xlsx` (`patients`)** | Raw frequency lists for all `25` fields | **`0` PII rows leaked** |

Redacted `patients.csv` columns in `rwhiterabbit`: `Id` (`UUID_GUID` + high-cardinality), `BIRTHDATE`, `DEATHDATE`, `SSN` (`NATIONAL_ID` + `US_SSN`), `DRIVERS`, `PASSPORT`, `FIRST`, `LAST`, `MAIDEN`, `BIRTHPLACE`, `ADDRESS`, `ZIP`, `LAT`, `LON`.

---

## 5. Interoperability & Feature Matrix

- **Bidirectional Rabbit-in-a-Hat / WhiteRabbit Excel Interoperability**:
  - `wr_read_scan_report_xlsx()` ([R/export_xlsx.R](../R/export_xlsx.R)) cleanly imported Java WhiteRabbit's `ScanReport.xlsx` (`16` tables, `168` fields, `20,952` value rows) by filtering Java's blank table-separator rows and handling `N Fields`, `N unique values`, `Average`, `Standard Deviation`, `25%`, `75%`, and `-1` row flags.
  - `wr_generate_fake_data()` ([R/fake_data.R](../R/fake_data.R)) successfully synthesized all `16` relational tables (`patients.csv`: `20` rows x `25` cols) directly from Java's imported workbook. *(64-bit integer SNOMED codes tagged `"INT"` by Java remain numeric without `NA` coercion warnings.)*

| Capability | Java WhiteRabbit v1.0.0 | `rwhiterabbit` v0.1.0 |
| :--- | :---: | :---: |
| CSV / TSV / Delimited Text Scanning | Yes | Yes (DuckDB vectorized C++) |
| Parquet & NDJSON Scanning | No | **Yes** |
| Live `DBI` Database SQL Pushdown (`DuckDB`, `SQLite`, `Postgres`, etc.) | JDBC only | **Yes** (native `DBI`) |
| Exact Full-Table Numeric Quantiles (`Min`, `Q25`, `Median`, `Q75`, `Max`, `SD`) | Sampled (10k) | **Yes** (exact full scan) |
| Automatic International PII & Hospital ID Redaction | No | **Yes** (`global`, `hipaa`, `sg`, `uk`, `eu`, `au`, `ca`) |
| Complementary k-Anonymity Disclosure Guard | No | **Yes** |
| Rabbit-in-a-Hat `ScanReport.xlsx` Write & Read | Yes | **Yes** (zero-Java `writexl`/`readxl`) |
| Frictionless `JSON` Codebook + `wr_extract_terms()` (`rusagi` / `SSSOM`) | No | **Yes** |
| Self-Contained Air-Gapped `HTML` Profile Report | No | **Yes** |
| Relational `FakeDataGenerator` (PK/FK Integrity + CSV/Parquet) | Yes | **Yes** |
| CRAN Automated Verification | N/A | **`testthat` PASS**; `R CMD check --as-cran` **0 ERRORs, 0 WARNINGs** |
