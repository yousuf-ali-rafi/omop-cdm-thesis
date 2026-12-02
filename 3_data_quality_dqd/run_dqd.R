# Achilles, DashboardExport, DataQualityDashboard and CdmOnboarding on omop_1, omop_2, omop_3.
# Run after all SQL scripts in 2_etl_sql. Working directory: this folder (3_data_quality_dqd).
#
# One-time setup
#   JDBC driver folder in ~/.Renviron:  DATABASECONNECTOR_JAR_FOLDER = 'c:/temp/jdbcDrivers'
#   SQL Server password in ~/.Renviron:  OMOP_SQL_PASSWORD = '...'   (or typed when asked)
#   SQL Server instance and login in ~/.Renviron (optional):
#     OMOP_SQL_SERVER = 'localhost'   OMOP_SQL_USER = '<sql-login>'   (defaults: localhost, sa)
#   In SSMS, for each of omop_1, omop_2, omop_3 (DQD looks for these tables; they stay empty):
#     IF NOT EXISTS (SELECT 1 FROM sys.schemas WHERE name = 'results') EXEC('CREATE SCHEMA results');
#     CREATE TABLE results.COHORT (cohort_definition_id int NOT NULL, subject_id int NOT NULL,
#       cohort_start_date date NOT NULL, cohort_end_date date NOT NULL);
#     CREATE TABLE results.COHORT_DEFINITION (cohort_definition_id int NOT NULL,
#       cohort_definition_name varchar(255) NOT NULL, cohort_definition_description varchar(MAX) NULL,
#       definition_type_concept_id int NOT NULL, cohort_definition_syntax varchar(MAX) NULL,
#       subject_concept_id int NOT NULL, cohort_initiation_date date NULL);

library(DatabaseConnector)
library(Achilles)
library(DataQualityDashboard)
library(DashboardExport)
library(CdmOnboarding)

sqlPassword <- Sys.getenv("OMOP_SQL_PASSWORD")
if (!nzchar(sqlPassword) && interactive()) sqlPassword <- rstudioapi::askForPassword("SQL Server password")
if (!nzchar(sqlPassword)) stop("Set OMOP_SQL_PASSWORD or run in RStudio.")

connectionDetails <- createConnectionDetails(
  dbms     = "sql server",
  server   = Sys.getenv("OMOP_SQL_SERVER", "localhost"),
  user     = Sys.getenv("OMOP_SQL_USER", "sa"),
  password = sqlPassword
)
conn <- connect(connectionDetails); disconnect(conn)   # fail early if the server is not reachable

outputFolder <- "results"
dbList <- list(
  omop_1 = "omop_1 - Healthcare EHR",
  omop_2 = "omop_2 - Synthea",
  omop_3 = "omop_3 - Gov Health (Lithuania)"
)
for (db in names(dbList)) dir.create(file.path(outputFolder, db), showWarnings = FALSE, recursive = TRUE)

status <- list()
step <- function(name, db, expr) {
  # one failing database does not stop the others
  if (requireNamespace("ParallelLogger", quietly = TRUE)) ParallelLogger::clearLoggers()
  ok <- tryCatch({ force(expr); TRUE }, error = function(e) { message(name, " failed on ", db, ": ", conditionMessage(e)); FALSE })
  status[[paste(name, db)]] <<- data.frame(step = name, db = db, ok = ok)
}

for (db in names(dbList)) {
  cdm <- paste0(db, ".dbo"); res <- paste0(db, ".results"); out <- file.path(outputFolder, db)

  step("Achilles", db, achilles(
    connectionDetails = connectionDetails, cdmDatabaseSchema = cdm, resultsDatabaseSchema = res,
    vocabDatabaseSchema = cdm, cdmVersion = "5.4", sourceName = dbList[[db]], createTable = TRUE, numThreads = 1))

  step("DashboardExport", db, dashboardExport(
    connectionDetails = connectionDetails, cdmDatabaseSchema = cdm, resultsDatabaseSchema = res,
    outputFolder = out, databaseId = db, smallCellCount = 5))

  step("DQD", db, executeDqChecks(
    connectionDetails = connectionDetails, cdmDatabaseSchema = cdm, vocabDatabaseSchema = cdm,
    resultsDatabaseSchema = res, cdmSourceName = dbList[[db]], cdmVersion = "5.4",
    outputFolder = out, outputFile = paste0(db, "_dqdResults.json"), writeToTable = TRUE))

  # WebAPI checks need ATLAS; performance checks are not needed and ask an interactive question
  step("CdmOnboarding", db, cdmOnboarding(
    connectionDetails = connectionDetails, cdmSchema = cdm, resultsSchema = res,
    databaseId = db, databaseName = dbList[[db]],
    databaseDescription = paste("OMOP CDM 5.4 instance for", dbList[[db]]),
    runWebAPIChecks = FALSE, runPerformanceChecks = FALSE, smallCellCount = 5,
    outputFolder = out, dqdJsonPath = file.path(out, paste0(db, "_dqdResults.json"))))
}

print(do.call(rbind, status), row.names = FALSE)
writeLines(capture.output(sessionInfo()), file.path(outputFolder, "sessionInfo.txt"))

# View one dashboard at a time (the Shiny app blocks the console until stopped):
# viewDqDashboard(normalizePath("results/omop_1/omop_1_dqdResults.json"))
