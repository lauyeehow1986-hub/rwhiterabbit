# Reproducible Synthea Benchmark (`rwhiterabbit` vs. OHDSI WhiteRabbit v1.0.0)

This directory contains the portable benchmark scripts, methodology, verified timing snapshots (`results/`), and full audit report ([BENCHMARK_REPORT.md](BENCHMARK_REPORT.md)) comparing **`rwhiterabbit`** against official **OHDSI WhiteRabbit v1.0.0** (Java).

> **Note:** Raw datasets (`synthea_csv/`, ~68 MB) and the Java WhiteRabbit distribution (`whiterabbit_java/`, ~104 MB) are excluded from git history and the CRAN tarball. Use the steps below to download them locally and reproduce all runs.

## 1. Download Benchmark Inputs

1. **OHDSI WhiteRabbit v1.0.0** (Java CLI + Swing):
   Download `WhiteRabbit_v1.0.0.zip` from <https://github.com/OHDSI/WhiteRabbit/releases> and extract it into `benchmarks/whiterabbit_java/`.
2. **Synthea April 2020 CSV Sample (16 tables, 471,836 rows)**:
   Download [`synthea_sample_data_csv_apr2020.zip`](https://synthetichealth.github.io/synthea-sample-data/downloads/synthea_sample_data_csv_apr2020.zip) (from <https://github.com/synthetichealth/synthea-sample-data>) and extract all 16 `.csv` files into `benchmarks/synthea_csv/`.
3. Copy `WhiteRabbit.ini.template` to `benchmarks/WhiteRabbit.ini` and adjust `WORKING_FOLDER` if needed.

## 2. Run Headless Java WhiteRabbit v1.0.0

```bash
java -Djava.awt.headless=true -Xmx2g -cp "benchmarks/whiterabbit_java/WhiteRabbit_v1.0.0/lib/*" \
  org.ohdsi.whiterabbit.WhiteRabbitMain -ini benchmarks/WhiteRabbit.ini
```

## 3. Run `rwhiterabbit` Benchmark & Cold-Start CLI

From the package root:

```bash
# Install rwhiterabbit first (or load via pkgload)
Rscript benchmarks/run_coldstart.R benchmarks/synthea_csv benchmarks/out_r/ScanReport_coldstart.xlsx
Rscript benchmarks/run_benchmark.R upgraded benchmarks/synthea_csv benchmarks/out_r
```

## 4. Run Automated Concordance, Interop & PII Audit

```bash
Rscript benchmarks/compare_reports.R upgraded benchmarks/out_java/ScanReport.xlsx benchmarks/out_r
```

This compares `Table Overview`, `Field Overview`, `Fraction empty`, `N unique values`, numeric quantiles, exact coded frequencies across `conditions`, `observations`, `medications`, `encounters`, and `procedures`, tests importing Java's `ScanReport.xlsx` into `wr_read_scan_report_xlsx()` + `wr_generate_fake_data()`, and verifies zero PII leakage in `rwhiterabbit`'s safe outputs.
