# Get Started with rwhiterabbit

`rwhiterabbit` is a pure-R, out-of-core source data profiler designed to
replace the Java-based OHDSI WhiteRabbit tool for OMOP Common Data Model
(CDM) ETL preparation. It uses vectorized DuckDB and `DBI` SQL pushdown
so raw patient rows stay inside the database engine rather than being
pulled into R memory, while enforcing international PII detection and
complementary k-anonymity suppression across all outputs.

## 1. Scan In-Memory or File-Based Clinical Tables

In production workflows, use
[`wr_scan_files()`](https://lauyeehow1986-hub.github.io/rwhiterabbit/reference/wr_scan_files.md)
for directories of CSV, TSV, Parquet, or NDJSON files, or
[`wr_scan_db()`](https://lauyeehow1986-hub.github.io/rwhiterabbit/reference/wr_scan_db.md)
for live `DBI` connections. For a self-contained example,
[`wr_scan_data()`](https://lauyeehow1986-hub.github.io/rwhiterabbit/reference/wr_scan_data.md)
profiles in-memory data frames through the same DuckDB engine:

[`library`](https://rdrr.io/r/base/library.html)`(`[`rwhiterabbit`](https://github.com/lauyeehow1986-hub/rwhiterabbit)`)`` `` ``patients`` ``<-`` `[`data.frame`](https://rdrr.io/r/base/data.frame.html)`(`` `` acc_no ``=`` `[`sprintf`](https://rdrr.io/r/base/sprintf.html)`(``"ACC-%04d"``, ``1``:``24``)``,`` `` nric ``=`` `[`c`](https://rdrr.io/r/base/c.html)`(`` `` `[`sprintf`](https://rdrr.io/r/base/sprintf.html)`(``"S%07dA"``, ``1000001``:``1000012``)``,`` `` `[`sprintf`](https://rdrr.io/r/base/sprintf.html)`(``"T%07dB"``, ``2000001``:``2000012``)`` `` ``)``,`` `` sex ``=`` `[`c`](https://rdrr.io/r/base/c.html)`(`[`rep`](https://rdrr.io/r/base/rep.html)`(``"F"``, ``13``)``, `[`rep`](https://rdrr.io/r/base/rep.html)`(``"M"``, ``11``)``)``,`` `` age ``=`` `[`seq`](https://rdrr.io/r/base/seq.html)`(``22L``, ``68L``, by ``=`` ``2L``)``,`` `` stringsAsFactors ``=`` ``FALSE`` ``)`` `` ``long_note`` ``<-`` `[`paste`](https://rdrr.io/r/base/paste.html)`(`[`rep`](https://rdrr.io/r/base/rep.html)`(``"Follow-up assessment stable without acute distress."``, ``6``)``, collapse ``=`` ``" "``)`` ``encounters`` ``<-`` `[`data.frame`](https://rdrr.io/r/base/data.frame.html)`(`` `` visit_id ``=`` `[`sprintf`](https://rdrr.io/r/base/sprintf.html)`(``"VIS-%04d"``, ``1``:``30``)``,`` `` acc_no ``=`` `[`rep`](https://rdrr.io/r/base/rep.html)`(``patients``$``acc_no``[``1``:``15``]``, ``2``)``,`` `` care_site ``=`` `[`c`](https://rdrr.io/r/base/c.html)`(`[`rep`](https://rdrr.io/r/base/rep.html)`(``"ED"``, ``14``)``, `[`rep`](https://rdrr.io/r/base/rep.html)`(``"WARD"``, ``14``)``, ``"ICU"``, ``"ICU"``)``,`` `` primary_icd10 ``=`` `[`c`](https://rdrr.io/r/base/c.html)`(`[`rep`](https://rdrr.io/r/base/rep.html)`(``"I10"``, ``12``)``, `[`rep`](https://rdrr.io/r/base/rep.html)`(``"E11.9"``, ``10``)``, `[`rep`](https://rdrr.io/r/base/rep.html)`(``"J45.9"``, ``6``)``, ``"Z99"``, ``"Z98"``)``,`` `` clinical_note ``=`` `[`sprintf`](https://rdrr.io/r/base/sprintf.html)`(``"Day %d: %s"``, ``1``:``30``, ``long_note``)``,`` `` stringsAsFactors ``=`` ``FALSE`` ``)`` `` ``report`` ``<-`` `[`wr_scan_data`](https://lauyeehow1986-hub.github.io/rwhiterabbit/reference/wr_scan_data.md)`(`` `` data_list ``=`` `[`list`](https://rdrr.io/r/base/list.html)`(``patients ``=`` ``patients``, encounters ``=`` ``encounters``)``,`` `` min_cell_count ``=`` ``5L``,`` `` pii_profile ``=`` `[`wr_pii_profile`](https://lauyeehow1986-hub.github.io/rwhiterabbit/reference/wr_pii_profile.md)`(``"sg"``)``,`` `` redact_pii ``=`` ``TRUE`` ``)`` `` `[`print`](https://rdrr.io/r/base/print.html)`(``report``)`` ``#> <wr_scan_report engine='duckdb_dataframe' preset='sg'>`` ``#> tables: 2 | fields: 9 | pii_redacted: 5 | min_cell_count: 5`` ``#> table n_rows n_cols sampled_rows`` ``#> patients 24 4 24`` ``#> encounters 30 5 30`` `[`summary`](https://rdrr.io/r/base/summary.html)`(``report``)`` ``#> table n_rows n_cols sampled_rows pii_fields`` ``#> 1 patients 24 4 24 2`` ``#> 2 encounters 30 5 30 3`

Notice that:

- Identifying columns (`acc_no`, `nric`, `visit_id`, and
  `clinical_note`) are automatically flagged and withheld from value
  frequency lists.
- Low-count categories such as `"ICU"` (`count = 2 < 5`) and rare ICD-10
  codes are folded into `<other/suppressed>` or withheld under
  complementary k-anonymity disclosure rules.

## 2. International PII Presets

Hospital and national health identifiers vary internationally.
[`wr_pii_profile()`](https://lauyeehow1986-hub.github.io/rwhiterabbit/reference/wr_pii_profile.md)
provides ready-made rulesets (`"global"`, `"hipaa"`, `"sg"`, `"uk"`,
`"eu"`, `"au"`, `"ca"`) that recognize hospital account numbers,
encounter/accession IDs, Singapore NRIC/FINs, UK NHS numbers,
Medicare/IHI identifiers, HIPAA Safe Harbor fields, UUIDs, and free-text
notes:

`sg_prof`` ``<-`` `[`wr_pii_profile`](https://lauyeehow1986-hub.github.io/rwhiterabbit/reference/wr_pii_profile.md)`(`` `` preset ``=`` ``"sg"``,`` `` extra_column_patterns ``=`` `[`c`](https://rdrr.io/r/base/c.html)`(``CASE_REF ``=`` ``"(^|_)(case_ref)(_|$)"``)`` ``)`` `[`print`](https://rdrr.io/r/base/print.html)`(``sg_prof``)`` ``#> <wr_pii_profile preset='sg'>`` ``#> min_cell_count: 10 | redact_min_max: TRUE | free_text_max_length: 250`` ``#> high_cardinality_threshold: 0.90 (min_rows = 20)`` ``#> column_categories: HOSPITAL_ID, NATIONAL_ID, CONTACT_PII, CASE_REF`` ``#> value_probes: UUID_GUID, EMAIL, SG_NRIC_FIN, US_SSN, IPV4, SG_PHONE`

## 3. Export Safe Codebooks, HTML Reports & Candidate Terms

All exports preserve PII redaction and k-anonymity suppression. Below we
write to a temporary directory and clean up immediately afterward:

`out_dir`` ``<-`` `[`tempfile`](https://rdrr.io/r/base/tempfile.html)`(``"wr_vignette_"``)`` `[`dir.create`](https://rdrr.io/r/base/files2.html)`(``out_dir``, recursive ``=`` ``TRUE``)`` `` ``json_path`` ``<-`` `[`file.path`](https://rdrr.io/r/base/file.path.html)`(``out_dir``, ``"codebook.json"``)`` ``html_path`` ``<-`` `[`file.path`](https://rdrr.io/r/base/file.path.html)`(``out_dir``, ``"scan_report.html"``)`` `` `[`wr_write_codebook_json`](https://lauyeehow1986-hub.github.io/rwhiterabbit/reference/wr_write_codebook_json.md)`(``report``, ``json_path``)`` `[`wr_write_report_html`](https://lauyeehow1986-hub.github.io/rwhiterabbit/reference/wr_write_report_html.md)`(``report``, ``html_path``)`` `` ``terms`` ``<-`` `[`wr_extract_terms`](https://lauyeehow1986-hub.github.io/rwhiterabbit/reference/wr_extract_terms.md)`(`` `` report ``=`` ``report``,`` `` table ``=`` ``"encounters"``,`` `` code_field ``=`` ``"primary_icd10"``,`` `` domain_hint ``=`` ``"Condition"`` ``)`` `[`head`](https://rdrr.io/r/utils/head.html)`(``terms``)`` ``#> source_code source_label frequency domain_hint`` ``#> 1 I10 I10 12 Condition`` ``#> 2 E11.9 E11.9 10 Condition`` ``#> 3 J45.9 J45.9 6 Condition`` `` ``if`` ``(`[`requireNamespace`](https://rdrr.io/r/base/ns-load.html)`(``"writexl"``, quietly ``=`` ``TRUE``)`` ``&&`` `` `[`requireNamespace`](https://rdrr.io/r/base/ns-load.html)`(``"readxl"``, quietly ``=`` ``TRUE``)``)`` ``{`` `` ``xlsx_path`` ``<-`` `[`file.path`](https://rdrr.io/r/base/file.path.html)`(``out_dir``, ``"ScanReport.xlsx"``)`` `` `[`wr_write_scan_report_xlsx`](https://lauyeehow1986-hub.github.io/rwhiterabbit/reference/wr_write_scan_report_xlsx.md)`(``report``, ``xlsx_path``)`` `` ``reloaded`` ``<-`` `[`wr_read_scan_report_xlsx`](https://lauyeehow1986-hub.github.io/rwhiterabbit/reference/wr_read_scan_report_xlsx.md)`(``xlsx_path``)`` `` `[`print`](https://rdrr.io/r/base/print.html)`(``reloaded``)`` ``}`` ``#> <wr_scan_report engine='readxl_import' preset='imported'>`` ``#> tables: 2 | fields: 9 | pii_redacted: 5 | min_cell_count: 6`` ``#> table n_rows n_cols sampled_rows`` ``#> patients 24 4 24`` ``#> encounters 30 5 30`` `` `[`unlink`](https://rdrr.io/r/base/unlink.html)`(``out_dir``, recursive ``=`` ``TRUE``)`

## 4. Generate Privacy-Safe Synthetic Data

[`wr_generate_fake_data()`](https://lauyeehow1986-hub.github.io/rwhiterabbit/reference/wr_generate_fake_data.md)
creates synthetic tables matching observed data types, missingness, and
foreign-key relationships while replacing redacted PII columns with
clearly marked synthetic placeholders:

`synth`` ``<-`` `[`wr_generate_fake_data`](https://lauyeehow1986-hub.github.io/rwhiterabbit/reference/wr_generate_fake_data.md)`(`` `` report ``=`` ``report``,`` `` n_rows ``=`` `[`c`](https://rdrr.io/r/base/c.html)`(``patients ``=`` ``10L``, encounters ``=`` ``18L``)``,`` `` seed ``=`` ``42L``,`` `` primary_keys ``=`` `[`list`](https://rdrr.io/r/base/list.html)`(``patients ``=`` ``"acc_no"``, encounters ``=`` ``"visit_id"``)``,`` `` foreign_keys ``=`` `[`list`](https://rdrr.io/r/base/list.html)`(``"encounters.acc_no"`` ``=`` ``"patients.acc_no"``)`` ``)`` `` `[`head`](https://rdrr.io/r/utils/head.html)`(``synth``$``patients``)`` ``#> acc_no nric sex age`` ``#> 1 SYNTH_PK_00001 SYNTH_NAT_00001 M 43`` ``#> 2 SYNTH_PK_00002 SYNTH_NAT_00002 M 66`` ``#> 3 SYNTH_PK_00003 SYNTH_NAT_00003 F 44`` ``#> 4 SYNTH_PK_00004 SYNTH_NAT_00004 M 68`` ``#> 5 SYNTH_PK_00005 SYNTH_NAT_00005 M 44`` ``#> 6 SYNTH_PK_00006 SYNTH_NAT_00006 F 63`` `[`head`](https://rdrr.io/r/utils/head.html)`(``synth``$``encounters``[``, `[`c`](https://rdrr.io/r/base/c.html)`(``"visit_id"``, ``"acc_no"``, ``"care_site"``, ``"primary_icd10"``)``]``)`` ``#> visit_id acc_no care_site primary_icd10`` ``#> 1 SYNTH_PK_00001 SYNTH_PK_00004 WARD I10`` ``#> 2 SYNTH_PK_00002 SYNTH_PK_00002 ED E11.9`` ``#> 3 SYNTH_PK_00003 SYNTH_PK_00008 ED I10`` ``#> 4 SYNTH_PK_00004 SYNTH_PK_00003 WARD E11.9`` ``#> 5 SYNTH_PK_00005 SYNTH_PK_00010 WARD I10`` ``#> 6 SYNTH_PK_00006 SYNTH_PK_00001 ED I10`
