#' Create an International PII and Identifier Detection Profile
#'
#' @description
#' Builds a configurable privacy rule profile for detecting hospital account
#' numbers, patient/encounter unique identifiers, international national health
#' numbers, contact details, and free-text notes during source profiling.
#'
#' @param preset Character scalar selecting a regional or global rule preset:
#'   `"global"` (default), `"hipaa"`, `"sg"`, `"uk"`, `"eu"`, `"au"`, or `"ca"`.
#' @param extra_column_patterns Optional named or unnamed character vector of
#'   additional case-insensitive regular expressions matched against normalized
#'   column names.
#' @param extra_value_patterns Optional named character vector of additional
#'   RE2-compatible regular expressions matched against column values inside the
#'   database engine.
#' @param high_cardinality_threshold Numeric scalar in `(0, 1]` above which
#'   non-numeric string columns are flagged as `UNIQUE_ID`. Default `0.90`.
#' @param high_cardinality_min_rows Minimum non-empty rows required before
#'   evaluating high-cardinality string unique-ID detection. Default `20L`.
#' @param free_text_max_length Maximum character length allowed before a string
#'   column is flagged as `FREE_TEXT` PHI risk. Default `250L`.
#' @param min_cell_count Optional integer override for minimum cell size.
#'   When `NULL` (default), `"sg"` sets `10L` and other presets set `5L`.
#' @param redact_min_max Logical; if `TRUE` (default), `min_val` and `max_val`
#'   are masked (`NA_character_`) on flagged PII columns.
#'
#' @return An S3 object of class `"wr_pii_profile"`.
#' @export
#'
#' @examples
#' prof_global <- wr_pii_profile("global")
#' print(prof_global)
#'
#' prof_custom <- wr_pii_profile(
#'   preset = "eu",
#'   extra_column_patterns = c(CUSTOM_ID = "(^|_)(ehic_no)(_|$)")
#' )
#' prof_custom$preset
wr_pii_profile <- function(
  preset = c("global", "hipaa", "sg", "uk", "eu", "au", "ca"),
  extra_column_patterns = NULL,
  extra_value_patterns = NULL,
  high_cardinality_threshold = 0.90,
  high_cardinality_min_rows = 20L,
  free_text_max_length = 250L,
  min_cell_count = NULL,
  redact_min_max = TRUE
) {
  preset <- match.arg(preset)

  if (!is.numeric(high_cardinality_threshold) ||
      length(high_cardinality_threshold) != 1L ||
      is.na(high_cardinality_threshold) ||
      high_cardinality_threshold <= 0 ||
      high_cardinality_threshold > 1) {
    stop("`high_cardinality_threshold` must be a numeric scalar in (0, 1].", call. = FALSE)
  }
  high_cardinality_min_rows <- as.integer(high_cardinality_min_rows)
  if (is.na(high_cardinality_min_rows) || high_cardinality_min_rows < 1L) {
    stop("`high_cardinality_min_rows` must be a positive integer.", call. = FALSE)
  }
  free_text_max_length <- as.integer(free_text_max_length)
  if (is.na(free_text_max_length) || free_text_max_length < 1L) {
    stop("`free_text_max_length` must be a positive integer.", call. = FALSE)
  }

  default_min_cell <- if (preset == "sg") 10L else 5L
  resolved_min_cell <- if (is.null(min_cell_count)) {
    default_min_cell
  } else {
    as.integer(min_cell_count)
  }
  if (is.na(resolved_min_cell) || resolved_min_cell < 1L) {
    stop("`min_cell_count` must be a positive integer.", call. = FALSE)
  }

  col_patterns <- list(
    HOSPITAL_ID = paste0(
      "(^(patient|encounter)$)|(^|_)(",
      paste(c(
        "acc_no", "acct_no", "account_no", "account_number", "acct_num",
        "accession", "accession_no", "accession_number", "case_no", "case_id",
        "har", "csn", "fin_nbr", "admit_no", "admit_id", "encounter_id",
        "encounter_no", "visit_no", "visit_id", "episode_no", "episode_id",
        "bill_no", "billing_no", "invoice_no", "order_no", "order_id",
        "specimen_id", "specimen_no", "mrn", "uhid", "crn", "urn", "mpi",
        "empi", "hosp_no", "hospital_no", "hospital_id", "chart_no",
        "patient_id", "pat_id", "person_id", "subject_id"
      ), collapse = "|"),
      ")(_|$)"
    ),
    NATIONAL_ID = paste0(
      "(^|_)(",
      paste(c(
        "nric", "fin", "nric_fin", "ic_no", "ic_number", "ssn", "sin",
        "nhs_no", "nhs_number", "chi_no", "chi_number", "medicare",
        "medicare_no", "medicaid", "medicaid_id", "ihi", "nhi", "bsn",
        "pesel", "hkid", "mykad", "aadhaar", "nik", "passport", "passport_no",
        "passport_number", "national_id", "gov_id", "tax_id", "tin",
        "driver_license", "drivers_license", "driver_lic", "drivers", "license_no"
      ), collapse = "|"),
      ")(_|$)"
    ),
    CONTACT_PII = paste0(
      "(^(name|first|last|maiden|deathdate|birthplace|lat|lon)$)|(^|_)(",
      paste(c(
        "full_name", "first_name", "middle_name", "last_name",
        "given_name", "family_name", "maiden_name", "patient_name",
        "person_name", "member_name", "client_name", "mother_name",
        "father_name", "guardian_name", "nok_name", "doctor_name",
        "physician_name", "clinician_name", "surname", "dob", "birth_date",
        "birthdate", "date_of_birth", "birth_dt", "birth_datetime",
        "day_of_birth", "death_date", "birth_place", "address", "street",
        "street_address", "addr", "home_address", "postal", "postal_code",
        "postcode", "zip", "zip_code", "zipcode", "phone", "phone_no",
        "phone_number", "mobile", "mobile_no", "cell_phone", "tel",
        "telephone", "fax", "fax_no", "email", "email_addr", "email_address",
        "e_mail", "ip_addr", "ip_address", "mac_addr", "mac_address",
        "device_serial", "udi", "imei", "latitude", "longitude",
        "geo_lat", "geo_lon"
      ), collapse = "|"),
      ")(_|$)"
    )
  )

  if (!is.null(extra_column_patterns)) {
    if (!is.character(extra_column_patterns)) {
      stop("`extra_column_patterns` must be a character vector.", call. = FALSE)
    }
    nm <- names(extra_column_patterns)
    for (i in seq_along(extra_column_patterns)) {
      key <- if (!is.null(nm) && nzchar(nm[[i]])) nm[[i]] else paste0("CUSTOM_COL_", i)
      col_patterns[[key]] <- extra_column_patterns[[i]]
    }
  }

  val_patterns <- c(
    UUID_GUID = "^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$",
    EMAIL = "^[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\\.[A-Za-z]{2,}$",
    SG_NRIC_FIN = "^[STFGMstfgm][0-9]{7}[A-Za-z]$",
    US_SSN = "^[0-9]{3}-[0-9]{2}-[0-9]{4}$",
    IPV4 = "^([0-9]{1,3}\\.){3}[0-9]{1,3}$"
  )

  preset_extra <- switch(
    preset,
    sg = c(SG_PHONE = "^(\\+65[\\s-]?)?[689][0-9]{7}$"),
    hipaa = c(US_ZIP9 = "^[0-9]{5}-[0-9]{4}$"),
    uk = c(
      UK_NHS = "^[0-9]{3}[\\s-]?[0-9]{3}[\\s-]?[0-9]{4}$",
      UK_POSTCODE = "^[A-Za-z]{1,2}[0-9][A-Za-z0-9]?[\\s]?[0-9][A-Za-z]{2}$"
    ),
    eu = c(EU_IBAN = "^[A-Z]{2}[0-9]{2}[A-Z0-9]{11,30}$"),
    au = c(AU_MEDICARE = "^[2-6][0-9]{3}[\\s-]?[0-9]{5}[\\s-]?[0-9]$"),
    ca = c(CA_SIN = "^[0-9]{3}[\\s-]?[0-9]{3}[\\s-]?[0-9]{3}$"),
    character(0)
  )
  val_patterns <- c(val_patterns, preset_extra)

  if (!is.null(extra_value_patterns)) {
    if (!is.character(extra_value_patterns)) {
      stop("`extra_value_patterns` must be a character vector.", call. = FALSE)
    }
    nm <- names(extra_value_patterns)
    for (i in seq_along(extra_value_patterns)) {
      key <- if (!is.null(nm) && nzchar(nm[[i]])) nm[[i]] else paste0("CUSTOM_VAL_", i)
      val_patterns[[key]] <- extra_value_patterns[[i]]
    }
  }

  structure(
    list(
      preset = preset,
      column_patterns = col_patterns,
      value_patterns = val_patterns,
      high_cardinality_threshold = as.numeric(high_cardinality_threshold),
      high_cardinality_min_rows = high_cardinality_min_rows,
      free_text_max_length = free_text_max_length,
      min_cell_count = resolved_min_cell,
      redact_min_max = isTRUE(redact_min_max)
    ),
    class = "wr_pii_profile"
  )
}

#' @export
print.wr_pii_profile <- function(x, ...) {
  cat(sprintf("<wr_pii_profile preset='%s'>\n", x$preset))
  cat(sprintf(
    "  min_cell_count: %d | redact_min_max: %s | free_text_max_length: %d\n",
    x$min_cell_count,
    as.character(x$redact_min_max),
    x$free_text_max_length
  ))
  cat(sprintf(
    "  high_cardinality_threshold: %.2f (min_rows = %d)\n",
    x$high_cardinality_threshold,
    x$high_cardinality_min_rows
  ))
  cat(sprintf(
    "  column_categories: %s\n",
    paste(names(x$column_patterns), collapse = ", ")
  ))
  cat(sprintf(
    "  value_probes: %s\n",
    paste(names(x$value_patterns), collapse = ", ")
  ))
  invisible(x)
}

.normalize_col_name <- function(col_name) {
  norm <- gsub("([a-z0-9])([A-Z])", "\\1_\\2", col_name)
  norm <- tolower(norm)
  norm <- gsub("[^a-z0-9]+", "_", norm)
  gsub("^_+|_+$", "", norm)
}

.is_string_type <- function(inferred_type) {
  t_up <- toupper(as.character(inferred_type))
  grepl("CHAR|TEXT|STRING|VARCHAR", t_up)
}

.is_numeric_type <- function(inferred_type) {
  t_up <- toupper(as.character(inferred_type))
  grepl("INT|DOUBLE|FLOAT|DECIMAL|NUMERIC|REAL|BIGINT|SMALLINT|TINYINT|HUGEINT", t_up)
}

.classify_column_pii <- function(
  col_name,
  inferred_type,
  n_non_null,
  n_distinct,
  max_length,
  value_probe_rates,
  pii_profile
) {
  reasons <- character(0)
  categories <- character(0)

  norm_name <- .normalize_col_name(col_name)
  for (cat_name in names(pii_profile$column_patterns)) {
    pat <- pii_profile$column_patterns[[cat_name]]
    if (grepl(pat, norm_name, perl = TRUE)) {
      categories <- c(categories, cat_name)
      reasons <- c(reasons, paste0("COLUMN_NAME:", cat_name))
    }
  }

  if (length(value_probe_rates) > 0L) {
    for (probe_name in names(value_probe_rates)) {
      rate <- value_probe_rates[[probe_name]]
      if (!is.na(rate) && rate >= 0.10) {
        cat_label <- if (probe_name %in% c("SG_NRIC_FIN", "US_SSN", "UK_NHS", "AU_MEDICARE", "CA_SIN")) {
          "NATIONAL_ID"
        } else if (probe_name == "UUID_GUID") {
          "UNIQUE_ID"
        } else {
          "CONTACT_PII"
        }
        categories <- c(categories, cat_label)
        reasons <- c(reasons, sprintf("VALUE_PATTERN:%s(%.0f%%)", probe_name, rate * 100))
      }
    }
  }

  is_str <- .is_string_type(inferred_type)
  if (is_str && !is.na(max_length) && max_length > pii_profile$free_text_max_length) {
    categories <- c(categories, "FREE_TEXT")
    reasons <- c(reasons, sprintf("FREE_TEXT_LENGTH(%d>%d)", max_length, pii_profile$free_text_max_length))
  }

  if (is_str &&
      !.is_numeric_type(inferred_type) &&
      !is.na(n_non_null) &&
      n_non_null >= pii_profile$high_cardinality_min_rows &&
      !is.na(n_distinct) &&
      (n_distinct / n_non_null) >= pii_profile$high_cardinality_threshold) {
    categories <- c(categories, "UNIQUE_ID")
    reasons <- c(reasons, sprintf("HIGH_CARDINALITY_STRING(%.2f)", n_distinct / n_non_null))
  }

  categories <- unique(categories)
  reasons <- unique(reasons)
  list(
    pii_flag = length(reasons) > 0L,
    pii_category = if (length(categories) > 0L) paste(categories, collapse = ";") else "",
    pii_reasons = if (length(reasons) > 0L) paste(reasons, collapse = ";") else ""
  )
}
