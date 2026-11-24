# Create an International PII and Identifier Detection Profile

Builds a configurable privacy rule profile for detecting hospital
account numbers, patient/encounter unique identifiers, international
national health numbers, contact details, and free-text notes during
source profiling.

## Usage

``` r
wr_pii_profile(
  preset = c("global", "hipaa", "sg", "uk", "eu", "au", "ca"),
  extra_column_patterns = NULL,
  extra_value_patterns = NULL,
  high_cardinality_threshold = 0.9,
  high_cardinality_min_rows = 20L,
  free_text_max_length = 250L,
  min_cell_count = NULL,
  redact_min_max = TRUE
)
```

## Arguments

- preset:

  Character scalar selecting a regional or global rule preset:
  `"global"` (default), `"hipaa"`, `"sg"`, `"uk"`, `"eu"`, `"au"`, or
  `"ca"`.

- extra_column_patterns:

  Optional named or unnamed character vector of additional
  case-insensitive regular expressions matched against normalized column
  names.

- extra_value_patterns:

  Optional named character vector of additional RE2-compatible regular
  expressions matched against column values inside the database engine.

- high_cardinality_threshold:

  Numeric scalar in `(0, 1]` above which non-numeric string columns are
  flagged as `UNIQUE_ID`. Default `0.90`.

- high_cardinality_min_rows:

  Minimum non-empty rows required before evaluating high-cardinality
  string unique-ID detection. Default `20L`.

- free_text_max_length:

  Maximum character length allowed before a string column is flagged as
  `FREE_TEXT` PHI risk. Default `250L`.

- min_cell_count:

  Optional integer override for minimum cell size. When `NULL`
  (default), `"sg"` sets `10L` and other presets set `5L`.

- redact_min_max:

  Logical; if `TRUE` (default), `min_val` and `max_val` are masked
  (`NA_character_`) on flagged PII columns.

## Value

An S3 object of class `"wr_pii_profile"`.

## Examples

``` r
prof_global <- wr_pii_profile("global")
print(prof_global)
#> <wr_pii_profile preset='global'>
#>   min_cell_count: 5 | redact_min_max: TRUE | free_text_max_length: 250
#>   high_cardinality_threshold: 0.90 (min_rows = 20)
#>   column_categories: HOSPITAL_ID, NATIONAL_ID, CONTACT_PII
#>   value_probes: UUID_GUID, EMAIL, SG_NRIC_FIN, US_SSN, IPV4

prof_custom <- wr_pii_profile(
  preset = "eu",
  extra_column_patterns = c(CUSTOM_ID = "(^|_)(ehic_no)(_|$)")
)
prof_custom$preset
#> [1] "eu"
```
