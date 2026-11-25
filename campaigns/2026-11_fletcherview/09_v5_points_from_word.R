### Read the v5 points straight from the Word register and write them as plain map files
## 25 November 2026, Fletcherview Research Station, QLD
# Zachary Amir

### A clean start, independent of every earlier script:
## QField would not load the v5 points from any project built by 05 to 08. This script
## uses none of that code. It reads the register table in the collaborator's Word
## document with base R, checks it, and writes the 30 points as GPX, KML, GeoPackage and
## CSV. No QGIS project file is written: each file opens on its own in QField, a
## handheld GPS, Google Earth or another map app.

### Inputs and outputs:
## Reads data/raw/Fletcherview_Camera_Trap_Survey.docx. Writes v5_points_word.gpx,
## .kml, .gpkg and .csv to outputs/, all ignored by git as they carry camera locations.


## Load libraries
library(tidyverse) # For basic data wrangling
library(sf)        # For everything spatial
library(here)      # For project-relative paths so this runs on any machine

## where the files are
docx_path <- here("campaigns", "2026-11_fletcherview", "data", "raw",
                  "Fletcherview_Camera_Trap_Survey.docx")
# and where the outputs go
out_dir <- here("campaigns", "2026-11_fletcherview", "outputs")
# if the Word document is missing,
if (!file.exists(docx_path)) {
  # stop because it is the only source of the v5 points
  stop("No Word register at ", docx_path, "\n",
       "Put Fletcherview_Camera_Trap_Survey.docx in data/raw/ (see data/raw/README.md).")
} # end docx check


#
##
### Read the register table from the Word document ----

## a .docx is a zip archive, and its text lives in word/document.xml
# unpack that one file into a temporary folder
xml_path <- unzip(docx_path, files = "word/document.xml", exdir = tempdir(), overwrite = TRUE)
# read the XML as one long string
doc_xml <- paste(readLines(xml_path, warn = FALSE, encoding = "UTF-8"), collapse = "")

## pull the register: the first table in the document
# grab every table, each from its <w:tbl> tag to its closing tag
tables <- regmatches(doc_xml, gregexpr("<w:tbl>.*?</w:tbl>", doc_xml, perl = TRUE))[[1]]
# grab the rows of the first table
rows <- regmatches(tables[1], gregexpr("<w:tr[ >].*?</w:tr>", tables[1], perl = TRUE))[[1]]

## a quick helper to turn one table row into its cell texts
row_cells <- function(row) {
  # grab each cell of the row
  cells <- regmatches(row, gregexpr("<w:tc>.*?</w:tc>", row, perl = TRUE))[[1]]
  # for each cell, join its text runs into one string
  vapply(cells, function(cell) {
    # grab the text runs, each a <w:t> element
    runs <- regmatches(cell, gregexpr("<w:t(?: [^>]*)?>[^<]*</w:t>", cell, perl = TRUE))[[1]]
    # strip the tags, keeping only the text
    paste(gsub("<[^>]+>", "", runs), collapse = "")
  }, character(1), USE.NAMES = FALSE)
} # end cell helper

## build the table: first row is the header, the rest are points
cell_list <- lapply(rows, row_cells)
# the header row, expecting FV ID, Latitude, Longitude, Move and Access
header <- cell_list[[1]]
print(header)
# if the header is not the register's,
if (!identical(header[1:3], c("FV ID", "Latitude", "Longitude"))) {
  # stop because the first table is no longer the register this script reads
  stop("The first table in ", basename(docx_path), " starts with '",
       paste(header, collapse = "', '"), "', not 'FV ID', 'Latitude', 'Longitude'.\n",
       "Check which table in the Word document holds the register.")
} # end header check
# stack the point rows into a data frame
v5 <- data.frame(
  # the site ID, e.g. FV04
  point_id = vapply(cell_list[-1], `[`, character(1), 1),
  # decimal degrees, south negative
  lat = as.numeric(vapply(cell_list[-1], `[`, character(1), 2)),
  # decimal degrees, east positive
  lon = as.numeric(vapply(cell_list[-1], `[`, character(1), 3)),
  # how far the collaborator moved the point, approximate
  move_m = as.numeric(vapply(cell_list[-1], `[`, character(1), 4)),
  # the access note
  access = vapply(cell_list[-1], `[`, character(1), 5)
) # end register table


#
##
### Check the points before writing them ----

# if there are not 30 points, or any coordinate failed to read as a number,
if (nrow(v5) != 30 || anyNA(v5$lat) || anyNA(v5$lon)) {
  # stop because the register has changed from the one these files are for
  stop(sprintf("Read %d points from the register, %d with an unreadable coordinate; expected 30.",
               nrow(v5), sum(is.na(v5$lat) | is.na(v5$lon))),
       "\nOpen the Word document and check the register table.")
} # end count check
# flag points outside a generous box around Fletcherview
outside <- v5$lat < -20 | v5$lat > -19.7 | v5$lon < 146 | v5$lon > 146.4
# if any point is flagged,
if (any(outside)) {
  # stop because a swapped or mistyped coordinate would send someone to the wrong place
  stop("Points outside the Fletcherview area: ", paste(v5$point_id[outside], collapse = ", "),
       "\nCheck their latitude and longitude in the Word document.")
} # end location check
# if any ID appears twice,
if (anyDuplicated(v5$point_id) > 0) {
  # stop because two cameras would share an ID
  stop("Duplicate point IDs in the register: ",
       paste(unique(v5$point_id[duplicated(v5$point_id)]), collapse = ", "),
       "\nFix the IDs in the Word document.")
} # end duplicate check
# view the range of coordinates, expecting about -19.90 to -19.86 and 146.15 to 146.22
print(summary(v5[, c("lat", "lon")]))

## make them points: the register gives decimal degrees, read here as WGS 84
v5_sf <- st_as_sf(v5, coords = c("lon", "lat"), crs = 4326, remove = FALSE)


#
##
### Write one file per format ----

## a quick helper to write one file, replacing any older copy
write_fresh <- function(x, file, ...) {
  # build the full path in outputs/
  path <- file.path(out_dir, file)
  # remove an older copy so GDAL does not append to it
  unlink(path)
  # write the file
  st_write(x, path, quiet = TRUE, ...)
  message("Wrote ", path)
} # end writer helper

## GPX waypoints, for a handheld GPS, QField or a phone map app
# GPX waypoints carry only standard fields: a name and a description
v5_sf |>
  # name each waypoint by its ID and describe it by its access note
  transmute(name = point_id, desc = access) |>
  # and write them as waypoints
  write_fresh("v5_points_word.gpx", driver = "GPX", layer = "waypoints")

## KML placemarks, for Google Earth or Avenza
v5_sf |>
  # name each placemark by its ID and describe it by its access note
  transmute(Name = point_id, Description = access) |>
  # and write them as one layer
  write_fresh("v5_points_word.kml", driver = "KML", layer = "v5_points")

## GeoPackage with every column, for QField
write_fresh(v5_sf, "v5_points_word.gpkg", layer = "v5_points")

## CSV of IDs and coordinates, for typing into any app
csv_path <- file.path(out_dir, "v5_points_word.csv")
write.csv(v5, csv_path, row.names = FALSE)
message("Wrote ", csv_path)
