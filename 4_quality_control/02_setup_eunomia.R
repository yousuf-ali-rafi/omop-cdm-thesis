# =====================================================================
# 02_setup_eunomia.R  -  build eunomia_clean (CDM v5.4) in SQL Server
# from the OHDSI Eunomia "GiBleed" demo data. Vocabulary is NOT copied:
# all checks read it from vocabSchema (config_local.R), read-only.
# Needs internet once (Eunomia downloads GiBleed).
# If eunomia_clean already exists, steps 1-4 are skipped and only the
# sanity report (step 5) is written. To rebuild: rebuildClean <- TRUE
# =====================================================================
source("00_config.R")
conn <- DatabaseConnector::connect(connectionDetails)
build <- !dbExists(conn, cleanDb) || isTRUE(get0("rebuildClean"))
if (!build) logLine(cleanDb, "already exists - not rebuilt (set rebuildClean <- TRUE to rebuild)")
if (build) {

  # --- 1. read Eunomia (CDM v5.3, SQLite) ------------------------------
  euCd   <- Eunomia::getEunomiaConnectionDetails()
  euConn <- DatabaseConnector::connect(euCd)
  vocabTables <- c("concept","vocabulary","concept_ancestor","concept_relationship",
                   "concept_class","concept_synonym","relationship","domain",
                   "drug_strength","source_to_concept_map","cohort","cohort_definition",
                   "cohort_attribute","attribute_definition")
  euTables <- tolower(DatabaseConnector::getTableNames(euConn, databaseSchema = "main"))
  euTables <- setdiff(euTables, c(vocabTables, "cdm_source", "metadata", "concept_metadata", "concept_relationship_metadata"))
  logLine("Eunomia tables:", paste(euTables, collapse = ", "))

  # CDM v5.3 -> v5.4 column renames
  rename54 <- c(admitting_source_concept_id = "admitted_from_concept_id",
                admitting_source_value      = "admitted_from_source_value",
                discharge_to_concept_id     = "discharged_to_concept_id",
                discharge_to_source_value   = "discharged_to_source_value",
                visit_detail_parent_id      = "parent_visit_detail_id")

  fixDates <- function(df) {   # SQLite stores dates as numbers
    for (c in names(df)) {
      x <- df[[c]]
      if (grepl("_date$", c) && is.numeric(x)) {
        df[[c]] <- if (max(x, na.rm = TRUE) > 1e6) as.Date(as.POSIXct(x, origin = "1970-01-01", tz = "UTC"))
                   else as.Date(x, origin = "1970-01-01")
      }
      if (grepl("_datetime$", c) && is.numeric(x)) df[[c]] <- as.POSIXct(x, origin = "1970-01-01", tz = "UTC")
      if (grepl("_time$", c)) {                     # e.g. measurement_time is VARCHAR(10) in CDM v5.4
        num <- suppressWarnings(as.numeric(as.character(x)))   # Eunomia stores seconds, sometimes as text
        txt <- ifelse(is.na(num), substr(as.character(x), 1, 10),
                      format(as.POSIXct(num, origin = "1970-01-01", tz = "UTC"), "%H:%M:%S"))
        txt[is.na(x)] <- NA_character_
        df[[c]] <- txt
        logLine("  ", c, "converted to HH:MM:SS, example:", head(na.omit(txt), 1))
      }
    }
    df
  }

  # --- 2. create eunomia_clean with CDM v5.4 tables --------------------
  recreateDb(conn, cleanDb)
  CommonDataModel::executeDdl(connectionDetails, cdmVersion = "5.4",
                              cdmDatabaseSchema = paste0(cleanDb, ".dbo"),
                              executeDdl = TRUE, executePrimaryKey = TRUE, executeForeignKey = FALSE)

  # --- 3. copy each Eunomia table --------------------------------------
  for (t in euTables) {
    df <- DatabaseConnector::querySql(euConn, paste0("SELECT * FROM main.", t))
    names(df) <- tolower(names(df))
    if (nrow(df) == 0) next
    hit <- names(df) %in% names(rename54); names(df)[hit] <- rename54[names(df)[hit]]
    target <- tryCatch(tolower(names(DatabaseConnector::querySql(conn, paste0("SELECT TOP 0 * FROM ", cleanDb, ".dbo.", t, ";")))),
                       error = function(e) { logLine("  cannot read", t, ":", conditionMessage(e)); character(0) })
    if (length(target) == 0) { logLine("SKIP (not in CDM v5.4):", t); next }
    dropped <- setdiff(names(df), target)
    if (length(dropped) > 0) logLine("  ", t, "- columns not in v5.4 dropped:", paste(dropped, collapse = ", "))
    df <- fixDates(df[, intersect(names(df), target), drop = FALSE])
    DatabaseConnector::insertTable(conn, databaseSchema = paste0(cleanDb, ".dbo"), tableName = t,
                                   data = df, dropTableIfExists = FALSE, createTable = FALSE,
                                   tempTable = FALSE, progressBar = TRUE)
    logLine("loaded", t, nrow(df), "rows")
  }
  DatabaseConnector::disconnect(euConn)

  # --- 4. CDM_SOURCE row (required by DQD) ------------------------------
  sqlRun(conn, "DELETE FROM @db.dbo.cdm_source;
  INSERT INTO @db.dbo.cdm_source (cdm_source_name, cdm_source_abbreviation, cdm_holder, source_description,
    source_release_date, cdm_release_date, cdm_version, cdm_version_concept_id, vocabulary_version)
  SELECT 'Eunomia GiBleed (clean)', 'eunomia_clean', 'OHDSI (demo data)', 'Synthetic OHDSI Eunomia GiBleed dataset loaded into CDM v5.4',
    CAST(GETDATE() AS date), CAST(GETDATE() AS date), '5.4',
    COALESCE((SELECT TOP 1 concept_id FROM @vocab.concept WHERE vocabulary_id = 'CDM' AND concept_name LIKE '%5.4%'), 0), (SELECT vocabulary_version FROM @vocab.vocabulary WHERE vocabulary_id = 'None');",
    db = cleanDb, vocab = vocabSchema)
}

# --- 5. sanity report ---------------------------------------------------
counts <- sqlQuery(conn, "SELECT t.name AS cdm_table, SUM(p.rows) AS n_rows
  FROM @db.sys.tables t JOIN @db.sys.partitions p ON p.object_id = t.object_id AND p.index_id IN (0,1)
  GROUP BY t.name HAVING SUM(p.rows) > 0 ORDER BY t.name;", db = cleanDb)
print(counts)
write.csv(counts, file.path(resultsDir, "02_eunomia_clean_counts.csv"), row.names = FALSE)
# how many event rows have a source concept / source value that resolves in the vocabulary
src <- sqlQuery(conn, "SELECT 'condition' AS dom, COUNT(*) AS n,
  SUM(CASE WHEN t.condition_source_concept_id > 0 THEN 1 ELSE 0 END) AS with_source_concept,
  SUM(CASE WHEN c.concept_id IS NULL THEN 1 ELSE 0 END) AS concept_not_in_vocab
  FROM @db.dbo.condition_occurrence t LEFT JOIN @vocab.concept c ON c.concept_id = t.condition_concept_id
  UNION ALL
  SELECT 'drug', COUNT(*), SUM(CASE WHEN t.drug_source_concept_id > 0 THEN 1 ELSE 0 END),
  SUM(CASE WHEN c.concept_id IS NULL THEN 1 ELSE 0 END)
  FROM @db.dbo.drug_exposure t LEFT JOIN @vocab.concept c ON c.concept_id = t.drug_concept_id;",
  db = cleanDb, vocab = vocabSchema)
print(src)
write.csv(src, file.path(resultsDir, "02_eunomia_source_coverage.csv"), row.names = FALSE)
DatabaseConnector::disconnect(conn)
logLine("DONE: eunomia_clean ready")
