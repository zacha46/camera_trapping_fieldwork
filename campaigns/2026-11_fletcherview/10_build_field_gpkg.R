### Build the field map as one styled GeoPackage that QField opens directly
## 25 November 2026, Fletcherview Research Station, QLD
# Zachary Amir

### No project file:
## QField marked the v5 points invalid in every project file written by 05 to 08, yet
## opened the same points without trouble from a GeoPackage on its own. This map is
## therefore one GeoPackage holding every layer and the satellite imagery, with each
## layer's colours, labels and form stored inside it (the layer_styles table that
## QGIS and QField read when a layer opens). Open it in QField as a local file.

### Inputs and outputs:
## Reads outputs/v5_points_word.csv from 09_v5_points_from_word.R, the tracks,
## boundary, flux tower and A2O recorders from outputs/qfield_v8/, and the cached Esri
## imagery. Writes outputs/fletcherview_field_map_v8.gpkg, ignored by git as it
## carries camera locations.


## Load libraries
library(tidyverse) # For basic data wrangling
library(sf)        # For everything spatial, and GDAL's raster copy into the GeoPackage
library(here)      # For project-relative paths so this runs on any machine

## where the inputs are
campaign_dir <- here("campaigns", "2026-11_fletcherview")
# the v5 points read from the Word register by 09
v5_csv <- file.path(campaign_dir, "outputs", "v5_points_word.csv")
# the reference layers from the v8 QField folder
v8_dir <- file.path(campaign_dir, "outputs", "qfield_v8")
# the Esri World Imagery cached by 04
imagery_tif <- file.path(campaign_dir, "data", "processed", "esri_imagery.tif")
# and the map to write
map_gpkg <- file.path(campaign_dir, "outputs", "fletcherview_field_map_v8.gpkg")

## every input must exist before anything is written
inputs <- c(v5_csv, imagery_tif,
            file.path(v8_dir, c("tracks.gpkg", "boundary.gpkg", "flux_tower.gpkg",
                                "a2o_recorders.gpkg")))
# if any is missing,
if (!all(file.exists(inputs))) {
  # stop and say which, because the map would open without it
  stop("Missing inputs for the field map:\n  ", paste(inputs[!file.exists(inputs)], collapse = "\n  "),
       "\nRun 09_v5_points_from_word.R for the v5 CSV, and 05_design_hectares.R for the rest.")
} # end input check


#
##
### Read the layers ----

## the v5 points, the day's targets
v5 <- read.csv(v5_csv) |>
  # make points from the lat and lon columns, in WGS 84
  st_as_sf(coords = c("lon", "lat"), crs = 4326, remove = FALSE)
# if the CSV does not hold the 30 points,
if (nrow(v5) != 30) {
  # stop because the map would send the team to the wrong set of sites
  stop(sprintf("Read %d v5 points from %s; expected 30.", nrow(v5), basename(v5_csv)),
       "\nRerun 09_v5_points_from_word.R.")
} # end count check

## the reference layers, each kept to its useful columns
# mapped tracks (OSM and QLD), for navigating between points
tracks <- st_read(file.path(v8_dir, "tracks.gpkg"), quiet = TRUE) |> select(name, highway, source)
# the cadastral parcel, the edge of where cameras can go
boundary <- st_read(file.path(v8_dir, "boundary.gpkg"), quiet = TRUE) |> select(lotplan)
# the flux tower
flux_tower <- st_read(file.path(v8_dir, "flux_tower.gpkg"), quiet = TRUE) |> select(name)
# the A2O recorders
a2o_recorders <- st_read(file.path(v8_dir, "a2o_recorders.gpkg"), quiet = TRUE) |> select(name)

## an empty point layer for QField to record where each camera actually went
deployments <- st_sf(
  # the deployment ID used in EpiCollect
  deployment_id = "x",
  # the v5 point the camera serves, picked from a drop-down
  point_id = "x",
  # anything worth noting at the site
  notes = "x",
  # filled with the phone's clock when the point is added
  recorded_at = as.POSIXct("2026-01-01 00:00:00", tz = "UTC"),
  # a placeholder point, dropped by the [0, ] below
  geometry = st_sfc(st_point(c(146.1889, -19.8872)), crs = 4326)
)[0, ] # end deployments layer


#
##
### Write the layers into one GeoPackage ----

## start fresh so no stale layer lingers
unlink(map_gpkg)

## the imagery first: GDAL creates the GeoPackage and stores the image as JPEG tiles
gdal_utils("translate", source = imagery_tif, destination = map_gpkg,
           options = c("-of", "GPKG",
                       # name the raster table
                       "-co", "RASTER_TABLE=esri_imagery",
                       # JPEG tiles keep the file small; the imagery has no transparency
                       "-co", "TILE_FORMAT=JPEG"))

## then each vector layer, added to the same file
vector_layers <- list(
  deployments = deployments,
  v5_points = v5,
  flux_tower = flux_tower,
  a2o_recorders = a2o_recorders,
  tracks = tracks,
  boundary = boundary
) # end vector layer list
# for each layer,
for (lyr in names(vector_layers)) {
  # add it to the GeoPackage under its own name
  st_write(vector_layers[[lyr]], map_gpkg, layer = lyr, quiet = TRUE)
} # end per vector layer


#
##
### Store a style for each layer inside the GeoPackage ----

## a quick helper to turn a hex colour into QGIS's "r,g,b,a"
qml_colour <- function(hex, alpha = 255) {
  # split the hex into red, green and blue
  rgb <- col2rgb(hex)[, 1]
  # and join them with the alpha
  paste(c(rgb, alpha), collapse = ",")
} # end colour helper

## a quick helper to write one QGIS style option
qml_option <- function(name, value) {
  sprintf("<Option type=\"QString\" name=\"%s\" value=\"%s\"/>", name, value)
} # end option helper

## a point symbol: shape, size in millimetres, fill and outline
qml_marker <- function(shape, size, fill, outline) {
  paste0("<symbol type=\"marker\" name=\"0\" alpha=\"1\" clip_to_extent=\"1\" force_rhr=\"0\">",
         "<layer class=\"SimpleMarker\" enabled=\"1\" locked=\"0\" pass=\"0\"><Option type=\"Map\">",
         qml_option("name", shape), qml_option("size", size), qml_option("size_unit", "MM"),
         qml_option("color", qml_colour(fill)), qml_option("outline_color", qml_colour(outline)),
         qml_option("outline_style", "solid"), qml_option("outline_width", "0.4"),
         qml_option("outline_width_unit", "MM"),
         "</Option></layer></symbol>")
} # end marker helper

## a line symbol: colour, width in millimetres and dash style
qml_line <- function(colour, width, style = "solid") {
  paste0("<symbol type=\"line\" name=\"0\" alpha=\"1\" clip_to_extent=\"1\" force_rhr=\"0\">",
         "<layer class=\"SimpleLine\" enabled=\"1\" locked=\"0\" pass=\"0\"><Option type=\"Map\">",
         qml_option("line_color", qml_colour(colour)), qml_option("line_width", width),
         qml_option("line_width_unit", "MM"), qml_option("line_style", style),
         "</Option></layer></symbol>")
} # end line helper

## a polygon symbol with no fill, only an outline
qml_outline <- function(colour, width, style) {
  paste0("<symbol type=\"fill\" name=\"0\" alpha=\"1\" clip_to_extent=\"1\" force_rhr=\"0\">",
         "<layer class=\"SimpleFill\" enabled=\"1\" locked=\"0\" pass=\"0\"><Option type=\"Map\">",
         qml_option("style", "no"), qml_option("color", "0,0,0,0"),
         qml_option("outline_color", qml_colour(colour)), qml_option("outline_width", width),
         qml_option("outline_width_unit", "MM"), qml_option("outline_style", style),
         "</Option></layer></symbol>")
} # end outline helper

## labels: bold black text with a white halo, just beside the feature
qml_labels <- function(field) {
  paste0("<labeling type=\"simple\"><settings calloutType=\"simple\">",
         "<text-style fieldName=\"", field, "\" isExpression=\"0\" fontSize=\"10\" ",
         "fontSizeUnit=\"Point\" fontWeight=\"75\" textColor=\"0,0,0,255\" textOpacity=\"1\">",
         "<text-buffer bufferDraw=\"1\" bufferSize=\"1\" bufferSizeUnits=\"MM\" ",
         "bufferColor=\"255,255,255,255\" bufferOpacity=\"1\"/></text-style>",
         "<placement placement=\"0\" dist=\"1.5\" distUnits=\"MM\"/>",
         "<rendering drawLabels=\"1\" obstacle=\"1\" scaleVisibility=\"0\"/>",
         "</settings></labeling>")
} # end label helper

## a whole style document: one symbol for every feature, optional labels and form
qml_style <- function(symbol, label_field = NULL, form = "") {
  # labels only when a field is given
  labels <- if (is.null(label_field)) "" else qml_labels(label_field)
  paste0("<!DOCTYPE qgis PUBLIC 'http://mrcc.com/qgis.dtd' 'SYSTEM'>",
         "<qgis version=\"3.34.0-Prizren\" styleCategories=\"AllStyleCategories\" labelsEnabled=\"",
         as.integer(!is.null(label_field)), "\">",
         "<renderer-v2 type=\"singleSymbol\" forceraster=\"0\" symbollevels=\"0\" enableorderby=\"0\">",
         "<symbols>", symbol, "</symbols></renderer-v2>",
         labels, form, "</qgis>")
} # end style helper

### The deployments form:
## point_id is a drop-down of the v5 IDs, and recorded_at fills with the phone's time
# one drop-down entry per v5 point, shown and stored as the same ID
v5_entries <- paste0("<Option type=\"Map\">", qml_option(sort(v5$point_id), sort(v5$point_id)),
                     "</Option>", collapse = "")
# the form block, in the QGIS style format
deployments_form <- paste0(
  "<fieldConfiguration><field name=\"point_id\" configurationFlags=\"NoFlag\">",
  "<editWidget type=\"ValueMap\"><config><Option type=\"Map\">",
  "<Option type=\"List\" name=\"map\">", v5_entries, "</Option>",
  "</Option></config></editWidget></field></fieldConfiguration>",
  "<defaults><default field=\"recorded_at\" expression=\"now()\" applyOnUpdate=\"0\"/></defaults>")

## one style per vector layer
styles <- data.frame(
  f_table_name = c("deployments", "v5_points", "flux_tower", "a2o_recorders", "tracks", "boundary"),
  styleQML = c(
    # green stars, labelled by deployment ID, with the form
    qml_style(qml_marker("star", 5, "#33A02C", "#000000"), "deployment_id", deployments_form),
    # large blue triangles, labelled by v5 ID
    qml_style(qml_marker("triangle", 5, "#377EB8", "#FFFFFF"), "point_id"),
    # a dark blue triangle for the tower
    qml_style(qml_marker("triangle", 4, "#1F3A93", "#FFFFFF"), "name"),
    # purple stars for the recorders, labelled by name
    qml_style(qml_marker("star", 4, "#6A3D9A", "#FFFFFF"), "name"),
    # orange lines for tracks
    qml_style(qml_line("#FF7F00", "0.8")),
    # a black dashed outline for the parcel
    qml_style(qml_outline("#000000", "0.7", "dash"))
  ) # end style list
) # end styles table

## the layer_styles table, laid out as QGIS writes it to a GeoPackage
layer_styles <- data.frame(
  # GeoPackages have no catalog or schema, so both are empty
  f_table_catalog = "",
  f_table_schema = "",
  # the layer each style belongs to
  f_table_name = styles$f_table_name,
  # sf writes every layer's geometry column as geom
  f_geometry_column = "geom",
  styleName = styles$f_table_name,
  styleQML = styles$styleQML,
  styleSLD = "",
  # apply each style whenever its layer opens
  useAsDefault = TRUE,
  description = "Fletcherview field map v8",
  owner = "",
  ui = "",
  update_time = as.POSIXct(Sys.time(), tz = "UTC")
) # end layer_styles table
# add it to the GeoPackage as a plain table
st_write(layer_styles, map_gpkg, layer = "layer_styles", quiet = TRUE)


#
##
### Check the GeoPackage holds every layer ----

## list the vector layers and tables GDAL sees
found <- st_layers(map_gpkg)$name
# name every vector layer and the style table
expected <- c(names(vector_layers), "layer_styles")
# if any is missing,
if (!all(expected %in% found)) {
  # stop because the map would open without it
  stop("The field map is missing: ", paste(setdiff(expected, found), collapse = ", "),
       "\nRerun 10_build_field_gpkg.R and read any GDAL warnings above.")
} # end layer check
# view the layers, expecting six map layers plus layer_styles
print(found)
message("Wrote ", map_gpkg)
