# Hub-to-Hub Transit SLA Analyzer (DuckDB & SQL)

An automated, zero-infrastructure local SQL data pipeline built with **DuckDB** that ingests raw hub-to-hub logistics shipment logs, quarantines dirty records, evaluates lane-specific transit SLAs, and generates an executive route-performance scorecard.

---

## Business Problem
Logistics operations teams receive thousands of daily shipment records containing scanner duplicates, missing hub/transit fields, and impossible self-loop routes (`BLR → BLR`). Calculating average transit times on raw data distorts SLA reporting and hides tail-end delays.

## Pipeline Architecture
The pipeline (`pipeline.sql`) runs in a single DuckDB execution pass across 4 stages:

1. **Staging & Data Quality Tagging (`CREATE TEMP TABLE`):**
   * Deduplicates records using `ROW_NUMBER() OVER (PARTITION BY awb_number)`.
   * Tags every row with a `rejection_reason`: `DUPLICATE_AWB`, `MISSING DATA`, `SELF LOOP`, or `VALID`.
2. **Quarantine Pattern (`quarantine_records.csv`):**
   * Routes all invalid records into a separate quarantine file instead of silently dropping them, enabling upstream root-cause analysis.
3. **Lane-Specific SLA Enrichment (`INNER JOIN`):**
   * Joins validated shipments with `lane_targets.csv` on `origin_hub` and `dest_hub` to apply route-specific SLA thresholds (24h, 30h, 36h, 48h) and flag `BREACHED` vs. `ON_TIME`.
4. **Aggregation & Executive Scorecard (`lane_sla_report.csv`):**
   * Computes `total_shipments`, `breached_shipments`, `breach_rate_pct`, `avg_transit_hours`, and **95th percentile (`P95`) transit hours** via `QUANTILE_CONT(transit_hours, 0.95)`, ranked from highest breach rate to lowest.

---

## Project Structure
```text
hub-transit-sla-analyzer/
├── pipeline.sql             # End-to-end DuckDB SQL pipeline
├── shipments_raw.csv        # 10,000 synthetic messy shipment records
├── lane_targets.csv         # Reference table of official SLA hours per hub-to-hub lane
├── quarantine_records.csv   # Output: Isolated dirty records with rejection reasons
├── lane_sla_report.csv      # Output: Final 12-lane SLA & P95 performance scorecard
└── README.md
```

---

## How to Run Locally

### Prerequisites
Install the [DuckDB CLI](https://duckdb.org/):

* **macOS (Homebrew):**
  ```bash
  brew install duckdb
  ```
* **Windows (WinGet):**
  ```powershell
  winget install DuckDB.cli
  ```

### Execution

#### macOS (Terminal)
```bash
git clone [https://github.com/zakeerhuss/hub-transit-sla-analyzer.git](https://github.com/zakeerhuss/hub-transit-sla-analyzer.git)
cd hub-transit-sla-analyzer
duckdb < pipeline.sql
cat lane_sla_report.csv
```

#### Windows (PowerShell)
```powershell
git clone [https://github.com/zakeerhuss/hub-transit-sla-analyzer.git](https://github.com/zakeerhuss/hub-transit-sla-analyzer.git)
cd hub-transit-sla-analyzer
Get-Content pipeline.sql | duckdb
Get-Content lane_sla_report.csv
```

#### Windows (Command Prompt / CMD)
```cmd
git clone [https://github.com/zakeerhuss/hub-transit-sla-analyzer.git](https://github.com/zakeerhuss/hub-transit-sla-analyzer.git)
cd hub-transit-sla-analyzer
duckdb < pipeline.sql
type lane_sla_report.csv
```

---

## Sample Output (`lane_sla_report.csv`)
| origin_hub | dest_hub | total_shipments | breached_shipments | breach_rate_pct | avg_transit_hours | p95_transit_hours |
| :--- | :--- | :---: | :---: | :---: | :---: | :---: |
| BLR | MAA | 540 | 377 | 69.81 | 38.49 | 68.42 |
| HYD | VJA | 573 | 398 | 69.46 | 37.31 | 68.04 |
| MAA | BLR | 519 | 356 | 68.59 | 37.00 | 68.90 |
| VJA | HYD | 568 | 389 | 68.49 | 36.82 | 66.56 |
| VJA | MAA | 566 | 365 | 64.49 | 38.85 | 68.60 |
| MAA | VJA | 557 | 336 | 60.32 | 38.24 | 69.20 |
| BLR | HYD | 560 | 307 | 54.82 | 38.98 | 68.41 |
| HYD | BLR | 519 | 284 | 54.72 | 38.19 | 68.71 |
| HYD | MAA | 531 | 289 | 54.43 | 38.48 | 68.20 |
| MAA | HYD | 564 | 280 | 49.65 | 36.23 | 66.69 |
| BLR | VJA | 516 | 181 | 35.08 | 37.80 | 68.25 |
| VJA | BLR | 565 | 198 | 35.04 | 37.23 | 68.26 |

---

## Tech Stack
* **Engine:** DuckDB (In-process OLAP SQL)
* **Language:** SQL (CTEs, Window Functions, Temp Tables, Joins, Aggregations, Quantiles)
* **Synthetic Data:** Generated using [Dynamic Data Generator](https://zakeerhuss.github.io/dynamic-data-generator/)