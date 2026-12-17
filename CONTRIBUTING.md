# Contribute to BETYdb

## Add data

[Open an issue](https://github.com/PecanProject/betydata/issues/new) with a short description of the dataset, its source or DOI, and any terms for reuse. Attach a CSV or link to a public copy. Share only data you have permission to publish.

For a spreadsheet, use one row per measurement. Include the species, site, date, treatment, variable, value, units, and source. Explain any codes and identify the table or figure where each measurement appears.

## Report a correction

[Open the data-correction template](https://github.com/PecanProject/betydata/issues/new?template=data_correction.md)

Include:

- The record's **`result_type` and `id`**. Numeric IDs alone are not unique across traits and yields.
- The current value and proposed correction, including units.
- The source publication and the evidence supporting your correction.
- The downloaded snapshot or package version you used.

You can find identifiers in the explorer and the complete observation CSV. Corrections are reviewed; submitting an issue does not automatically change the published data.

## Working on the R package

For package or website bugs, [open an issue](https://github.com/PecanProject/betydata/issues/new) with the package version or page URL, steps to reproduce, and the expected and actual behavior.

To propose changes, fork the repository, create a branch, and submit a pull request describing the change and how you tested it. Include regression tests for fixes and update the documentation as needed.

From the repository root, install the development dependencies and run the package checks in R.

```r
devtools::install_deps(dependencies = TRUE)
testthat::test_local()
devtools::check(args = "--no-manual")
```

## Working on the website

### Build and preview

Use Quarto 1.11.9 or later, R with the package development dependencies, `readr` and `jsonlite`, and Node.js. From the repository root, install this checkout in a temporary library so the vignettes use the same data as the website.

```sh
TEST_LIB="$(mktemp -d)"
R CMD INSTALL --library="$TEST_LIB" .
export R_LIBS="$TEST_LIB${R_LIBS:+:$R_LIBS}"
Rscript -e 'testthat::test_local()'
quarto render --execute
```

Quarto runs `Rscript scripts/build-search-index.R` before rendering. Run it separately to regenerate just the CSV, search index and summary. Keep generated files in `site-data/` and `_site/` out of commits.

Run `node scripts/serve-site.mjs` and preview both <http://127.0.0.1:8765/> and <http://127.0.0.1:8765/betydata/>. Check desktop and mobile layouts, keyboard navigation, zoom, search, pagination and downloads. Stop the server with Ctrl+C before testing.

### Test the website

Run these commands in the same shell after rendering. Playwright starts the preview server and checks both URL paths.

```sh
npm ci
npm test
npx playwright install chromium
npm run test:browser
npm run check:site
Rscript scripts/test-site-freshness.R
python3 scripts/check-reproducibility.py
```

### Changing downloads or search

- Identify each observation by `(result_type, id)`. Trait and yield IDs can overlap, and some IDs exceed the 32-bit integer range.
- Keep all fields and original values from the public `traitsview` table in both downloads. Parse quoted CSV fields to preserve multiline notes and count records correctly.
- Require all submitted search terms and filters to match. Search variable names and descriptions, scientific and common species names, and authors. Export all matching observations across pages using the last submitted filters.
- Keep the full download independent of search filters. Include only public records (`access_level = 4`), treat missing quality flags as unchecked (`checked = 0`), and exclude failed checks (`checked < 0`).
