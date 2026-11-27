# rwhiterabbit

Privacy-preserving, pure-R source data profiler replacing the ‘OHDSI’
‘WhiteRabbit’ tool for ‘OMOP’ Common Data Model (‘CDM’) extract,
transform, and load preparation.

**Documentation:** <https://lauyeehow1986-hub.github.io/rwhiterabbit/>\
**Source & Benchmark Scripts:**
<https://github.com/lauyeehow1986-hub/rwhiterabbit>

## Key Capabilities

- **Out-of-core ‘DuckDB’ and ‘DBI’ SQL pushdown**: Profiles ‘CSV’,
  ‘TSV’, ‘Parquet’, ‘NDJSON’, and live relational database tables
  without pulling raw patient records into ‘R’ memory.
- **International ‘PII’ & Identifier Guard**: Detects hospital account
  numbers, encounter/accession numbers, medical record numbers, national
  health numbers, UUIDs, high-cardinality string IDs, and free-text
  notes across global, HIPAA, Singapore, UK, EU, Australian, and
  Canadian presets
  ([`wr_pii_profile()`](https://lauyeehow1986-hub.github.io/rwhiterabbit/reference/wr_pii_profile.md)).
- **k-Anonymity Cell Suppression**: Suppresses small cells below
  `min_cell_count` (default `5L`, or `10L` in `"sg"` mode) with a
  complementary disclosure guard on residual tail rows.
- **Interoperable Exports & Synthetic Data**: Generates
  ‘WhiteRabbit’-compatible `ScanReport.xlsx`, Frictionless ‘JSON’
  codebooks, self-contained offline ‘HTML’ reports, zero-‘PII’
  terminology extracts
  ([`wr_extract_terms()`](https://lauyeehow1986-hub.github.io/rwhiterabbit/reference/wr_extract_terms.md)),
  synthetic datasets
  ([`wr_generate_fake_data()`](https://lauyeehow1986-hub.github.io/rwhiterabbit/reference/wr_generate_fake_data.md)),
  and an optional ‘Shiny’ interface
  ([`wr_launch_app()`](https://lauyeehow1986-hub.github.io/rwhiterabbit/reference/wr_launch_app.md)).

## Installation

Install the development version from GitHub:

`# install.packages("remotes")`` ``remotes``::`[`install_github`](https://remotes.r-lib.org/reference/install_github.html)`(``"lauyeehow1986-hub/rwhiterabbit"``)`` `` ``# Or using pak:`` ``# pak::pak("lauyeehow1986-hub/rwhiterabbit")`

Optional suggested packages enable ‘Excel’ workbook export/import
(`writexl`, `readxl`), ‘SQLite’ testing (`RSQLite`), interactive UI
(`shiny`), and ‘SAS’/‘SPSS’/‘Stata’ inspection (`haven`):

[`install.packages`](https://rdrr.io/r/utils/install.packages.html)`(`[`c`](https://rdrr.io/r/base/c.html)`(``"writexl"``, ``"readxl"``, ``"RSQLite"``, ``"shiny"``, ``"haven"``)``)`

## Benchmark vs. OHDSI WhiteRabbit (Java v1.0.0)

Evaluated head-to-head on the open-source **Synthea EHR CSV sample**
(`16` tables, `471,836` data rows, `168` columns, ~`68 MB` uncompressed)
with matching settings (`min_cell_count = 5`,
`max_distinct_values = 1000`):

| Metric | OHDSI WhiteRabbit (Java v1.0.0) | `rwhiterabbit` v0.1.0 | Result |
|:---|:---|:---|:---|
| **Wall-clock time (CLI -\> `ScanReport.xlsx`)** | `3.441 s` | **`2.984 s`** cold-start (`2.67 s` in-process) | **1.15x - 1.29x faster** |
| **Peak OS working set** | `624.89 MB` | **`292.88 MB`** | **2.13x less RAM (-53.1%)** |
| **Schema & coded frequencies** | `16` tables, `168` fields | **`16` tables, `168` fields** | **0 frequency mismatches** (`469` code rows), **0** empty-fraction diffs `> 0.001` |
| **Data fidelity & edge cases** | Sampled (`10k` rows), strips leading zeros (`3.0`), header off-by-one (`supplies.csv = 1`) | **Exact full-table SQL quantiles**, preserves `"03"`/`"01013"`, exact `0` rows on empty CSVs | **No sampling error or parsing bugs** |
| **Privacy & PII protection** | Exposed raw values for **`25/25`** `patients.csv` fields (`0/168` redacted) | **`0` PII columns leaked** (`64/168` PII/ID fields redacted; `14/25` in `patients.csv`) | **Full PII + complementary k-anonymity guard** |

Read the full reproducible analysis, charts, and concordance audit at
<https://lauyeehow1986-hub.github.io/rwhiterabbit/articles/benchmark.html>
(benchmark scripts at
<https://github.com/lauyeehow1986-hub/rwhiterabbit/tree/main/benchmarks>).

## Quick Start

[`library`](https://rdrr.io/r/base/library.html)`(`[`rwhiterabbit`](https://github.com/lauyeehow1986-hub/rwhiterabbit)`)`` `` ``# Scan an in-memory dataset or directory of CSV/Parquet files`` ``report`` ``<-`` `[`wr_scan_data`](https://lauyeehow1986-hub.github.io/rwhiterabbit/reference/wr_scan_data.md)`(`[`list`](https://rdrr.io/r/base/list.html)`(``patients ``=`` `[`data.frame`](https://rdrr.io/r/base/data.frame.html)`(`` `` acc_no ``=`` `[`paste0`](https://rdrr.io/r/base/paste.html)`(``"ACC-"``, ``1``:``20``)``,`` `` sex ``=`` `[`rep`](https://rdrr.io/r/base/rep.html)`(`[`c`](https://rdrr.io/r/base/c.html)`(``"M"``, ``"F"``)``, ``10``)``,`` `` age ``=`` `[`seq`](https://rdrr.io/r/base/seq.html)`(``21``, ``60``, length.out ``=`` ``20``)`` ``)``)``)`` `` `[`print`](https://rdrr.io/r/base/print.html)`(``report``)`` `[`summary`](https://rdrr.io/r/base/summary.html)`(``report``)`` `` ``# Export safe reports to a temporary directory`` ``out_dir`` ``<-`` `[`tempfile`](https://rdrr.io/r/base/tempfile.html)`(``"wr_demo_"``)`` `[`dir.create`](https://rdrr.io/r/base/files2.html)`(``out_dir``)`` `[`wr_write_codebook_json`](https://lauyeehow1986-hub.github.io/rwhiterabbit/reference/wr_write_codebook_json.md)`(``report``, `[`file.path`](https://rdrr.io/r/base/file.path.html)`(``out_dir``, ``"codebook.json"``)``)`` `[`wr_write_report_html`](https://lauyeehow1986-hub.github.io/rwhiterabbit/reference/wr_write_report_html.md)`(``report``, `[`file.path`](https://rdrr.io/r/base/file.path.html)`(``out_dir``, ``"scan_report.html"``)``)`` `` ``# Generate privacy-safe synthetic data`` ``fake`` ``<-`` `[`wr_generate_fake_data`](https://lauyeehow1986-hub.github.io/rwhiterabbit/reference/wr_generate_fake_data.md)`(``report``, n_rows ``=`` ``25L``, seed ``=`` ``42L``)`` `[`unlink`](https://rdrr.io/r/base/unlink.html)`(``out_dir``, recursive ``=`` ``TRUE``)`

## OHDSI Pure-R Toolchain Family

| Package | Replaces | Role in OMOP ETL Workflow | Status |
|:---|:---|:---|:---|
| **`rwhiterabbit`** | OHDSI WhiteRabbit (Java) | Privacy-preserving source data profiling & synthetic data | **Available** (<https://lauyeehow1986-hub.github.io/rwhiterabbit/>) |
| **`rusagi`** | OHDSI Usagi (Java/Lucene) | Pure-R + DuckDB terminology mapper & SSSOM workbench | **Available** (<https://lauyeehow1986-hub.github.io/rusagi/>) |
| **`rrabbit`** | OHDSI Rabbit-in-a-Hat (Java) | Declarative OMOP ETL compiler, DuckDB dry-run & doc generator | **Available** (<https://lauyeehow1986-hub.github.io/rrabbit/>) |
