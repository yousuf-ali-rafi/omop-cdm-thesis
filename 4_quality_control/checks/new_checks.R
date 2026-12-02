# =====================================================================
# checks/new_checks.R  -  new checks N1-N8 and the origin rule (SQL Server dialect).
# runNewChecks(conn, cdm, vocab, codeLookup, keepPairs) -> one row per check x table
# meaningCheck(...)                                     -> N5 (pairs source x stored concept)
# originOfInjected(...) / originBreakdown(...)          -> origin rule (RQ4)
# Rule sources: OMOP CDM v5.4 specification, https://ohdsi.github.io/CommonDataModel/cdm54.html
# (exact quotes and rule types: coverage statement in 05_evaluate.R)
#   N1 VISIT_OCCURRENCE: "Multi-day visits must not overlap, i.e. share days other than
#      start and end days." Operationalised: two multi-day visits (end > start) of one person
#      overlap by more than a shared boundary day.
#   N2 events outside all observation periods of the person. Allowed by the specification,
#      but excluded from rate calculations (analysis-readiness warning, not a violation)
#   N3 *_concept_id equals a 'Maps to' target of the source concept (first of the two
#      options in the specification; a mismatch needs review)
#   N4 a source code with an available 'Maps to' target must not be stored with concept 0
#   N5 the stored concept must agree in meaning with the source concept
#      (same as, ancestor or descendant of a 'Maps to' target, or similar name/synonym).
#      Counted only for rows with a source concept. Rows with free-text source values are
#      compared by name as well, but only reported (basis = "free text, not counted"):
#      name similarity cannot judge brand names, abbreviations or local variable names.
#   N6 emergency room visits (9203) longer than 2 days. Specification: visit duration is
#      <1 day except Inpatient and Non-hospital institution Visits; 2-day tolerance from the
#      DQD vignette "Add a New Data Quality Check"
#   N7 concept 0 and the source value cannot be resolved to any vocabulary concept
#      (invalid code, local code or free text; origin Source)
#   N8 concept 0 because the source code has no standard 'Maps to' target (origin Vocabulary)
# Every check fails when it finds at least one violated row (threshold 0).
# =====================================================================
eventTables <- data.frame(
  tbl  = c("condition_occurrence","drug_exposure","procedure_occurrence","measurement","observation","visit_occurrence","device_exposure"),
  date = c("condition_start_date","drug_exposure_start_date","procedure_date","measurement_date","observation_date","visit_start_date","device_exposure_start_date"))
mappingTables <- data.frame(
  tbl  = c("condition_occurrence","drug_exposure","procedure_occurrence","measurement","observation","device_exposure"),
  id   = c("condition_occurrence_id","drug_exposure_id","procedure_occurrence_id","measurement_id","observation_id","device_exposure_id"),
  cid  = c("condition_concept_id","drug_concept_id","procedure_concept_id","measurement_concept_id","observation_concept_id","device_concept_id"),
  scid = c("condition_source_concept_id","drug_source_concept_id","procedure_source_concept_id","measurement_source_concept_id","observation_source_concept_id","device_source_concept_id"),
  sv   = c("condition_source_value","drug_source_value","procedure_source_value","measurement_source_value","observation_source_value","device_source_value"),
  voc  = c("'SNOMED','ICD10CM','ICD9CM','ICD10','Read'", "'RxNorm','RxNorm Extension','NDC','CVX'",
           "'SNOMED','CPT4','HCPCS','ICD10PCS','ICD9Proc'", "'LOINC','SNOMED'", "'SNOMED','LOINC'", "'SNOMED'"))

n1Sql <- "SELECT 'N1_visitOverlap' AS check_name, 'VISIT_OCCURRENCE' AS cdm_table,
  (SELECT COUNT(DISTINCT a.visit_occurrence_id) FROM @cdm.visit_occurrence a
     JOIN @cdm.visit_occurrence b ON a.person_id = b.person_id AND a.visit_occurrence_id <> b.visit_occurrence_id
      AND a.visit_start_date < b.visit_end_date AND b.visit_start_date < a.visit_end_date
    WHERE a.visit_end_date > a.visit_start_date AND b.visit_end_date > b.visit_start_date) AS num_violated_rows,
  (SELECT COUNT(*) FROM @cdm.visit_occurrence) AS num_denominator_rows;"

n2Sql <- function(tbl, date) sprintf(
"SELECT 'N2_eventOutsideObservationPeriod' AS check_name, '%s' AS cdm_table,
  (SELECT COUNT(*) FROM @cdm.%s t WHERE NOT EXISTS (SELECT 1 FROM @cdm.observation_period op
     WHERE op.person_id = t.person_id
       AND t.%s BETWEEN op.observation_period_start_date AND op.observation_period_end_date)) AS num_violated_rows,
  (SELECT COUNT(*) FROM @cdm.%s) AS num_denominator_rows;", toupper(tbl), tbl, date, tbl)

n6Sql <- "SELECT 'N6_erVisitLength' AS check_name, 'VISIT_OCCURRENCE' AS cdm_table,
  (SELECT COUNT(*) FROM @cdm.visit_occurrence WHERE visit_concept_id = 9203
     AND DATEDIFF(day, visit_start_date, visit_end_date) > 2) AS num_violated_rows,
  (SELECT COUNT(*) FROM @cdm.visit_occurrence WHERE visit_concept_id = 9203) AS num_denominator_rows;"

# candidate source concepts: the stored source concept, or (if codeLookup) the code in *_source_value
srcCte <- function(r, codeLookup = TRUE) {
  lookup <- if (codeLookup) sprintf("
  UNION
  SELECT t.%2$s, t.%3$s, sc.concept_id FROM @cdm.%1$s t
    JOIN @vocab.concept sc ON sc.concept_code = t.%5$s AND sc.vocabulary_id IN (%6$s)
   WHERE t.%4$s IS NULL OR t.%4$s = 0", r$tbl, r$id, r$cid, r$scid, r$sv, r$voc) else ""
  sprintf(
"WITH src AS (
  SELECT t.%2$s AS id, t.%3$s AS cid, t.%4$s AS scid FROM @cdm.%1$s t WHERE t.%4$s > 0%5$s),
mapped AS (
  SELECT DISTINCT s.id, s.cid, s.scid, cr.concept_id_2 AS target FROM src s
    JOIN @vocab.concept_relationship cr ON cr.concept_id_1 = s.scid
     AND cr.relationship_id = 'Maps to' AND cr.invalid_reason IS NULL)", r$tbl, r$id, r$cid, r$scid, lookup)
}

n3Sql <- function(r, cl) paste0(srcCte(r, cl), sprintf(
"\nSELECT 'N3_mapsToConsistency' AS check_name, '%s' AS cdm_table,
  (SELECT COUNT(*) FROM (SELECT id FROM mapped WHERE cid <> 0 GROUP BY id
     HAVING SUM(CASE WHEN target = cid THEN 1 ELSE 0 END) = 0) x) AS num_violated_rows,
  (SELECT COUNT(DISTINCT id) FROM mapped WHERE cid <> 0) AS num_denominator_rows;", toupper(r$tbl)))

n4Sql <- function(r, cl) paste0(srcCte(r, cl), sprintf(
"\nSELECT 'N4_missedMapping' AS check_name, '%s' AS cdm_table,
  (SELECT COUNT(DISTINCT id) FROM mapped WHERE cid = 0) AS num_violated_rows,
  (SELECT COUNT(*) FROM @cdm.%s WHERE %s = 0) AS num_denominator_rows;", toupper(r$tbl), r$tbl, r$cid))

# ---- N5: meaning (distinct pairs source concept x stored concept) -------------
n5PairsSql <- function(r, cl) paste0(srcCte(r, cl), "
, pairs AS (SELECT s.scid, s.cid, COUNT(DISTINCT s.id) AS n_rows FROM src s WHERE s.cid <> 0 GROUP BY s.scid, s.cid)
SELECT p.scid, p.cid, p.n_rows, sc.concept_name AS source_name, c.concept_name AS stored_name,
  (SELECT TOP 1 c2.concept_name FROM @vocab.concept_relationship cr2 JOIN @vocab.concept c2 ON c2.concept_id = cr2.concept_id_2
    WHERE cr2.concept_id_1 = p.scid AND cr2.relationship_id = 'Maps to' AND cr2.invalid_reason IS NULL) AS target_name,
  CASE WHEN EXISTS (SELECT 1 FROM @vocab.concept_relationship cr
        WHERE cr.concept_id_1 = p.scid AND cr.relationship_id = 'Maps to' AND cr.invalid_reason IS NULL
          AND (cr.concept_id_2 = p.cid
               OR EXISTS (SELECT 1 FROM @vocab.concept_ancestor ca WHERE ca.ancestor_concept_id = cr.concept_id_2 AND ca.descendant_concept_id = p.cid)
               OR EXISTS (SELECT 1 FROM @vocab.concept_ancestor ca WHERE ca.ancestor_concept_id = p.cid AND ca.descendant_concept_id = cr.concept_id_2)))
       THEN 1 ELSE 0 END AS related
FROM pairs p JOIN @vocab.concept sc ON sc.concept_id = p.scid JOIN @vocab.concept c ON c.concept_id = p.cid;")
# free text (no source concept, source value is not a code): compare text with stored concept name
n5TextSql <- function(r) sprintf(
"SELECT t.%4$s AS source_name, t.%2$s AS cid, COUNT(*) AS n_rows, c.concept_name AS stored_name
FROM @cdm.%1$s t JOIN @vocab.concept c ON c.concept_id = t.%2$s
WHERE t.%2$s <> 0 AND (t.%3$s IS NULL OR t.%3$s = 0) AND t.%4$s IS NOT NULL
  AND NOT EXISTS (SELECT 1 FROM @vocab.concept sc WHERE sc.concept_code = t.%4$s AND sc.vocabulary_id IN (%5$s))
GROUP BY t.%4$s, t.%2$s, c.concept_name;", r$tbl, r$cid, r$scid, r$sv, r$voc)

stopw <- c("the","and","for","with","without","of","in","on","to","by","or","not","nos","unspecified","other","finding","disorder","procedure")
toks <- function(x) { w <- strsplit(gsub("[^a-z0-9 ]", " ", tolower(x)), " +")[[1]]; unique(w[nchar(w) >= 3 & !w %in% stopw]) }
jacc <- function(a, b) { A <- toks(a); B <- toks(b); if (!length(A) || !length(B)) return(0); length(intersect(A, B)) / length(union(A, B)) }
simThreshold <- 0.25

meaningCheck <- function(conn, cdm, vocab, r, cl) {
  p <- sqlQuery(conn, n5PairsSql(r, cl), cdm = cdm, vocab = vocab)
  txt <- sqlQuery(conn, n5TextSql(r), cdm = cdm, vocab = vocab)
  if (nrow(p)) p$basis <- "source concept"
  if (nrow(txt)) { txt$scid <- NA; txt$target_name <- NA; txt$related <- 0; txt$basis <- "free text, not counted"
                   p <- if (nrow(p)) rbind(p, txt[, names(p)]) else txt[, c("scid","cid","n_rows","source_name","stored_name","target_name","related","basis")] }
  if (!nrow(p)) return(list(summary = data.frame(violated = 0, denominator = 0), pairs = p))
  syn <- sqlQuery(conn, paste0("SELECT DISTINCT s.concept_id, s.concept_synonym_name FROM @vocab.concept_synonym s WHERE s.concept_id IN (",
                               paste(unique(p$cid), collapse = ","), ");"), vocab = vocab)
  p$similarity <- mapply(function(sn, st, tn, cid) {
    names2 <- c(st, syn$concept_synonym_name[syn$concept_id == cid])
    max(sapply(names2, function(n) max(jacc(sn, n), if (!is.na(tn)) jacc(tn, n) else 0)))
  }, p$source_name, p$stored_name, p$target_name, p$cid)
  p$meaning_mismatch <- as.integer(p$related == 0 & p$similarity < simThreshold)
  cnt <- p$basis == "source concept"
  list(summary = data.frame(violated = sum(p$n_rows[cnt & p$meaning_mismatch == 1]), denominator = sum(p$n_rows[cnt])), pairs = p)
}

allCheckSql <- function(cl = TRUE) {
  s <- c(n1Sql, unname(mapply(n2Sql, eventTables$tbl, eventTables$date)), n6Sql)
  for (i in seq_len(nrow(mappingTables))) { r <- mappingTables[i, ]; s <- c(s, n3Sql(r, cl), n4Sql(r, cl), n78Sql(r, cl), n5PairsSql(r, cl), n5TextSql(r)) }
  s
}

runNewChecks <- function(conn, cdm, vocab, codeLookup = TRUE, keepPairs = FALSE) {
  secs <- function(t0) round(as.numeric(difftime(Sys.time(), t0, units = "secs")), 1)
  sqls <- c(n1Sql, unname(mapply(n2Sql, eventTables$tbl, eventTables$date)), n6Sql)
  for (i in seq_len(nrow(mappingTables))) { r <- mappingTables[i, ]; sqls <- c(sqls, n3Sql(r, codeLookup), n4Sql(r, codeLookup), n78Sql(r, codeLookup)) }
  out <- lapply(sqls, function(q) { t0 <- Sys.time(); d <- sqlQuery(conn, q, cdm = cdm, vocab = vocab); d$seconds <- secs(t0); d })
  pairs <- list()
  for (i in seq_len(nrow(mappingTables))) {
    r <- mappingTables[i, ]; t0 <- Sys.time()
    m <- meaningCheck(conn, cdm, vocab, r, codeLookup)
    out[[length(out) + 1]] <- data.frame(check_name = "N5_meaning", cdm_table = toupper(r$tbl), num_violated_rows = m$summary$violated,
                                         num_denominator_rows = m$summary$denominator, seconds = secs(t0))
    if (nrow(m$pairs)) pairs[[r$tbl]] <- cbind(cdm_table = toupper(r$tbl), m$pairs)
  }
  res <- do.call(rbind, lapply(out, function(d) d[, c("check_name","cdm_table","num_violated_rows","num_denominator_rows","seconds")]))
  res$pct_violated <- ifelse(res$num_denominator_rows > 0, round(100 * res$num_violated_rows / res$num_denominator_rows, 3), 0)
  res$failed <- as.integer(res$num_violated_rows > 0)   # threshold 0
  if (keepPairs) attr(res, "pairs") <- if (length(pairs)) do.call(rbind, pairs) else data.frame()
  res
}

# ---- RQ4: origin of a row with a concept problem --------------------------------
# Source     = source concept/code missing or not in the vocabulary
# Vocabulary = source resolves, but has no valid 'Maps to' target
# Mapping    = source has a 'Maps to' target, stored concept is not one of them (incl. 0)
# Consistent = stored concept equals a 'Maps to' target
# Not assessable = a concept is stored, but there is no resolvable source to compare it with
# Set-based (joins only, no per-row subqueries), so it stays fast on large tables.
# 'filter' restricts the rows of table t (e.g. "WHERE t.condition_concept_id = 0").
originSql <- function(r, cl, filter = "") {
  lookup <- if (cl) sprintf("
  UNION
  SELECT r.id, x.concept_id FROM rws r JOIN @vocab.concept x ON x.concept_code = r.sv AND x.vocabulary_id IN (%s)
   WHERE r.scid IS NULL OR r.scid = 0", r$voc) else ""
  sprintf(
"WITH rws AS (SELECT t.%2$s AS id, t.%3$s AS cid, t.%4$s AS scid, t.%5$s AS sv FROM @cdm.%1$s t %6$s),
cand AS (SELECT r.id, r.scid AS c FROM rws r WHERE r.scid > 0%7$s),
valid AS (SELECT DISTINCT cand.id, cand.c FROM cand JOIN @vocab.concept x ON x.concept_id = cand.c),
mt AS (SELECT DISTINCT v.id, cr.concept_id_2 AS target FROM valid v
  JOIN @vocab.concept_relationship cr ON cr.concept_id_1 = v.c AND cr.relationship_id = 'Maps to' AND cr.invalid_reason IS NULL),
o AS (SELECT r.id, CASE WHEN vi.id IS NULL AND r.cid <> 0 THEN 'Not assessable' WHEN vi.id IS NULL THEN 'Source' WHEN ma.id IS NULL THEN 'Vocabulary'
                        WHEN mh.id IS NULL THEN 'Mapping' ELSE 'Consistent' END AS origin
  FROM rws r
  LEFT JOIN (SELECT DISTINCT id FROM valid) vi ON vi.id = r.id
  LEFT JOIN (SELECT DISTINCT id FROM mt) ma ON ma.id = r.id
  LEFT JOIN (SELECT DISTINCT mt.id FROM mt JOIN rws r2 ON r2.id = mt.id AND r2.cid = mt.target) mh ON mh.id = r.id)",
  r$tbl, r$id, r$cid, r$scid, r$sv, filter, lookup)
}
# origin of the injected rows of one error (evaluation of RQ4)
originOfInjected <- function(conn, db, vocab, tbl, errId, codeLookup = FALSE) {
  r <- mappingTables[mappingTables$tbl == tolower(tbl), ]
  if (!nrow(r)) return(data.frame(origin = "ETL (no source field for this rule)", n = NA))
  sqlQuery(conn, paste0(originSql(r, codeLookup, sprintf("JOIN @cdm.injected_rows i ON i.row_id = t.%s AND i.error_id = '@errid'", r$id)),
                        "\nSELECT origin, COUNT(*) AS n FROM o GROUP BY origin;"),
           cdm = paste0(db, ".dbo"), vocab = vocab, errid = errId)
}
# origin breakdown of all rows in a database (illustration)
originBreakdown <- function(conn, cdm, vocab, codeLookup = TRUE) {
  do.call(rbind, lapply(seq_len(nrow(mappingTables)), function(i) {
    r <- mappingTables[i, ]
    d <- sqlQuery(conn, paste0(originSql(r, codeLookup), "\nSELECT origin, COUNT(*) AS n FROM o GROUP BY origin;"),
                  cdm = cdm, vocab = vocab)
    if (nrow(d)) cbind(cdm_table = toupper(r$tbl), d) else NULL
  }))
}

# N7 / N8: concept-0 rows whose source cannot be resolved (N7, origin Source) or has no standard mapping (N8, origin Vocabulary)
n78Sql <- function(r, cl) paste0(originSql(r, cl, sprintf("WHERE t.%s = 0", r$cid)), sprintf(",
g AS (SELECT COALESCE(SUM(CASE WHEN origin = 'Source' THEN 1 ELSE 0 END), 0) AS n_src,
             COALESCE(SUM(CASE WHEN origin = 'Vocabulary' THEN 1 ELSE 0 END), 0) AS n_voc, COUNT(*) AS n FROM o)
SELECT v.check_name, '%s' AS cdm_table, v.num_violated_rows, g.n AS num_denominator_rows
FROM g CROSS APPLY (VALUES ('N7_unresolvedSource', g.n_src), ('N8_noStandardMapping', g.n_voc)) v(check_name, num_violated_rows);",
  toupper(r$tbl)))
