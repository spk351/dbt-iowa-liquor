# Iowa Liquor Sales: dbt Analytics Engineering Project

> **Note:** The client and business case below are fictional. The data is real
> public data from the State of Iowa (Alcoholic Beverages Division), available
> in BigQuery as `bigquery-public-data.iowa_liquor_sales.sales`.

## Business case
**Northfield Category Partners** (fictional) is a category consultancy that
advises spirits suppliers. Iowa publishes every wholesale sale from the state
to licensed stores. Northfield wants a reliable, tested analytics layer on
this data to benchmark suppliers within their categories.

## Questions this project answers
1. What is each vendor's share of sales within a category?
2. Is a vendor growing faster or slower than its category?
3. What is the state's markup per bottle by category and vendor?
4. How is a vendor distributed across stores and counties?

## Project status
| Component | Status |
|---|---|
| Source + staging model `stg_iowa_liquor_sales__sales` | Done (`dbt build` passing, 2026-11-06 ) |
| Staging models | 1 of 3 |
| Tests | 2 of ≥ 5 (unique, not_null on `sales_line_id`) |
| Intermediate models, star schema marts | Planned |
| dbt docs, CI (GitHub Actions) | Planned |

## Architecture
_To be added._

## How to run locally

**Prerequisites:** Python 3.12, git, the gcloud CLI, and a Google Cloud project with BigQuery enabled.

1. **Clone the repo**
   ```bash
   git clone https://github.com/spk351/dbt-iowa-liquor.git
   cd dbt-iowa-liquor
   ```
2. **Create a virtual environment and install dependencies** (pinned in `requirements.txt`)
   ```bash
   python -m venv .venv                 # creates folder `.venv` 
   .venv\Scripts\Activate.ps1           # activate (Windows PowerShell)
   pip install -r requirements.txt      # tells pip to install all of the packages in the requirements.txt file
   ```
3. **Authenticate with Google Cloud** (this project uses OAuth, no keyfile)
   ```bash
   gcloud auth application-default login    # login on your google account > saves a token on your laptop/pc that dbt can access through `method: oauth`
   ```
4. **Create your dbt profile** in `~/.dbt/profiles.yml` (outside the repo, it is personal):
   ```yaml
   iowa_liquor:                             # must match `profile:` in dbt_project.yml
     target: dev
     outputs:
       dev:
         type: bigquery
         method: oauth
         project: <your-gcp-project>            
         dataset: dbt_<your-name>           # dbt creates this dataset
         location: US                       # The data source is in the US, so because BigQuery cannot query across locations so location must be set to US
         threads: 4
         maximum_bytes_billed: 5000000000   # This limits the max query capacity to 5GB, preventing running expensive large queries by accident
   ```
5. **Run dbt from the project folder**
   ```bash
   cd iowa_liquor
   dbt debug                                    # check connection
   dbt build -s stg_iowa_liquor_sales__sales    # build and test the staging model
   ```

## Data notes
Findings from profiling (queries in `iowa_liquor/analyses/profiling/`):
- **Grain:** one row per invoice line (`invoice_and_item_number`), unique and not null.
- **Period:** 2012-01-03 to 2026-04-30; published with a lag of about 6 months.
- **Vendors:** some vendor numbers have multiple names (spelling and rebrands). Planned: use the most recent name (SCD Type 1).
- **Category format:** `category` is a string stored as both `1011600` and `1011600.0`. Planned: normalise in staging.
- **Category renumbering:** on 2016-08-29 the state renumbered and consolidated categories. Codes were reused for other products.
- **Scope decision:** marts will cover sales from **2016-08-29** onward, so categories are comparable over time.
- Some rows have an empty `category_name`. To be investigated.