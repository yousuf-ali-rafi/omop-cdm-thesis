# =====================================================================
# 00_config.R  -  shared settings and helpers.
# Every other script starts with: source("00_config.R")
# Working directory must be the project folder (open the .Rproj file,
# or setwd() to the folder that contains this file).
# Site-specific settings (server, user, databases) are in config_local.R,
# which is not shared. Template: config_local.example.R
# =====================================================================
if (!file.exists("00_config.R")) stop("Working directory is not the project folder. Open omop-cdm-quality-control.Rproj or setwd() to it.")
if (!file.exists("config_local.R")) stop("config_local.R not found. Copy config_local.example.R to config_local.R and fill in your settings.")
projectDir <- normalizePath(".", winslash = "/")
resultsDir <- file.path(projectDir, "results")
dir.create(resultsDir, showWarnings = FALSE)
source("config_local.R")   # defines: server, user, pathToDriver, vocabSchema, myDbs, codeLookup

# --- 1. SQL Server connection ----------------------------------------
# JDBC driver folder: config_local.R, else the DATABASECONNECTOR_JAR_FOLDER environment variable
if (!dir.exists(pathToDriver) && dir.exists(Sys.getenv("DATABASECONNECTOR_JAR_FOLDER")))
  pathToDriver <- Sys.getenv("DATABASECONNECTOR_JAR_FOLDER")
if (!dir.exists(pathToDriver)) stop("JDBC driver folder not found: '", pathToDriver,
  "'. Set pathToDriver in config_local.R to the folder that contains mssql-jdbc-*.jar.")
# Password: environment variable OMOP_SQL_PASSWORD (e.g. in your personal ~/.Renviron,
# outside the project), else asked once per R session. It is never stored in a project file.
# DatabaseConnector evaluates 'password' at every connect, so it must be a stored value.
if (!exists(".sqlPassword")) {
  .sqlPassword <- Sys.getenv("OMOP_SQL_PASSWORD")
  if (.sqlPassword == "") .sqlPassword <- rstudioapi::askForPassword("SQL Server password")
  if (is.null(.sqlPassword) || .sqlPassword == "") { rm(.sqlPassword); stop("No password given.") }
}
if (!exists("connectionDetails")) {
  connectionDetails <- DatabaseConnector::createConnectionDetails(
    dbms         = "sql server",
    server       = server,
    user         = user,
    password     = .sqlPassword,
    pathToDriver = pathToDriver
  )
}

# --- 2. Experiment design --------------------------------------------
cleanDb      <- "eunomia_clean"                  # created by 02_setup_eunomia.R
errorIds     <- paste0("E", 1:10)
injLevels    <- c(high = 10, low = 200)          # rows chosen with id % mod = k: 10 -> 10%, 200 -> 0.5%
faultyDb     <- function(e, level = "high") paste0("eunomia_", tolower(e), ifelse(level == "low", "_low", ""))
allFaultyDbs <- c(sapply(errorIds, faultyDb, level = "high"), sapply(errorIds, faultyDb, level = "low"))

# --- 3. Packages -------------------------------------------------------
pkgs <- c("DatabaseConnector","SqlRender","DataQualityDashboard",
          "CommonDataModel","Eunomia","jsonlite","writexl","rstudioapi")
missing <- pkgs[!vapply(pkgs, requireNamespace, logical(1), quietly = TRUE)]
if (length(missing) > 0) stop("Install first: install.packages(c(\"",
                              paste(missing, collapse = "\",\""), "\"))")

# --- 4. Helpers ---------------------------------------------------------
# NOTE: SQL parameter names must not be prefixes of DatabaseConnector arguments
# (e.g. "t" or "e" would be captured by tempEmulationSchema / errorReportFile).
# Only parameters that occur in the SQL are passed (avoids "Parameter not found" warnings).
usedParams <- function(sql, ...) { p <- list(...); p[vapply(names(p), function(n) grepl(paste0("@", n), sql, fixed = TRUE), logical(1))] }
sqlRun <- function(conn, sql, ...) {
  do.call(DatabaseConnector::renderTranslateExecuteSql,
          c(list(conn, sql), usedParams(sql, ...), progressBar = FALSE, reportOverallTime = FALSE))
}
sqlQuery <- function(conn, sql, ...) {
  df <- do.call(DatabaseConnector::renderTranslateQuerySql, c(list(conn, sql), usedParams(sql, ...)))
  names(df) <- tolower(names(df)); df
}
dbExists <- function(conn, db) sqlQuery(conn, "SELECT COUNT(*) AS n FROM sys.databases WHERE name = '@db';", db = db)$n > 0
recreateDb <- function(conn, db) {   # only ever called for eunomia_* databases
  stopifnot(grepl("^eunomia_", db))
  sqlRun(conn, "IF DB_ID('@db') IS NOT NULL ALTER DATABASE @db SET SINGLE_USER WITH ROLLBACK IMMEDIATE;", db = db)
  sqlRun(conn, "IF DB_ID('@db') IS NOT NULL DROP DATABASE @db;", db = db)
  sqlRun(conn, "CREATE DATABASE @db;", db = db)
}
logLine <- function(...) cat(format(Sys.time(), "%H:%M:%S"), "|", ..., "\n")
