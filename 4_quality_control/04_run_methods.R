# =====================================================================
# 04_run_methods.R  -  Method 1 (DQD only) and the new checks on
# eunomia_clean and all faulty copies (10 errors x 2 levels = 20).
# Method 2 = Method 1 + new checks.
# Output: results/dqd/<db>.json, results/04_dqd_<db>.csv, results/04_new_<db>.csv,
#         results/04_n5pairs_<db>.csv, results/04_run_summary.csv
# Options before source(): onlyDbs <- c("eunomia_e8");  skipExistingDqd <- TRUE
# Code lookup in *_source_value is off: Eunomia stores a source concept in every
# condition and drug row (see results/02_eunomia_source_coverage.csv).
# =====================================================================
source("00_config.R"); source("checks/new_checks.R")
dbs <- c(cleanDb, allFaultyDbs)
if (exists("onlyDbs")) dbs <- onlyDbs
if (!exists("skipExistingDqd")) skipExistingDqd <- FALSE
dqdOut <- file.path(resultsDir, "dqd"); dir.create(dqdOut, showWarnings = FALSE)
writeLines(paste(allCheckSql(FALSE), collapse = "\n\n"), file.path(resultsDir, "04_new_checks_rendered.sql"))
sumFile <- file.path(resultsDir, "04_run_summary.csv")
saveTiming <- function(row) {   # written after every database, so an interrupted run keeps its times
  if (file.exists(sumFile)) {
    old <- read.csv(sumFile)
    if (is.na(row$dqd_seconds) && row$database %in% old$database)   # DQD skipped: keep earlier DQD time
      row$dqd_seconds <- old$dqd_seconds[old$database == row$database][1]
    row <- rbind(old[old$database != row$database, ], row)
  }
  write.csv(row, sumFile, row.names = FALSE)
}

for (db in dbs) {
  jf <- file.path(dqdOut, paste0(db, ".json")); tDqd <- NA
  if (!(skipExistingDqd && file.exists(jf))) {
    logLine("DQD on", db); t0 <- Sys.time()
    # DQD 2.8.9 still runs its deprecated checks by default (they are part of the results);
    # only its "DEPRECATION WARNING" notes are muted, all other warnings are shown
    withCallingHandlers(DataQualityDashboard::executeDqChecks(
      connectionDetails = connectionDetails, cdmDatabaseSchema = paste0(db, ".dbo"),
      resultsDatabaseSchema = paste0(db, ".dbo"), vocabDatabaseSchema = vocabSchema,
      cdmSourceName = db, cdmVersion = "5.4", numThreads = 1, outputFolder = dqdOut,
      outputFile = paste0(db, ".json"), writeToTable = FALSE, verboseMode = FALSE),
      warning = function(w) if (grepl("DEPRECATION WARNING", conditionMessage(w))) invokeRestart("muffleWarning"))
    tDqd <- as.numeric(difftime(Sys.time(), t0, units = "secs"))
  }
  res <- jsonlite::fromJSON(jf)$CheckResults
  keep <- intersect(c("checkId","checkName","checkLevel","cdmTableName","cdmFieldName","conceptId","unitConceptId",
                      "numViolatedRows","numDenominatorRows","pctViolatedRows","thresholdValue","failed","isError","notApplicable"), names(res))
  write.csv(res[, keep], file.path(resultsDir, paste0("04_dqd_", db, ".csv")), row.names = FALSE)

  logLine("new checks on", db)
  conn <- DatabaseConnector::connect(connectionDetails); t1 <- Sys.time()
  nc <- runNewChecks(conn, cdm = paste0(db, ".dbo"), vocab = vocabSchema, codeLookup = FALSE, keepPairs = TRUE)
  tNew <- as.numeric(difftime(Sys.time(), t1, units = "secs"))
  DatabaseConnector::disconnect(conn)
  write.csv(nc, file.path(resultsDir, paste0("04_new_", db, ".csv")), row.names = FALSE)
  write.csv(attr(nc, "pairs"), file.path(resultsDir, paste0("04_n5pairs_", db, ".csv")), row.names = FALSE)
  saveTiming(data.frame(database = db, dqd_seconds = round(tDqd), new_checks_seconds = round(tNew),
                        dqd_failed = sum(res$failed == 1, na.rm = TRUE), new_failed = sum(nc$failed, na.rm = TRUE)))
}
timing <- read.csv(sumFile); print(timing[timing$database %in% dbs, ], row.names = FALSE)
if (exists("onlyDbs")) rm(onlyDbs)
rm(skipExistingDqd)
logLine("DONE: methods run on", length(dbs), "databases")
