# Run Rscript data-raw/rebuild-met.R from the repository root with dplyr,
# jsonlite and curl installed. The vignette reads the saved data offline.
# ERA5 via https://open-meteo.com/en/docs/historical-weather-api (CC BY 4.0).
library(dplyr)
load("data/traitsview.rda")
keys <- traitsview |>
  filter(result_type == "yields", trait == "Ayield", units == "Mg ha-1 yr-1",
         genus %in% c("Miscanthus", "Panicum"), checked >= 0,
         !is.na(mean), !is.na(treatment_id), !is.na(year)) |>
  distinct(site_id, year, lat, lon) |>
  arrange(year, site_id)
stopifnot(!anyNA(keys[c("site_id", "year")]), !anyDuplicated(keys[c("site_id", "year")]))
locations <- keys |> filter(is.finite(lat), is.finite(lon)) |> distinct(year, lat, lon)
cache <- file.path(tools::R_user_dir("betydata", "cache"), "era5")
dir.create(cache, recursive = TRUE, showWarnings = FALSE)

fetch_year <- function(points) {
  year <- unique(points$year)
  stopifnot(length(year) == 1)
  days <- seq(as.Date(paste0(year, "-01-01")), as.Date(paste0(year, "-12-31")), by = "day")
  apr_sep <- as.integer(format(days, "%m")) %in% 4:9
  collapse <- function(x) paste(x, collapse = ",")
  url <- paste0("https://archive-api.open-meteo.com/v1/archive?latitude=", collapse(points$lat),
                "&longitude=", collapse(points$lon), "&start_date=", year, "-01-01&end_date=", year,
                "-12-31&daily=temperature_2m_max,temperature_2m_min,precipitation_sum",
                "&models=era5&timezone=GMT&cell_selection=nearest&elevation=",
                collapse(rep("nan", nrow(points))))
  path <- file.path(cache, paste0(year, ".rds"))
  cached <- if (file.exists(path)) readRDS(path)
  cache_hit <- identical(cached$url, url) && inherits(cached$retrieved, "Date")
  if (cache_hit) {
    response <- cached$response
    retrieved <- cached$retrieved
  } else {
    raw_file <- tempfile()
    on.exit(unlink(raw_file))
    status <- system2("curl", c("-fsSL", "--retry", "4", "--max-time", "90",
                              "-o", shQuote(raw_file), shQuote(url)))
    stopifnot(status == 0)
    retrieved <- as.Date(Sys.time(), tz = "UTC")
    response <- jsonlite::read_json(raw_file, simplifyVector = FALSE)
  }
  if (!is.null(response$daily)) response <- list(response)
  stopifnot(length(response) == nrow(points))
  result <- bind_rows(lapply(seq_along(response), function(i) {
    item <- response[[i]]
    daily <- item$daily
    low <- unlist(daily$temperature_2m_min)
    high <- unlist(daily$temperature_2m_max)
    rain <- unlist(daily$precipitation_sum)
    stopifnot(isTRUE(abs(item$latitude - points$lat[i]) < 0.14),
              isTRUE(abs(item$longitude - points$lon[i]) < 0.14),
              isTRUE(item$utc_offset_seconds == 0),
              identical(item$daily_units$temperature_2m_max, "°C"),
              identical(item$daily_units$temperature_2m_min, "°C"),
              identical(item$daily_units$precipitation_sum, "mm"),
              identical(unlist(daily$time), as.character(days)),
              all(lengths(list(low, high, rain)) == length(days)),
              all(is.finite(c(low, high, rain))), all(high >= low), all(rain >= 0))
    mutate(points[i, ], grid_lat = item$latitude, grid_lon = item$longitude, retrieved = retrieved,
           gdd = sum(pmax((low + high) / 2 - 10, 0)),
           precip = sum(rain), summer_precip = sum(rain[apr_sep]))
  }))
  if (!cache_hit) {
    saveRDS(list(url = url, response = response, retrieved = retrieved), path)
  }
  result
}

weather <- bind_rows(lapply(split(locations, locations$year), function(points) {
  message(points$year[1], " (", nrow(points), " locations)")
  fetch_year(points)
}))
met <- left_join(keys, weather, by = c("year", "lat", "lon"), relationship = "many-to-one") |>
  arrange(site_id, year)
stopifnot(nrow(met) == nrow(keys), all(is.na(met$gdd) == (is.na(met$lat) | is.na(met$lon))),
          all(met$summer_precip <= met$precip, na.rm = TRUE))
attr(met, "source") <- "ERA5 via Open-Meteo Historical Weather API, nearest grid cell, UTC, no elevation adjustment"
attr(met, "retrieved") <- range(weather$retrieved)
met$retrieved <- NULL
attr(met, "units") <- c(gdd = "degree C days above 10 C", precip = "mm/year",
                        summer_precip = "mm from April through September")
save(met, file = "inst/extdata/met.RData", version = 3, compress = "xz")
