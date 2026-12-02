# OMOP CDM v5.4: ETL of three sources and quality control beyond the DQD pass rate

Master's thesis, Md Yousuf Ali Rafi, VILNIUS TECH (supervisor Prof. Dr. Justas Trinkūnas).

Part 1 converts three health data sources into three OMOP CDM v5.4 databases on SQL Server and
checks them with the OHDSI tools. Part 2 tests what the DataQualityDashboard (DQD 2.8.9) can and
cannot detect, and adds eight checks (N1–N8) for CDM v5.4 rules that the DQD does not test.

## Folders

|Folder|Content|
|-|-|
|`1\_source\_data/`|raw CSV files: Kaggle healthcare dataset, Synthea sample (111 patients), Lithuanian open data (data.gov.lt)|
|`2\_etl\_sql/`|T-SQL scripts, one folder per database, plus the combined output|
|`3\_data\_quality\_dqd/`|R script for Achilles, DQD, DashboardExport, CdmOnboarding and its results|
|`4\_quality\_control/`|R project of part 2: audit, inserted errors, new checks, evaluation|
|`docs/`|thesis report, slides, BPMN diagrams, figures|

The OHDSI Athena vocabulary is not included (licence). Download it from https://athena.ohdsi.org.


Data licences: Kaggle healthcare dataset (prasad22) CC0 1.0 (https://creativecommons.org/publicdomain/zero/1.0/);
Synthea synthetic patients (https://synthea.mitre.org), Apache License 2.0; Lithuanian open data from
data.gov.lt, CC BY 4.0. All three are synthetic or de-identified open data.

## Run order

Requirements: SQL Server 2017 or newer (tested with 2022), SSMS, R 4.x with RStudio,
Microsoft JDBC driver, R packages `DatabaseConnector`, `SqlRender`, `Achilles`,
`DataQualityDashboard` (2.8.9), `DashboardExport`, `CdmOnboarding`, `CommonDataModel` (1.1.0),
`Eunomia`, `jsonlite`, `writexl`, `rstudioapi`.

### Part 1 – source data to OMOP CDM

Create the empty databases `omop\_1`, `omop\_2`, `omop\_3`. In `02\_load\_vocabulary\_\*.sql` set the
path to your Athena folder. Then run in SSMS, for each database folder in `2\_etl\_sql/`:

|Step|Script|What it does|
|-|-|-|
|1|`01\_ddl\_omop\_N.sql`|CDM v5.4 tables|
|2|`02\_load\_vocabulary\_omop\_N.sql`|Athena vocabulary (BULK INSERT)|
|3|`03\_cdm\_source\_omop\_N.sql`|CDM\_SOURCE row|
|4|`04\_stage\_omop\_N.sql`|source data into staging tables (data are inside the script)|
|5|`05\_etl\_omop\_N.sql`|staging → clinical tables, concept mapping, eras|
|6|`06\_primary\_keys\_omop\_N.sql`|primary keys|
|7|`07\_indices\_omop\_N.sql`|indices|
|8|`08\_constraints\_omop\_N.sql`|foreign keys|
|9|`09\_verify\_omop\_N.sql`|unmapped rows, non-standard concepts, sample output|

N = 1 (healthcare), 2 (Synthea), 3 (gov health). After all three databases:

|Step|Script|What it does|
|-|-|-|
|10|`2\_etl\_sql/10\_combined\_output.sql`|21 result sets across the three databases (screenshots in `docs/figures/combined\_output/`)|
|11|`3\_data\_quality\_dqd/run\_dqd.R`|Achilles, DashboardExport, DQD, CdmOnboarding; output in `3\_data\_quality\_dqd/results/`|
|12|`2\_etl\_sql/12\_trace\_one\_record.sql`|follows one source row through staging, vocabulary and CDM tables (omop\_1 free text, omop\_2 codes, one query over all three)|
|–|`2\_etl\_sql/11\_split\_staging\_tables.sql`|optional: moves staging tables into `source\_1..3` databases. Run it only at the end, because `05\_etl` and `12\_trace` read the staging tables.|

Mapping rule in every ETL: source text → `\*\_source\_value`, standard concept → `\*\_concept\_id`, no mapping → 0.

### Part 2 – quality control (`4\_quality\_control/`)

1. Copy `config\_local.example.R` to `config\_local.R` and fill in server, login, JDBC folder,
vocabulary schema and own databases. The password comes from `OMOP\_SQL\_PASSWORD` or is asked once.
2. Open `omop-cdm-quality-control.Rproj` in RStudio and run:

```r
source("01\_audit.R")           # DQD control files vs CDM v5.4 specification, about 2 min
source("02\_setup\_eunomia.R")   # Eunomia GiBleed loaded as eunomia\_clean
source("03\_make\_faulty.R")     # 20 faulty copies (E1–E10, two levels), about 5 min
source("04\_run\_methods.R")     # DQD + new checks on 21 databases, 60–90 min
source("05\_evaluate.R")        # detection, origin, false alarms, thresholds, run time
source("06\_illustrate.R")      # new checks on omop\_1..3, read-only
```

Scripts create and drop only databases whose name starts with `eunomia\_`. The vocabulary and
`omop\_1..3` are only read.

To open a DQD dashboard: `DataQualityDashboard::viewDqDashboard(file.path(getwd(), "results/dqd/eunomia\_e4.json"))`

## Part 2 design

Errors are inserted at about 10% (`id % 10`) and about 0.5% (`id % 200`) of the rows of one table.
Every changed row is stored in `injected\_rows`. An error counts as detected when a check reports
more violated rows on the faulty database than on `eunomia\_clean`.

|ID|Inserted error|Table|Origin|
|-|-|-|-|
|E1|condition start date 1900-01-01|CONDITION\_OCCURRENCE|ETL|
|E2|year of birth + 100|PERSON|ETL|
|E3|Drug-domain concept in a condition record|CONDITION\_OCCURRENCE|Mapping|
|E4|valid standard concept, not the 'Maps to' target|CONDITION\_OCCURRENCE|Mapping|
|E5|concept 0 although a mapping exists|CONDITION\_OCCURRENCE|Mapping|
|E6|overlapping multi-day visits|VISIT\_OCCURRENCE|ETL|
|E7|drug exposure after the observation period|DRUG\_EXPOSURE|ETL|
|E8|invalid source code, concept 0|CONDITION\_OCCURRENCE|Source|
|E9|source code without standard mapping, concept 0|CONDITION\_OCCURRENCE|Vocabulary|
|E10|emergency visit of 10 days|VISIT\_OCCURRENCE|ETL|

|Check|Rule|Type|
|-|-|-|
|N1|two multi-day visits of one person overlap|specification rule|
|N2|event outside every observation period|warning|
|N3|stored concept is not a 'Maps to' target of the source concept|convention|
|N4|source with a 'Maps to' target stored as concept 0|specification rule|
|N5|stored concept unrelated to the target (not ancestor/descendant, token Jaccard < 0.25)|heuristic|
|N6|emergency visit (9203) longer than 2 days|specification rule (<1 day) with DQD tolerance|
|N7|concept 0 and the source value is not in the vocabulary|diagnostic (origin Source)|
|N8|concept 0, source code has no standard mapping|diagnostic (origin Vocabulary)|

The specification sentence behind each check is in sheet `Coverage\_statement` of
`4\_quality\_control/results/05\_evaluation.xlsx`.

Origin rule: Source → Vocabulary → Mapping → Consistent; rows with a concept but no resolvable
source are "Not assessable".

## Main results

* Audit: 185 of 360 clinical fields have only structural checks, 294 have no plausibility check,
27 metadata disagreements between DQD and specification, no threshold has a written justification.
* Detection of the 10 inserted errors:

|Level|DQD (any / direct)|DQD + N1–N8 (any / direct)|
|-|-|-|
|10%|8 / 3|10 / 10|
|0.5%|4 / 2|9 / 9|

* E4 and E10 change none of the 2,374 executed DQD checks; both dashboards show 62 failed checks,
as on the clean database. N3/N5 flag 6,549 rows for E4, N6 flags 103 visits for E10.
* Origin of the five concept errors identified correctly in 5 of 5.
* False alarms on `eunomia\_clean`: DQD 62 of 2,374, new checks 9 of 39.
* Run time per database: DQD 114–150 s, new checks 6–8 s.

## Notes

* `04\_stage\_omop\_N.sql` contain the source rows as INSERT statements, because BULK INSERT of the
CSV files was unreliable on the test server.
* Figures in `docs/figures/`: `combined\_output/` (step 10), `dqd\_dashboards/` (made with
`show\_dqd\_dashboards.R`), `ssms/` (made with `screenshot\_queries.sql`), `bpmn/` is in `docs/`,
`diagrams/` and `quality\_control/` hold the thesis diagrams and charts.
* Eunomia is synthetic and the inserted errors are artificial. The new checks were written for
the rules these errors break, so the detection figures show what the DQD does not test; they
are not a general accuracy estimate.

