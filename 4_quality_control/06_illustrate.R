# =====================================================================
# 06_illustrate.R  -  new checks, origin breakdown and example rows on
# own OMOP CDM databases (myDbs in config_local.R).
# READ-ONLY: only SELECT statements. Results are illustrations, not evidence.
# Every finding is checked against its example rows before it is reported.
# Code lookup in *_source_value only for sources that use codes (codeLookup).
# Output (contains row-level data, not shared - see .gitignore):
#   results/06_new_checks_my_databases.csv, 06_origin_my_databases.csv,
#   06_n5pairs_<db>.csv, 06_examples.xlsx
# =====================================================================
source("00_config.R"); source("checks/new_checks.R")
conn <- DatabaseConnector::connect(connectionDetails)

# ---- 1. new checks and origin breakdown ---------------------------------------
res <- list(); ori <- list()
for (db in myDbs) {
  logLine("new checks on", db, "| code lookup:", codeLookup[[db]])
  r <- runNewChecks(conn, cdm = paste0(db, ".dbo"), vocab = paste0(db, ".dbo"), codeLookup = codeLookup[[db]], keepPairs = TRUE)
  write.csv(attr(r, "pairs"), file.path(resultsDir, paste0("06_n5pairs_", db, ".csv")), row.names = FALSE)
  res[[db]] <- cbind(database = db, r)
  ori[[db]] <- cbind(database = db, originBreakdown(conn, paste0(db, ".dbo"), paste0(db, ".dbo"), codeLookup[[db]]))
}
out <- do.call(rbind, res); org <- do.call(rbind, ori)
print(out[out$failed == 1, c("database","check_name","cdm_table","num_violated_rows","num_denominator_rows","pct_violated")], row.names = FALSE)
print(org[org$origin != "Consistent", ], row.names = FALSE)
write.csv(out, file.path(resultsDir, "06_new_checks_my_databases.csv"), row.names = FALSE)
write.csv(org, file.path(resultsDir, "06_origin_my_databases.csv"), row.names = FALSE)

# ---- 2. example rows behind each failed check N1-N4, N6-N8 ------------------------
mt <- function(tbl) mappingTables[mappingTables$tbl == tolower(tbl), ]
n1Examples <- function(db) sqlQuery(conn, "
SELECT TOP 50 a.person_id, a.visit_occurrence_id AS visit_a, a.visit_concept_id AS concept_a, a.visit_start_date AS start_a, a.visit_end_date AS end_a,
       b.visit_occurrence_id AS visit_b, b.visit_concept_id AS concept_b, b.visit_start_date AS start_b, b.visit_end_date AS end_b
FROM @cdm.visit_occurrence a JOIN @cdm.visit_occurrence b
  ON a.person_id = b.person_id AND a.visit_occurrence_id < b.visit_occurrence_id
 AND a.visit_start_date < b.visit_end_date AND b.visit_start_date < a.visit_end_date
WHERE a.visit_end_date > a.visit_start_date AND b.visit_end_date > b.visit_start_date
ORDER BY a.person_id;", cdm = paste0(db, ".dbo"))
n1Persons <- function(db) sqlQuery(conn, "
SELECT COUNT(DISTINCT a.person_id) AS persons_with_overlap,
       (SELECT COUNT(*) FROM @cdm.person) AS persons_total
FROM @cdm.visit_occurrence a JOIN @cdm.visit_occurrence b
  ON a.person_id = b.person_id AND a.visit_occurrence_id <> b.visit_occurrence_id
 AND a.visit_start_date < b.visit_end_date AND b.visit_start_date < a.visit_end_date
WHERE a.visit_end_date > a.visit_start_date AND b.visit_end_date > b.visit_start_date;", cdm = paste0(db, ".dbo"))
n2Examples <- function(db, tbl) {
  date <- eventTables$date[eventTables$tbl == tolower(tbl)]
  sqlQuery(conn, sprintf("
SELECT TOP 50 t.person_id, t.%1$s_id AS row_id, t.%2$s AS event_date,
       op.observation_period_start_date, op.observation_period_end_date,
       DATEDIFF(day, op.observation_period_end_date, t.%2$s) AS days_after_period_end
FROM @cdm.%1$s t LEFT JOIN @cdm.observation_period op ON op.person_id = t.person_id
WHERE NOT EXISTS (SELECT 1 FROM @cdm.observation_period o2 WHERE o2.person_id = t.person_id
                   AND t.%2$s BETWEEN o2.observation_period_start_date AND o2.observation_period_end_date)
ORDER BY t.person_id;", tolower(tbl), date), cdm = paste0(db, ".dbo"))
}
n3Examples <- function(db, tbl) {
  r <- mt(tbl)
  sql <- paste0(srcCte(r, codeLookup[[db]]), sprintf("
SELECT TOP 50 t.%2$s AS row_id, t.%3$s AS source_value, m.cid AS stored_concept_id, c1.concept_name AS stored_concept_name,
       c1.domain_id AS stored_domain, m.target AS maps_to_concept_id, c2.concept_name AS maps_to_concept_name
FROM mapped m JOIN @cdm.%1$s t ON t.%2$s = m.id
LEFT JOIN @vocab.concept c1 ON c1.concept_id = m.cid
LEFT JOIN @vocab.concept c2 ON c2.concept_id = m.target
WHERE m.cid <> 0 AND m.id IN (SELECT id FROM mapped GROUP BY id HAVING SUM(CASE WHEN target = cid THEN 1 ELSE 0 END) = 0)
ORDER BY t.%2$s;", r$tbl, r$id, r$sv))
  sqlQuery(conn, sql, cdm = paste0(db, ".dbo"), vocab = paste0(db, ".dbo"))
}
n4Examples <- function(db, tbl) {
  r <- mt(tbl)
  sql <- paste0(srcCte(r, codeLookup[[db]]), sprintf("
SELECT t.%3$s AS source_value, m.target AS available_concept_id, c2.concept_name AS available_concept_name,
       c2.domain_id AS available_domain, COUNT(DISTINCT m.id) AS n_rows
FROM mapped m JOIN @cdm.%1$s t ON t.%2$s = m.id
LEFT JOIN @vocab.concept c2 ON c2.concept_id = m.target
WHERE m.cid = 0
GROUP BY t.%3$s, m.target, c2.concept_name, c2.domain_id ORDER BY n_rows DESC;", r$tbl, r$id, r$sv))
  sqlQuery(conn, sql, cdm = paste0(db, ".dbo"), vocab = paste0(db, ".dbo"))
}

n6Examples <- function(db) sqlQuery(conn, "
SELECT TOP 50 person_id, visit_occurrence_id, visit_concept_id, visit_start_date, visit_end_date,
       DATEDIFF(day, visit_start_date, visit_end_date) AS days, visit_source_value
FROM @cdm.visit_occurrence WHERE visit_concept_id = 9203 AND DATEDIFF(day, visit_start_date, visit_end_date) > 2
ORDER BY days DESC;", cdm = paste0(db, ".dbo"))
n78Examples <- function(db, tbl, origin) {   # most frequent source values behind N7 (Source) / N8 (Vocabulary)
  r <- mt(tbl)
  sqlQuery(conn, paste0(originSql(r, codeLookup[[db]], sprintf("WHERE t.%s = 0", r$cid)), sprintf("
SELECT TOP 50 r.sv AS source_value, r.scid AS source_concept_id, COUNT(*) AS n_rows
FROM o JOIN rws r ON r.id = o.id WHERE o.origin = '%s'
GROUP BY r.sv, r.scid ORDER BY n_rows DESC;", origin)), cdm = paste0(db, ".dbo"), vocab = paste0(db, ".dbo"))
}

ex <- list()
fails <- out[out$failed == 1 & grepl("^N[1-46-8]_", out$check_name), ]
for (i in seq_len(nrow(fails))) {
  db <- fails$database[i]; chk <- substr(fails$check_name[i], 1, 2); tbl <- tolower(fails$cdm_table[i])
  sheet <- substr(paste(db, chk, sub("_occurrence|_exposure", "", tbl), sep = "_"), 1, 31)
  ex[[sheet]] <- switch(chk, N1 = n1Examples(db), N2 = n2Examples(db, tbl), N3 = n3Examples(db, tbl), N4 = n4Examples(db, tbl),
                        N6 = n6Examples(db), N7 = n78Examples(db, tbl, "Source"), N8 = n78Examples(db, tbl, "Vocabulary"))
  if (chk == "N1") ex[[paste0(db, "_N1_persons")]] <- n1Persons(db)
}
DatabaseConnector::disconnect(conn)
for (n in names(ex)) { cat("\n==", n, "(", nrow(ex[[n]]), "rows )\n"); print(head(ex[[n]], 5)) }
if (length(ex)) writexl::write_xlsx(ex, file.path(resultsDir, "06_examples.xlsx"))
logLine("DONE: results/06_*")
