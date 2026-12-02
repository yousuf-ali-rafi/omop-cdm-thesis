# =====================================================================
# 05_evaluate.R  -  RQ3-RQ5: compare Method 1 (DQD only) with Method 2 (DQD + new checks)
# Detection: a check fails on the faulty database AND reports more violated rows than on eunomia_clean.
# Level: direct = check tests the rule the error violates; partial = check flags the symptom only;
#        indirect = side effect; not detected.
# False alarms: checks already failing on eunomia_clean.
# DQD threshold sensitivity: DQD failure re-computed with thresholds x0 (any violation), x0.5, x1, x2, x3.
# Origin (RQ4): origin rule applied to the inserted rows, compared with the known origin.
# Output: results/05_evaluation.xlsx
# =====================================================================
source("00_config.R"); source("checks/new_checks.R")
gt <- read.csv(file.path(resultsDir, "03_ground_truth.csv"))
rdD <- function(db) { d <- read.csv(file.path(resultsDir, paste0("04_dqd_", db, ".csv")))
  if (!"isError" %in% names(d)) d$isError <- 0; d <- d[!(d$isError %in% 1), ]
  if (!"thresholdValue" %in% names(d)) stop("thresholdValue missing in 04_dqd_", db, ".csv - re-run 04_run_methods.R")
  d$thresholdValue[is.na(d$thresholdValue)] <- 0; d$num <- d$numViolatedRows; d }
rdN <- function(db) { d <- read.csv(file.path(resultsDir, paste0("04_new_", db, ".csv"))); d$num <- d$num_violated_rows; d }
dC <- rdD(cleanDb); nC <- rdN(cleanDb)
keyD <- function(d) paste(d$checkName, d$cdmTableName, d$cdmFieldName, d$conceptId, d$unitConceptId, sep = "|")
keyN <- function(d) paste(d$check_name, d$cdm_table, sep = "|")
firing <- function(f, c, key, failedCol = "failed") {
  base <- setNames(c$num, key(c)); b <- base[key(f)]; b[is.na(b)] <- 0
  f[f[[failedCol]] %in% c(1, TRUE) & f$num > b, ]
}
directDqd  <- list(E1 = "plausibleValueLow", E2 = "plausibleValueHigh", E3 = "fkDomain")
partialDqd <- list(E5 = "standardConceptRecordCompleteness", E8 = c("standardConceptRecordCompleteness","sourceConceptRecordCompleteness"),
                   E9 = "standardConceptRecordCompleteness")
directNew  <- list(E3 = "N3_mapsToConsistency", E4 = c("N3_mapsToConsistency","N5_meaning"), E5 = "N4_missedMapping",
                   E6 = "N1_visitOverlap", E7 = "N2_eventOutsideObservationPeriod", E8 = "N7_unresolvedSource",
                   E9 = "N8_noStandardMapping", E10 = "N6_erVisitLength")
lvl <- function(fired, direct, partial = character(0)) {
  if (!length(fired)) return("not detected")
  if (any(fired %in% direct)) return("direct")
  if (any(fired %in% partial)) return("partial")
  "indirect (side effect)"
}
g <- function(l, e) if (is.null(l[[e]])) character(0) else l[[e]]

rows <- list(); fired <- list(); sens <- list()
for (i in seq_len(nrow(gt))) {
  e <- gt$error_id[i]; db <- gt$database[i]
  dF <- rdD(db); nF <- rdN(db)
  fd <- firing(dF, dC, keyD); fn <- firing(nF, nC, keyN)
  l1 <- lvl(fd$checkName, g(directDqd, e), g(partialDqd, e)); ln <- lvl(fn$check_name, g(directNew, e))
  rows[[db]] <- data.frame(error_id = e, level = gt$level[i], description = gt$description[i], origin = gt$origin[i],
    rows_inserted = gt$n_injected[i], pct_of_table = gt$pct[i],
    method1_DQD = l1, new_checks = ln,
    method2_DQD_plus_new = if (l1 == "direct" || ln == "direct") "direct" else if (l1 != "not detected" || ln != "not detected") "partial or indirect" else "not detected",
    dqd_checks_fired = paste(unique(paste(fd$checkName, fd$cdmTableName, fd$cdmFieldName, sep = ":")), collapse = "; "),
    new_checks_fired = paste(unique(paste(fn$check_name, fn$cdm_table, sep = ":")), collapse = "; "))
  if (nrow(fd)) fired[[paste(db, "dqd")]] <- data.frame(error_id = e, level = gt$level[i], method = "DQD", check = fd$checkName,
                                                        table = fd$cdmTableName, field = fd$cdmFieldName, violated_rows = fd$numViolatedRows)
  if (nrow(fn)) fired[[paste(db, "new")]] <- data.frame(error_id = e, level = gt$level[i], method = "new", check = fn$check_name,
                                                        table = fn$cdm_table, field = "", violated_rows = fn$num_violated_rows)
  for (k in c(0, 0.5, 1, 2, 3)) {
    fk <- function(d) as.integer(if (k == 0) d$num > 0 else 100 * d$pctViolatedRows > k * d$thresholdValue)
    dF$fk <- fk(dF); dC$fk <- fk(dC)
    fdk <- firing(dF, dC, keyD, "fk")
    sens[[paste(db, k)]] <- data.frame(error_id = e, level = gt$level[i], threshold_multiplier = k,
      DQD_level = lvl(fdk$checkName, g(directDqd, e), g(partialDqd, e)), DQD_false_alarms_on_clean = sum(dC$fk))
  }
}
det <- do.call(rbind, rows)

# ---- RQ4 origin attribution on the inserted rows ----------------------------------
conn <- DatabaseConnector::connect(connectionDetails)
orig <- do.call(rbind, lapply(seq_len(nrow(gt)), function(i) {
  e <- gt$error_id[i]; db <- gt$database[i]
  isConcept <- e %in% c("E3","E4","E5","E8","E9")
  o <- if (isConcept) originOfInjected(conn, db, vocabSchema, gt$cdm_table[i], e)
       else data.frame(origin = "ETL", n = gt$n_injected[i])   # date/structure rules: no source value stored in CDM
  top <- o$origin[which.max(o$n)]
  data.frame(error_id = e, level = gt$level[i], true_origin = gt$origin[i],
             assigned_origin = top, rows_correct = sum(o$n[o$origin == gt$origin[i]]), rows_total = sum(o$n),
             pct_rows_correct = round(100 * sum(o$n[o$origin == gt$origin[i]]) / sum(o$n), 1),
             rule = if (isConcept) "source fields + vocabulary" else "default: ETL (no source value stored)",
             breakdown = paste(paste0(o$origin, "=", o$n), collapse = "; "))
}))
DatabaseConnector::disconnect(conn)

# ---- summaries -----------------------------------------------------------------------
summ <- do.call(rbind, lapply(names(injLevels), function(lv) {
  d <- det[det$level == lv, ]; o <- orig[orig$level == lv, ]; oc <- o[o$rule != "default: ETL (no source value stored)", ]
  data.frame(level = lv, error_types = nrow(d),
    DQD_detected_any = sum(d$method1_DQD != "not detected"), DQD_detected_direct = sum(d$method1_DQD == "direct"),
    Method2_detected_any = sum(d$method2_DQD_plus_new != "not detected"), Method2_detected_direct = sum(d$method2_DQD_plus_new == "direct"),
    origin_correct_concept_errors = paste0(sum(oc$assigned_origin == oc$true_origin), "/", nrow(oc)),
    origin_rows_correct_concept_errors_pct = round(100 * sum(oc$rows_correct) / sum(oc$rows_total), 1))
}))
fa <- data.frame(method = c("DQD only", "New checks"),
                 checks_failing_on_clean = c(sum(dC$failed %in% 1), sum(nC$failed %in% 1)),
                 checks_run = c(nrow(dC), nrow(nC)))
# coverage statement: each new check with its basis, quoted verbatim from the CDM v5.4
# specification files (CommonDataModel 1.1.0) or the DQD documentation
spec <- "https://ohdsi.github.io/CommonDataModel/cdm54.html"
coverage <- data.frame(
  new_check = c("N1","N2","N3","N4","N5","N6","N7","N8"),
  rule = c("Multi-day visits of one person do not overlap",
           "Events lie within an observation period of the person",
           "Stored concept equals a 'Maps to' target of the source concept",
           "A source code with a 'Maps to' target is not stored as concept 0",
           "Stored concept agrees in meaning with the source concept",
           "Emergency room visits last at most 2 days",
           "Concept 0: source value cannot be resolved in the vocabulary",
           "Concept 0: source code has no standard mapping"),
  rule_type = c("specification rule",
                "analysis-readiness warning (allowed by the specification)",
                "convention: first of two options in the specification; mismatch needs review",
                "specification rule (explicit for DRUG_EXPOSURE)",
                "specification rule, tested with a heuristic",
                "specification rule (<1 day) with the 2-day tolerance of the DQD example",
                "diagnostic: explains concept 0 (origin Source)",
                "diagnostic: explains concept 0 (origin Vocabulary)"),
  source = c("VISIT_OCCURRENCE, ETL conventions",
             "OBSERVATION_PERIOD, user guidance",
             "CONDITION_OCCURRENCE.condition_concept_id, ETL conventions (same text for drug, procedure, measurement, observation)",
             "DRUG_EXPOSURE.drug_concept_id, ETL conventions",
             "CONDITION_OCCURRENCE.condition_concept_id, ETL conventions",
             "VISIT_OCCURRENCE, user guidance; DQD vignette 'Add a New Data Quality Check'",
             "CONDITION_OCCURRENCE.condition_source_concept_id, ETL conventions",
             "DRUG_EXPOSURE.drug_concept_id, ETL conventions"),
  quote = c("Multi-day visits must not overlap, i.e. share days other than start and end days.",
            paste("Events may exist outside all of the time spans of the OBSERVATION_PERIOD records for a patient, however,",
                  "absence of an Event outside these time spans cannot be construed as evidence of absence of an Event.",
                  "Incidence or prevalence rates should only be calculated for the time of active OBSERVATION_PERIOD records."),
            "The concept id should be derived either from mapping from the source concept id or by picking the condition concept representing the most amount of detail you have.",
            "When the Drug Source Value of the code cannot be translated into Standard Drug Concept IDs, a Drug exposure entry is stored with only the corresponding SOURCE_CONCEPT_ID and DRUG_SOURCE_VALUE and a DRUG_CONCEPT_ID of 0.",
            "The standard CONCEPT_ID that represents the CONDITION_SOURCE_VALUE.",
            paste("The Visit duration, or 'length of stay', is defined as VISIT_END_DATE - VISIT_START_DATE.",
                  "For all Visits this is <1 day, except Inpatient Visits and Non-hospital institution Visits.",
                  "DQD vignette: a check that emergency visits in the CDM are less than or equal to two days."),
            "If the CONDITION_SOURCE_VALUE is coded in the source data using an OMOP supported vocabulary put the concept id representing the source value here.",
            "When the Drug Source Value of the code cannot be translated into Standard Drug Concept IDs, a Drug exposure entry is stored with only the corresponding SOURCE_CONCEPT_ID and DRUG_SOURCE_VALUE and a DRUG_CONCEPT_ID of 0."),
  link = c(paste0(spec, "#visit_occurrence"), paste0(spec, "#observation_period"), paste0(spec, "#condition_occurrence"),
           paste0(spec, "#drug_exposure"), paste0(spec, "#condition_occurrence"),
           paste(paste0(spec, "#visit_occurrence"), "https://ohdsi.github.io/DataQualityDashboard/articles/AddNewCheck.html"),
           paste0(spec, "#condition_occurrence"), paste0(spec, "#drug_exposure")),
  DQD_2.8.9 = c("not tested","not tested","not tested (only standard + domain)","partial (concept-0 rate only)",
                "not tested","not tested (custom check example only)","partial (concept-0 rate only)","partial (concept-0 rate only)"))
rt <- read.csv(file.path(resultsDir, "04_run_summary.csv"))
print(summ, row.names = FALSE); print(fa, row.names = FALSE)
print(det[, c("error_id","level","method1_DQD","new_checks","method2_DQD_plus_new")], row.names = FALSE)
print(orig[, c("error_id","level","true_origin","assigned_origin","pct_rows_correct")], row.names = FALSE)
writexl::write_xlsx(list(Summary = summ, Detection = det,
  Checks_fired = if (length(fired)) do.call(rbind, fired) else data.frame(),
  DQD_threshold_sensitivity = do.call(rbind, sens), Origin_attribution = orig,
  False_alarms = fa, Clean_DQD_failures = dC[dC$failed %in% 1, ], Clean_new_checks = nC,
  Coverage_statement = coverage, Run_times = rt, Ground_truth = gt),
  file.path(resultsDir, "05_evaluation.xlsx"))
logLine("DONE: results/05_evaluation.xlsx")
