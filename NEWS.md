# rwhiterabbit 0.2.0

* **17-digit code & leading-zero `VARCHAR` preservation (`preserve_code_cols = TRUE`)**: `wr_scan_files()` now inspects CSV/TSV schemas before loading into DuckDB and forces columns matching clinical code identifiers (`code`, `snomed`, `rxnorm`, `loinc`, `icd`, `cpt`, `ndc`, `npi`, `atc`, `tosp`, `achi`, `modality`, `concept_code`) to `VARCHAR`, preventing IEEE-754 double rounding on 17-digit SNOMED IDs (such as `16335031000119103`) and preserving leading zeros.
* **Two-Zone privacy enclave mode (`enclave = c("shareable", "local")`)**: `wr_scan_files()`, `wr_scan_data()`, and `wr_scan_db()` now support `enclave = "shareable"` (default; enforces k-anonymity cell floor) and `enclave = "local"` (retains `min_cell_count = 1L` for rare non-PII local mapping while still redacting PII fields and blocking `wr_extract_terms()` on PII columns). `wr_extract_terms()` preserves `attr(out, "enclave")`.

# rwhiterabbit 0.1.0

* Initial release of **rwhiterabbit**, a pure-R, out-of-core source data profiler replacing the Java-based OHDSI WhiteRabbit tool for OMOP Common Data Model (CDM) ETL preparation.

## Core Capabilities

* **Out-of-core scanning (`wr_scan_files()`, `wr_scan_db()`, `wr_scan_data()`)**: Vectorized DuckDB SQL pushdown over `CSV`, `TSV`, `Parquet`, `NDJSON`, and native `DBI` relational database tables (`DuckDB`, `SQLite`, `PostgreSQL`, etc.) using one-pass columnar `TEMP TABLE` materialization, 25-column batched summary SQL, and deterministic reservoir sampling (`2,000` rows) for regex PII checks.
* **International PII & identifier guard (`wr_pii_profile()`)**: Configurable presets (`"global"`, `"hipaa"`, `"sg"`, `"uk"`, `"eu"`, `"au"`, `"ca"`) detecting hospital account numbers, encounter/accession numbers, MRNs, national health IDs, UUIDs, high-cardinality string keys, and free-text notes.
* **Complementary k-anonymity cell suppression**: Enforces `min_cell_count` (default `5L`, `10L` in `"sg"` mode) across all frequency outputs, including residual tail suppression.
* **Interoperable exports & downstream tooling**:
  * Bidirectional Rabbit-in-a-Hat / WhiteRabbit `ScanReport.xlsx` read and write (`wr_write_scan_report_xlsx()`, `wr_read_scan_report_xlsx()`).
  * Frictionless-style `JSON` codebooks (`wr_write_codebook_json()`, `wr_read_codebook_json()`).
  * Self-contained offline `HTML` profile reports (`wr_write_report_html()`).
  * Zero-PII terminology extraction (`wr_extract_terms()`) for `SSSOM` / `rusagi` workflows.
  * Deterministic relational synthetic data generator (`wr_generate_fake_data()`) with primary/foreign-key topological ordering, `CSV`/`Parquet` export, and 64-bit integer-bound safety for large clinical codes.
  * Optional interactive `Shiny` app (`wr_launch_app()`).

## Benchmark vs. OHDSI WhiteRabbit v1.0.0

* Benchmarked head-to-head on the open-source Synthea EHR CSV sample (`16` tables, `471,836` rows, `168` fields):
  * Cold-start CLI execution completed in `2.984 s` (`2.67 s` in-process) vs. `3.441 s` for Java WhiteRabbit v1.0.0 (**1.15x-1.29x faster**).
  * Peak OS working set reduced to `292.88 MB` vs. `624.89 MB` for Java (**2.13x less RAM, -53.1%**).
  * **100%** table/column concordance, **0** coded frequency mismatches across `469` code rows, exact full-table numeric quantiles, preserved leading zeros, and **0** leaked `patients.csv` PII columns (compared to `25/25` raw value lists exposed by Java WhiteRabbit).
