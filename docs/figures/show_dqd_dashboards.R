# Opens the six DQD dashboards needed for the thesis screenshots, each on its own port.
# Run in RStudio:  source("docs/figures/show_dqd_dashboards.R")   (working directory = repository root)
# Screenshots are saved in docs/figures/dqd_dashboards/.
repo <- getwd()
dash <- list(
  #  name             json file (relative to repo)                                   first port
  omop_1        = "3_data_quality_dqd/results/omop_1/omop_1_dqdResults.json",   # 5101
  omop_2        = "3_data_quality_dqd/results/omop_2/omop_2_dqdResults.json",   # 5102
  omop_3        = "3_data_quality_dqd/results/omop_3/omop_3_dqdResults.json",   # 5103
  eunomia_clean = "4_quality_control/results/dqd/eunomia_clean.json",           # 5104
  eunomia_e4    = "4_quality_control/results/dqd/eunomia_e4.json",              # 5105
  eunomia_e10   = "4_quality_control/results/dqd/eunomia_e10.json")             # 5106

if (!requireNamespace("callr", quietly = TRUE)) install.packages("callr")
procs <- list()
port <- 5101
for (n in names(dash)) {
  f <- normalizePath(file.path(repo, dash[[n]]), winslash = "/", mustWork = TRUE)
  procs[[n]] <- callr::r_bg(function(f, p) DataQualityDashboard::viewDqDashboard(f, launch.browser = FALSE, port = p),
                            args = list(f, port), supervise = TRUE)
  message(sprintf("%-14s http://127.0.0.1:%d", n, port))
  port <- port + 1
}
Sys.sleep(15)                                         # give the Shiny apps time to start
for (i in seq_along(procs)) {
  n <- names(procs)[i]
  if (procs[[n]]$is_alive()) utils::browseURL(sprintf("http://127.0.0.1:%d", 5100 + i))
  else message(n, " did not start: ", procs[[n]]$read_all_error())
}
# When all screenshots are taken, stop the dashboards:
# for (p in procs) p$kill()
