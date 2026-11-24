# rwhiterabbit: Privacy-Preserving Clinical Source Data Profiler for 'OMOP'

Profiles clinical and administrative healthcare source datasets to
support Observational Health Data Sciences and Informatics ('OHDSI')
Observational Medical Outcomes Partnership ('OMOP') Common Data Model
('CDM') extract, transform, and load workflows. Powered by out-of-core
'DuckDB' and 'DBI' database pushdown, wr_scan_files() and wr_scan_db()
inspect comma-separated values (CSV), tab-separated values (TSV),
'Parquet', and relational database tables without loading raw patient
records into 'R' memory. Built-in privacy controls detect international
hospital account numbers, unique identifiers, national health numbers,
and personally identifiable information ('PII') while enforcing
k-anonymity cell suppression across all frequency summaries. Exports
compatible 'Excel' scan reports, machine-readable 'JavaScript' Object
Notation (JSON) codebooks, offline HyperText Markup Language (HTML)
profiles, synthetic datasets via wr_generate_fake_data(), and
de-identified terminology extracts via wr_extract_terms() in Simple
Standard for Sharing Ontological Mappings ('SSSOM') workflows.

## See also

Useful links:

- <https://github.com/lauyeehow1986-hub/rwhiterabbit>

- <https://lauyeehow1986-hub.github.io/rwhiterabbit/>

- Report bugs at
  <https://github.com/lauyeehow1986-hub/rwhiterabbit/issues>

## Author

**Maintainer**: Yee How Lau <lauyeehow1986@gmail.com> \[copyright
holder\]
