#!/usr/bin/env Rscript
# Build betydata package data objects from CSV sources


library(readr)

# Helper for logging (falls back to message if PEcAn.logger not available)
log_info <- function(msg) {
  if (requireNamespace("PEcAn.logger", quietly = TRUE)) {
    PEcAn.logger::logger.info(msg)
  } else {
    message(msg)
  }
}

log_info("Building betydata package data objects...")

# Create output directories
dir.create("data", showWarnings = FALSE)

# Column type specifications for stable parsing. Database IDs can exceed the
# 32-bit integer limit; doubles preserve integer IDs exactly through 2^53 - 1.
traitsview_cols <- cols(
  checked = col_integer(),
  result_type = col_character(),
  id = col_double(),
  citation_id = col_double(),
  site_id = col_double(),
  treatment_id = col_double(),
  sitename = col_character(),
  city = col_character(),
  lat = col_double(),
  lon = col_double(),
  scientificname = col_character(),
  commonname = col_character(),

  genus = col_character(),
  species_id = col_double(),
  cultivar_id = col_double(),
  author = col_character(),
  citation_year = col_integer(),
  treatment = col_character(),
  date = col_character(),
  time = col_character(),
  raw_date = col_character(),
  month = col_integer(),
  year = col_integer(),
  dateloc = col_double(),
  trait = col_character(),
  trait_description = col_character(),
  mean = col_double(),
  units = col_character(),
  n = col_integer(),
  statname = col_character(),

  stat = col_double(),
  notes = col_character(),
  access_level = col_integer(),
  cultivar = col_character(),
  entity = col_character(),
  method_name = col_character()
)

# --- Primary dataset: traitsview ---
log_info("Reading traitsview.csv...")
traitsview <- read_csv(
  "data-raw/csv/traitsview.csv",
  col_types = traitsview_cols,
  show_col_types = FALSE,
  na = c("", "NA")
)

# Summarize access_level before filtering -- flag non-public records
access_summary <- table(traitsview$access_level, useNA = "ifany")
log_info("access_level distribution:")
for (lvl in names(access_summary)) {
  log_info(sprintf("access_level = %s: %d records", lvl, access_summary[[lvl]]))
}

# Keep only public records (access_level == 4)
# Explicit NA check; rows with NA access_level are not public
non_public <- sum(traitsview$access_level != 4 | is.na(traitsview$access_level))
if (non_public > 0) {
  log_info(sprintf("Removing %d non-public records (access_level != 4 or NA)", non_public))
}
traitsview <- traitsview[traitsview$access_level == 4 & !is.na(traitsview$access_level), ]

# Drop access_level column (all remaining records are public)
traitsview$access_level <- NULL

# Convert checked = NA to checked = 0, then remove failed QC records
traitsview <- traitsview |>
  dplyr::mutate(checked = ifelse(is.na(checked), 0L, checked)) |>
  dplyr::filter(checked >= 0)

# Reorder columns: key analytical columns first, IDs and metadata last
col_order <- c(
  "trait", "mean", "units", "scientificname", "genus",
  "commonname", "sitename", "author", "citation_year",
  "lat", "lon", "date", "year", "month",
  "checked", "result_type", "treatment", "cultivar",
  "entity", "method_name", "n", "statname", "stat",
  "notes", "trait_description", "city", "time", "raw_date",
  "dateloc", "id", "citation_id", "site_id", "treatment_id",
  "species_id", "cultivar_id"
)
traitsview <- traitsview[, col_order]

log_info(sprintf("  traitsview: %d rows, %d columns", nrow(traitsview), ncol(traitsview)))

# --- Support tables ---
read_support_table <- function(name) {
  path <- file.path("data-raw/csv", paste0(name, ".csv"))
  if (!file.exists(path)) {
    log_info(sprintf("  SKIPPED %s (file not found)", name))
    return(NULL)
  }
  df <- read_csv(path, show_col_types = FALSE, na = c("", "NA", "\\N"))
  log_info(sprintf("  %s: %d rows, %d columns", name, nrow(df), ncol(df)))
  df
}

log_info("Reading support tables...")
species <- read_support_table("species")
sites <- read_support_table("sites")
variables <- read_support_table("variables")
citations <- read_support_table("citations")
cultivars <- read_support_table("cultivars")
methods <- read_support_table("methods")
treatments <- read_support_table("treatments")
pfts <- read_support_table("pfts")
priors <- read_support_table("priors")
managements <- read_support_table("managements")
entities <- read_support_table("entities")
pfts_species <- read_support_table("pfts_species")
pfts_priors <- read_support_table("pfts_priors")
managements_treatments <- read_support_table("managements_treatments")
cultivars_pfts <- read_support_table("cultivars_pfts")


log_info("Saving .rda files to data/...")
usethis::use_data(traitsview, overwrite = TRUE, compress = "xz")

# Only save support tables that exist
if (!is.null(species)) usethis::use_data(species, overwrite = TRUE, compress = "xz")
if (!is.null(sites)) usethis::use_data(sites, overwrite = TRUE, compress = "xz")
if (!is.null(variables)) usethis::use_data(variables, overwrite = TRUE, compress = "xz")
if (!is.null(citations)) usethis::use_data(citations, overwrite = TRUE, compress = "xz")
if (!is.null(cultivars)) usethis::use_data(cultivars, overwrite = TRUE, compress = "xz")
if (!is.null(methods)) usethis::use_data(methods, overwrite = TRUE, compress = "xz")
if (!is.null(treatments)) usethis::use_data(treatments, overwrite = TRUE, compress = "xz")
if (!is.null(pfts)) usethis::use_data(pfts, overwrite = TRUE, compress = "xz")
if (!is.null(priors)) usethis::use_data(priors, overwrite = TRUE, compress = "xz")
if (!is.null(managements)) usethis::use_data(managements, overwrite = TRUE, compress = "xz")
if (!is.null(entities)) usethis::use_data(entities, overwrite = TRUE, compress = "xz")
if (!is.null(pfts_species)) usethis::use_data(pfts_species, overwrite = TRUE, compress = "xz")
if (!is.null(pfts_priors)) usethis::use_data(pfts_priors, overwrite = TRUE, compress = "xz")
if (!is.null(managements_treatments)) usethis::use_data(managements_treatments, overwrite = TRUE, compress = "xz")
if (!is.null(cultivars_pfts)) usethis::use_data(cultivars_pfts, overwrite = TRUE, compress = "xz")

# --- Generate datapackage.json ---
log_info("Generating datapackage.json at repo root (Frictionless spec)...")

# Helper to infer Frictionless type from R class
r_to_frictionless_type <- function(x) {
  if (is.integer(x)) return("integer")
  if (is.numeric(x)) return("number")
  if (inherits(x, "Date")) return("date")
  if (inherits(x, "POSIXt")) return("datetime")
  if (is.logical(x)) return("boolean")
  "string"
}

# Build schema for any data frame
build_schema <- function(df) {
  fields <- lapply(names(df), function(col) {
    list(name = col, type = r_to_frictionless_type(df[[col]]))
  })
  list(fields = fields)
}

# Build resources list
datasets <- c("traitsview", "species", "sites", "variables", "citations",
              "cultivars", "methods", "treatments", "pfts", "priors",
              "managements", "entities", "pfts_species", "pfts_priors",
              "managements_treatments", "cultivars_pfts")

# datapackage.json lives at the repo root (Frictionless spec requires the
# descriptor at the root of the data package). Paths are relative to the repo
# root.  data-raw/ is excluded from the built R package via .Rbuildignore, as
# is datapackage.json itself; this descriptor is for the repository / data
# release, not for the installed R package.
resources <- lapply(datasets, function(nm) {
  df <- get(nm)
  base <- list(
    name = nm,
    path = paste0("data-raw/csv/", nm, ".csv"),
    format = "csv",
    mediatype = "text/csv"
  )
  if (nm == "traitsview") {
    base$title <- "Traits and Yields View"
    base$description <- "Denormalized view of plant trait measurements and crop yields"
  }
  if (!is.null(df)) {
    base$schema <- build_schema(df)
  }
  base
})

datapackage <- list(
  name = "betydata",
  title = "BETYdb Plant Traits and Yields Data Package",
  version = as.character(read.dcf("DESCRIPTION", fields = "Version")),
  created = format(Sys.time(), "%Y-%m-%dT%H:%M:%SZ", tz = "UTC"),
  licenses = list(list(
    name = "ODC-By-1.0",
    title = "Open Data Commons Attribution License 1.0",
    path = "https://opendatacommons.org/licenses/by/1-0/"
  )),
  sources = list(
    list(title = "BETYdb", path = "https://betydb.org"),
    list(title = "LeBauer et al. (2018) GCB Bioenergy", path = "https://doi.org/10.1111/gcbb.12420")
  ),
  resources = resources
)

jsonlite::write_json(datapackage, "datapackage.json", 
                     auto_unbox = TRUE, pretty = TRUE)
log_info("  datapackage.json written to repo root")