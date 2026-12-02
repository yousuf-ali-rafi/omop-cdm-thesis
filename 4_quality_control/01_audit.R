# =====================================================================
# 01_audit.R  -  RQ1/RQ2: audit of DQD 2.8.9 control files against the
# CDM v5.4 specification (CommonDataModel package). No database needed.
# Output: results/01_audit_summary.csv and results/01_*.csv
# Expected (DQD 2.8.9, CommonDataModel 1.1.0): 2535 checks; 2376 without
# vocabulary tables; 185 structural-only and 294 no-plausibility clinical
# fields (of 360); 27 metadata disagreements; 275 differing convention texts.
# =====================================================================
source("00_config.R")
dqdDir <- system.file("csv", package = "DataQualityDashboard")
cdmDir <- system.file("csv", package = "CommonDataModel")
rd <- function(f) read.csv(f, colClasses = "character", na.strings = character(0),
                           check.names = FALSE, encoding = "latin1")
desc <- rd(file.path(dqdDir, "OMOP_CDMv5.4_Check_Descriptions.csv"))
FL   <- rd(file.path(dqdDir, "OMOP_CDMv5.4_Field_Level.csv"))
TL   <- rd(file.path(dqdDir, "OMOP_CDMv5.4_Table_Level.csv"))
CL   <- rd(file.path(dqdDir, "OMOP_CDMv5.4_Concept_Level.csv"))
SF   <- rd(file.path(cdmDir, "OMOP_CDMv5.4_Field_Level.csv"))

applies <- function(df, check, filt) {
  col <- function(x) if (x %in% names(df)) df[[x]] else rep("", nrow(df))
  if (check == "cdmTable")    return(col("cdmTableName") != "")
  if (check == "cdmField")    return(col("cdmFieldName") != "")
  if (check == "cdmDatatype") return(col("cdmDatatype") == "integer")
  if (check %in% c("fkDomain","fkClass")) return(col("isForeignKey") == "Yes" & col(check) != "")
  if (check == "plausibleUnitConceptIds") return(col("plausibleUnitConceptIdsThreshold") != "")
  if (grepl("!=''", filt, fixed = TRUE)) return(col(check) != "")
  col(check) == "Yes"
}
vocabTables <- c("CONCEPT","VOCABULARY","CONCEPT_ANCESTOR","CONCEPT_RELATIONSHIP",
                 "CONCEPT_CLASS","CONCEPT_SYNONYM","RELATIONSHIP","DOMAIN")
lvl <- list(TABLE = TL, FIELD = FL, CONCEPT = CL)
inv <- do.call(rbind, lapply(seq_len(nrow(desc)), function(i) {
  d  <- lvl[[desc$checkLevel[i]]]
  m  <- applies(d, desc$checkName[i], desc$evaluationFilter[i])
  nv <- !(toupper(d$cdmTableName) %in% vocabTables)
  data.frame(level = desc$checkLevel[i], check = desc$checkName[i],
             kahnCategory = desc$kahnCategory[i], kahnContext = desc$kahnContext[i],
             instances = sum(m), instances_non_vocab = sum(m & nv))
}))
write.csv(inv, file.path(resultsDir, "01_check_inventory.csv"), row.names = FALSE)

# field coverage in CDM-schema (clinical/derived) tables
schemaOf <- setNames(TL$schema, toupper(TL$cdmTableName))
fchk <- desc[desc$checkLevel == "FIELD", ]
flags <- sapply(seq_len(nrow(fchk)), function(i) applies(FL, fchk$checkName[i], fchk$evaluationFilter[i]))
colnames(flags) <- fchk$checkName
structural <- c("cdmField","isRequired","cdmDatatype","isPrimaryKey","isForeignKey","measureValueCompleteness")
plaus <- fchk$checkName[fchk$kahnCategory == "Plausibility"]
FL$n_semantic <- rowSums(flags[, setdiff(colnames(flags), structural), drop = FALSE])
FL$n_plaus    <- rowSums(flags[, plaus, drop = FALSE])
clin <- FL[schemaOf[toupper(FL$cdmTableName)] == "CDM", ]
write.csv(cbind(FL[, c("cdmTableName","cdmFieldName","n_semantic","n_plaus")], flags),
          file.path(resultsDir, "01_field_coverage.csv"), row.names = FALSE)

# specification vs DQD file
key <- function(t, f) paste0(toupper(t), ".", tolower(gsub('"', "", f)))
SF$key <- key(SF$cdmTableName, SF$cdmFieldName); FL$key <- key(FL$cdmTableName, FL$cdmFieldName)
m <- merge(SF, FL, by = "key", suffixes = c("_s", "_d"))
nb <- function(x) { x <- tolower(trimws(x)); x[x %in% c("false","na","no")] <- ""; x[x == "true"] <- "yes"; x }
attrs <- c("isPrimaryKey","isForeignKey","fkTableName","fkDomain","fkClass","cdmDatatype")
mis <- do.call(rbind, lapply(attrs, function(a) {
  s <- nb(m[[paste0(a, "_s")]]); d <- nb(m[[paste0(a, "_d")]]); w <- which(s != d)
  if (length(w) == 0) return(NULL)
  data.frame(field = m$key[w], attribute = a, spec = m[[paste0(a, "_s")]][w], dqd = m[[paste0(a, "_d")]][w])
}))
write.csv(mis, file.path(resultsDir, "01_spec_vs_dqd_metadata.csv"), row.names = FALSE)
# corrected DQD field file: metadata and convention texts taken from the current specification
corr <- FL[, !names(FL) %in% c("key","n_semantic","n_plaus")]
FLkey <- key(FL$cdmTableName, FL$cdmFieldName)
idx <- match(FLkey, SF$key)
for (a in attrs) {
  sv <- nb(SF[[a]][idx]); dv <- nb(corr[[a]])
  fix <- !is.na(idx) & sv != dv
  newv <- ifelse(sv == "yes", "Yes", ifelse(sv == "", if (a %in% c("isPrimaryKey","isForeignKey")) "No" else "", SF[[a]][idx]))
  corr[[a]][fix] <- newv[fix]
}
for (a in c("etlConventions","userGuidance")) if (a %in% names(corr)) corr[[a]][!is.na(idx)] <- SF[[a]][idx[!is.na(idx)]]
write.csv(corr, file.path(resultsDir, "01_corrected_OMOP_CDMv5.4_Field_Level.csv"), row.names = FALSE, na = "")
norm <- function(x) gsub("\\W+", "", tolower(x), perl = TRUE)
drift <- sum(norm(m$etlConventions_s) != norm(m$etlConventions_d))
notes <- sum(sapply(grep("Notes$", names(FL), value = TRUE), function(c) sum(FL[[c]] != "")))

summary <- data.frame(
  measure = c("Check types","Check instances (all)","Check instances (non-vocabulary tables)",
              "Fields in DQD v5.4 file","Clinical (CDM-schema) fields",
              "Clinical fields with structural checks only","Clinical fields without plausibility check",
              "Metadata disagreements spec vs DQD","Fields with differing ETL-convention text",
              "Threshold justification notes (field level)"),
  value = c(nrow(desc), sum(inv$instances), sum(inv$instances_non_vocab), nrow(FL), nrow(clin),
            sum(clin$n_semantic == 0), sum(clin$n_plaus == 0), nrow(mis), drift, notes))
write.csv(summary, file.path(resultsDir, "01_audit_summary.csv"), row.names = FALSE)
print(summary, row.names = FALSE)
cat("\nDQD", as.character(packageVersion("DataQualityDashboard")),
    "| CommonDataModel", as.character(packageVersion("CommonDataModel")), "\n")
