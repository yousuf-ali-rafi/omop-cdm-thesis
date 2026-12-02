# =====================================================================
# 03_make_faulty.R  -  one copy of eunomia_clean per error type and level.
#   level "high": rows with id % 10  = k  (about 10%)
#   level "low" : rows with id % 200 = k  (about 0.5%)
# Selection is deterministic (no random numbers) and reproducible.
# E6 needs a visit whose previous visit of the same person is multi-day (the rule
# applies only between multi-day visits); only some visits qualify, so E6 takes
# the first round(n_visits / mod) qualifying visits (all of them if fewer),
# ordered by id % mod, id (same share of the table as the other errors).
# Every changed row is recorded in <db>.dbo.injected_rows (ground truth).
# Run all:          source("03_make_faulty.R")
# Run a subset:     onlyErrors <- c("E8","E9"); onlyLevels <- "low"; source("03_make_faulty.R")
# =====================================================================
source("00_config.R")
conn <- DatabaseConnector::connect(connectionDetails)

# origin = processing step that caused the error (defined before evaluation):
#   ETL = structural/temporal transformation; Mapping = concept assignment;
#   Source = invalid value already in the source; Vocabulary = no standard mapping exists
errors <- data.frame(
  id     = errorIds,
  origin = c("ETL","ETL","Mapping","Mapping","Mapping","ETL","ETL","Source","Vocabulary","ETL"),
  description = c("Empty date converted to 1900-01-01 (condition start date)",
                  "Two-digit year read as next century (year of birth +100)",
                  "Concept of the wrong domain (Drug) assigned in CONDITION_OCCURRENCE",
                  "Valid standard Condition concept that is not the official 'Maps to' target (wrong meaning)",
                  "Mapping available but concept set to 0 (missed mapping)",
                  "Overlapping multi-day visits of one person",
                  "Drug exposure dated after the end of the person's observation period",
                  "Invalid source code (not in any vocabulary), concept 0",
                  "Valid source code without any standard 'Maps to' target, concept 0",
                  "Emergency room visit lasting 10 days"))
write.csv(errors, file.path(resultsDir, "03_error_types.csv"), row.names = FALSE)

resolvableCond <- "(EXISTS (SELECT 1 FROM @vocab.concept_relationship cr
     WHERE cr.relationship_id = 'Maps to' AND cr.invalid_reason IS NULL
       AND cr.concept_id_1 = c.condition_source_concept_id AND c.condition_source_concept_id > 0))"

inject <- list(
E1 = "INSERT INTO @db.dbo.injected_rows SELECT 'E1','CONDITION_OCCURRENCE', condition_occurrence_id FROM @db.dbo.condition_occurrence WHERE condition_occurrence_id % @mod = 0;
UPDATE c SET condition_start_date = '1900-01-01', condition_start_datetime = '1900-01-01'
FROM @db.dbo.condition_occurrence c JOIN @db.dbo.injected_rows i ON i.row_id = c.condition_occurrence_id AND i.error_id = 'E1';",
E2 = "INSERT INTO @db.dbo.injected_rows SELECT 'E2','PERSON', person_id FROM @db.dbo.person WHERE person_id % @mod = 0;
UPDATE p SET year_of_birth = year_of_birth + 100, birth_datetime = DATEADD(year, 100, birth_datetime)
FROM @db.dbo.person p JOIN @db.dbo.injected_rows i ON i.row_id = p.person_id AND i.error_id = 'E2';",
E3 = "INSERT INTO @db.dbo.injected_rows SELECT 'E3','CONDITION_OCCURRENCE', condition_occurrence_id FROM @db.dbo.condition_occurrence WHERE condition_occurrence_id % @mod = 1;
UPDATE c SET condition_concept_id = 1125315  /* acetaminophen, Drug domain */
FROM @db.dbo.condition_occurrence c JOIN @db.dbo.injected_rows i ON i.row_id = c.condition_occurrence_id AND i.error_id = 'E3';",
E4 = paste0("INSERT INTO @db.dbo.injected_rows SELECT 'E4','CONDITION_OCCURRENCE', condition_occurrence_id FROM @db.dbo.condition_occurrence c
WHERE condition_occurrence_id % @mod = 2 AND condition_concept_id > 0 AND ", resolvableCond, ";
UPDATE c SET condition_concept_id = CASE WHEN c.condition_concept_id = 201820 THEN 316866 ELSE 201820 END /* diabetes mellitus / hypertensive disorder */
FROM @db.dbo.condition_occurrence c JOIN @db.dbo.injected_rows i ON i.row_id = c.condition_occurrence_id AND i.error_id = 'E4';"),
E5 = paste0("INSERT INTO @db.dbo.injected_rows SELECT 'E5','CONDITION_OCCURRENCE', condition_occurrence_id FROM @db.dbo.condition_occurrence c
WHERE condition_occurrence_id % @mod = 3 AND condition_concept_id > 0 AND ", resolvableCond, ";
UPDATE c SET condition_concept_id = 0
FROM @db.dbo.condition_occurrence c JOIN @db.dbo.injected_rows i ON i.row_id = c.condition_occurrence_id AND i.error_id = 'E5';"),
E6 = "WITH v AS (SELECT visit_occurrence_id,
   LAG(visit_start_date) OVER (PARTITION BY person_id ORDER BY visit_start_date, visit_occurrence_id) AS prev_start,
   LAG(visit_end_date)   OVER (PARTITION BY person_id ORDER BY visit_start_date, visit_occurrence_id) AS prev_end
 FROM @db.dbo.visit_occurrence),
c AS (SELECT visit_occurrence_id, prev_start, prev_end,
        ROW_NUMBER() OVER (ORDER BY visit_occurrence_id % @mod, visit_occurrence_id) AS rn
      FROM v WHERE prev_start IS NOT NULL AND prev_end > prev_start)
SELECT visit_occurrence_id, prev_start, prev_end INTO #e6 FROM c
WHERE rn <= (SELECT ROUND(COUNT(*) * 1.0 / @mod, 0) FROM @db.dbo.visit_occurrence);
INSERT INTO @db.dbo.injected_rows SELECT 'E6','VISIT_OCCURRENCE', visit_occurrence_id FROM #e6;
UPDATE vo SET visit_start_date = e.prev_start, visit_start_datetime = CAST(e.prev_start AS datetime),
              visit_end_date = DATEADD(day, 2, e.prev_end), visit_end_datetime = CAST(DATEADD(day, 2, e.prev_end) AS datetime)
FROM @db.dbo.visit_occurrence vo JOIN #e6 e ON e.visit_occurrence_id = vo.visit_occurrence_id;
DROP TABLE #e6;",
E7 = "INSERT INTO @db.dbo.injected_rows SELECT 'E7','DRUG_EXPOSURE', d.drug_exposure_id FROM @db.dbo.drug_exposure d
WHERE d.drug_exposure_id % @mod = 5 AND EXISTS (SELECT 1 FROM @db.dbo.observation_period op WHERE op.person_id = d.person_id);
UPDATE d SET drug_exposure_start_date = DATEADD(day, 30, op.max_end), drug_exposure_start_datetime = CAST(DATEADD(day, 30, op.max_end) AS datetime),
             drug_exposure_end_date = DATEADD(day, 31, op.max_end), drug_exposure_end_datetime = CAST(DATEADD(day, 31, op.max_end) AS datetime),
             verbatim_end_date = CASE WHEN d.verbatim_end_date IS NULL THEN NULL ELSE DATEADD(day, 31, op.max_end) END
FROM @db.dbo.drug_exposure d JOIN @db.dbo.injected_rows i ON i.row_id = d.drug_exposure_id AND i.error_id = 'E7'
JOIN (SELECT person_id, MAX(observation_period_end_date) AS max_end FROM @db.dbo.observation_period GROUP BY person_id) op ON op.person_id = d.person_id;",
E8 = "INSERT INTO @db.dbo.injected_rows SELECT 'E8','CONDITION_OCCURRENCE', condition_occurrence_id FROM @db.dbo.condition_occurrence WHERE condition_occurrence_id % @mod = 6;
UPDATE c SET condition_source_value = CONCAT('INVALID', c.condition_occurrence_id), condition_source_concept_id = 0, condition_concept_id = 0
FROM @db.dbo.condition_occurrence c JOIN @db.dbo.injected_rows i ON i.row_id = c.condition_occurrence_id AND i.error_id = 'E8';",
E9 = "SELECT TOP 1 sc.concept_id, sc.concept_code INTO #e9 FROM @vocab.concept sc
WHERE sc.vocabulary_id = 'SNOMED' AND sc.domain_id = 'Condition' AND sc.standard_concept IS NULL
  AND NOT EXISTS (SELECT 1 FROM @vocab.concept_relationship cr WHERE cr.concept_id_1 = sc.concept_id
                  AND cr.relationship_id = 'Maps to' AND cr.invalid_reason IS NULL)
ORDER BY sc.concept_id;
INSERT INTO @db.dbo.injected_rows SELECT 'E9','CONDITION_OCCURRENCE', condition_occurrence_id FROM @db.dbo.condition_occurrence WHERE condition_occurrence_id % @mod = 7;
UPDATE c SET condition_source_concept_id = x.concept_id, condition_source_value = x.concept_code, condition_concept_id = 0
FROM @db.dbo.condition_occurrence c JOIN @db.dbo.injected_rows i ON i.row_id = c.condition_occurrence_id AND i.error_id = 'E9'
CROSS JOIN #e9 x;
DROP TABLE #e9;",
E10 = "INSERT INTO @db.dbo.injected_rows SELECT 'E10','VISIT_OCCURRENCE', visit_occurrence_id FROM @db.dbo.visit_occurrence WHERE visit_occurrence_id % @mod = 8;
UPDATE v SET visit_concept_id = 9203, visit_end_date = DATEADD(day, 10, v.visit_start_date),
             visit_end_datetime = CAST(DATEADD(day, 10, v.visit_start_date) AS datetime)
FROM @db.dbo.visit_occurrence v JOIN @db.dbo.injected_rows i ON i.row_id = v.visit_occurrence_id AND i.error_id = 'E10';"
)

tables <- sqlQuery(conn, "SELECT t.name FROM @db.sys.tables t JOIN @db.sys.partitions p ON p.object_id = t.object_id AND p.index_id IN (0,1)
  GROUP BY t.name HAVING SUM(p.rows) > 0;", db = cleanDb)$name

if (!exists("onlyErrors")) onlyErrors <- errorIds
if (!exists("onlyLevels")) onlyLevels <- names(injLevels)
gt <- list()
for (lv in onlyLevels) for (e in intersect(errorIds, onlyErrors)) {
  db <- faultyDb(e, lv); logLine("building", db)
  recreateDb(conn, db)
  CommonDataModel::executeDdl(connectionDetails, cdmVersion = "5.4", cdmDatabaseSchema = paste0(db, ".dbo"),
                              executeDdl = TRUE, executePrimaryKey = TRUE, executeForeignKey = FALSE)
  for (t in tables) sqlRun(conn, "INSERT INTO @db.dbo.@tbl SELECT * FROM @srcdb.dbo.@tbl;", db = db, srcdb = cleanDb, tbl = t)
  sqlRun(conn, "UPDATE @db.dbo.cdm_source SET cdm_source_name = 'Eunomia GiBleed (@errid @lvl)', cdm_source_abbreviation = '@db';",
         db = db, errid = e, lvl = lv)
  sqlRun(conn, "CREATE TABLE @db.dbo.injected_rows (error_id VARCHAR(5), cdm_table VARCHAR(50), row_id BIGINT);", db = db)
  sqlRun(conn, inject[[e]], db = db, vocab = vocabSchema, mod = injLevels[[lv]])
  n <- sqlQuery(conn, "SELECT error_id, cdm_table, COUNT(*) AS n_injected FROM @db.dbo.injected_rows GROUP BY error_id, cdm_table;", db = db)
  if (nrow(n) == 0) { logLine("WARNING:", db, "inserted 0 rows"); n <- data.frame(error_id = e, cdm_table = NA, n_injected = 0) }
  tot <- if (is.na(n$cdm_table[1])) NA else sqlQuery(conn, "SELECT COUNT(*) AS n FROM @db.dbo.@tbl;", db = db, tbl = tolower(n$cdm_table[1]))$n
  n$n_table_rows <- tot; n$pct <- round(100 * n$n_injected / tot, 2); n$level <- lv; n$database <- db
  print(n); gt[[db]] <- n
}
gt <- merge(do.call(rbind, gt), errors, by.x = "error_id", by.y = "id")
gtFile <- file.path(resultsDir, "03_ground_truth.csv")
if (file.exists(gtFile)) {
  old <- read.csv(gtFile)
  if (!"level" %in% names(old)) old$level <- "high"
  old <- old[!old$database %in% gt$database, intersect(names(gt), names(old))]
  for (m in setdiff(names(gt), names(old))) old[[m]] <- NA
  gt <- rbind(old[, names(gt)], gt)
}
gt <- gt[order(gt$level, as.integer(sub("E", "", gt$error_id))), ]
write.csv(gt, gtFile, row.names = FALSE)
DatabaseConnector::disconnect(conn)
rm(onlyErrors, onlyLevels)
logLine("DONE: faulty databases ready")
