test_that("the installed weather snapshot covers the Figure 4 site-years", {
  weather <- new.env(parent = emptyenv())
  path <- system.file("extdata", "met.RData", package = "betydata", mustWork = TRUE)
  load(path, envir = weather)
  met <- weather$met

  expect_named(met, c("site_id", "year", "lat", "lon", "grid_lat", "grid_lon",
                      "gdd", "precip", "summer_precip"), ignore.order = TRUE)
  expect_equal(anyDuplicated(met[c("site_id", "year")]), 0L)
  missing <- is.na(met$lat) | is.na(met$lon)
  for (field in c("gdd", "precip", "summer_precip")) {
    expect_identical(is.na(met[[field]]), missing)
    values <- met[[field]][!missing]
    expect_true(all(is.finite(values) & values >= 0))
  }
  expect_true(all(met$summer_precip[!missing] <= met$precip[!missing]))
})

test_that("Figure 4 reports and plots the site and site-year model fits", {
  for (pkg in c("dplyr", "ggplot2", "knitr", "lme4", "maps")) {
    skip_if_not_installed(pkg)
  }

  # Run the installed example in package checks and the same chunks in a checkout.
  script <- system.file("doc", "manuscript.R", package = "betydata")
  if (!nzchar(script)) {
    qmd <- test_path("..", "..", "vignettes", "manuscript.qmd")
    script <- knitr::purl(qmd, output = tempfile(fileext = ".R"), quiet = TRUE)
  }
  example <- new.env(parent = globalenv())
  old_theme <- ggplot2::theme_get()
  on.exit(ggplot2::theme_set(old_theme), add = TRUE)
  suppressPackageStartupMessages(sys.source(script, envir = example))

  expect_setequal(names(example$models), c("Miscanthus", "Panicum"))
  expect_equal(anyDuplicated(example$model_data$yield_id), 0L)
  fitted <- example$model_data
  expect_true(all(fitted$gdd > 970 & fitted$gdd < 2900))
  expect_true(all(fitted$stand_age %in% 3:10))
  expect_true(all(fitted$nitrogen_rate >= 0 & fitted$nitrogen_rate <= 205))
  expect_true(all(fitted$nitrogen_rate[fitted$assumed_zero] == 0))

  estimates <- example$coefficients_by_genus
  expect_equal(nrow(estimates), 10L)
  lines <- list(nitrogen_rate = example$nitrogen_lines, stand_age = example$age_lines)
  for (genus in names(example$models)) {
    fit <- example$models[[genus]]
    expect_setequal(names(lme4::getME(fit, "flist")), c("sitename", "year:sitename"))
    beta <- lme4::fixef(fit)
    expect_setequal(
      names(beta), c("(Intercept)", "nitrogen_rate", "summer_precip", "gdd", "stand_age")
    )
    rows <- estimates[estimates$genus == genus, ]
    expect_equal(rows$estimate, unname(beta[rows$term]))

    for (predictor in names(lines)) {
      line <- lines[[predictor]]
      points <- line[line$genus == genus, ]
      expect_equal(points[[predictor]], range(model.frame(fit)[[predictor]]))
      expect_equal(diff(points$yield) / diff(points[[predictor]]), unname(beta[predictor]))
    }
  }
})
