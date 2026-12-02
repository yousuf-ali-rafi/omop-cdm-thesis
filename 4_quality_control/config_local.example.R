# =====================================================================
# config_local.example.R  -  template for site-specific settings.
# Copy to config_local.R and fill in. config_local.R is not shared (.gitignore).
# Never write the password here: 00_config.R asks for it at run time.
# =====================================================================
server       <- "localhost"          # SQL Server instance
user         <- "<sql-login>"        # SQL Server login
pathToDriver <- "C:/jdbc"            # folder with the SQL Server JDBC driver

# Schema with a full OHDSI Athena vocabulary (read-only use)
vocabSchema  <- "omop_1.dbo"

# Own OMOP CDM databases used only for the illustration in 06_illustrate.R (read-only).
# codeLookup = TRUE only for sources whose *_source_value holds vocabulary codes.
myDbs        <- c("omop_1", "omop_2", "omop_3")
codeLookup   <- c(omop_1 = FALSE, omop_2 = TRUE, omop_3 = FALSE)
