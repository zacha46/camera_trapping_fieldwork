### Build one QField map of the Fletcherview plan for the phone
## 7 December 2026, after the Fletcherview deployment
# Zachary Amir

### One import, two maps:
## This script gathers every planning layer into one GeoPackage, copies the imagery and
## QTopo basemap beside it, and then hands over to QGIS, which builds two projects in
## the same folder: a full map with every design strategy, and a streamlined field map.
## R does the data; QGIS writes the project files, so QField reads them as QGIS made
## them. The folder is zipped for QField's "Import project from ZIP" on the phone.

### Inputs and outputs:
## Reads data/processed/fletcherview_v8_layers.gpkg, esri_imagery.tif and
## qtopo_basemap.tif. Writes outputs/qfield_map_v1/ and outputs/qfield_map_v1.zip,
## both ignored by git as they carry camera locations. Needs QGIS desktop installed.


## Load libraries
library(sf)   # For everything spatial
library(here) # For project-relative paths so this runs on any machine

## version stamped on the output folder and zip
map_version <- "v1"
# where this campaign lives
campaign_dir <- here("campaigns", "2026-11_fletcherview")
# where the frozen planning layers and basemaps live
processed_dir <- file.path(campaign_dir, "data", "processed")
# the frozen v8 layers (see the README for where they came from)
layers_gpkg <- file.path(processed_dir, "fletcherview_v8_layers.gpkg")
# the two basemaps, which go into the map as they are
basemaps <- file.path(processed_dir, c("esri_imagery.tif", "qtopo_basemap.tif"))
# where the QGIS app lives on this Mac
qgis_app <- "/Applications/QGIS.app"


#
##
### First, check every input is in place ----

# if any input file is missing,
missing_inputs <- c(layers_gpkg, basemaps)[!file.exists(c(layers_gpkg, basemaps))]
if (length(missing_inputs) > 0) {
  # stop the script because the map would be built without them
  stop("Missing input: ", paste(missing_inputs, collapse = ", "), "\n",
       "These files are local only; see data/raw/README.md for where they come from.")
} # end input check

# if QGIS is not installed where we expect it,
if (!dir.exists(qgis_app)) {
  # stop the script because QGIS writes the project files
  stop("QGIS was not found at ", qgis_app, "\n",
       "Install QGIS desktop from qgis.org, or set qgis_app above to where it is.")
} # end QGIS check


#
##
### Gather every layer into one GeoPackage ----

## make a fresh output folder each run so no stale file rides along to the phone
map_dir <- file.path(campaign_dir, "outputs", paste0("qfield_map_", map_version))
# delete the old folder if there is one
unlink(map_dir, recursive = TRUE)
# and make a new empty one
dir.create(map_dir, recursive = TRUE)
# name the GeoPackage that both projects read
map_gpkg <- file.path(map_dir, "fletcherview_layers.gpkg")

### Which layers to carry, and the geometry type each must have:
## QField is fussy about layers stored as a generic "any" geometry, so every layer gets
## its own explicit type. The deployments layer is rebuilt fresh below.
layer_types <- c(
  boundary           = "MULTIPOLYGON",    # the cadastral parcel, Lot 4 on DV450
  nvis_subgroups     = "MULTIPOLYGON",    # NVIS 6.0 Major Vegetation Subgroups
  re_polygons        = "MULTIPOLYGON",    # Queensland regional ecosystems
  tracks             = "MULTILINESTRING", # OpenStreetMap and QLD tracks
  access_barrier     = "MULTILINESTRING", # Lolworth Creek
  v4_grid            = "POINT",           # the v4 800 m grid
  v5_points          = "POINT",           # the collaborator's points on tracks
  v8_hectares        = "POLYGON",         # the v8 stratified hectares
  v8_camera_guides   = "POINT",           # the v8 guide points at hectare edges
  v8_backup_hectares = "POLYGON",         # the v8 backups beyond Lolworth Creek
  flux_tower         = "POINT",           # the OzFlux tower
  a2o_recorders      = "POINT"            # the A2O acoustic recorders
)

# for each layer,
for (lyr in names(layer_types)) {
  # read it from the frozen GeoPackage
  dat <- st_read(layers_gpkg, layer = lyr, quiet = TRUE)
  # put it in plain latitude and longitude (WGS 84)
  dat <- st_transform(dat, 4326)
  ## tracks also holds the v5 points as stand-in track points, which mixes points and
  ## lines in one layer; the v5 points have their own layer, so keep only the lines
  if (lyr == "tracks") {
    # keep the line features only
    dat <- dat[st_geometry_type(dat) %in% c("LINESTRING", "MULTILINESTRING"), ]
  } # end tracks condition
  # give it the explicit geometry type QField needs
  dat <- st_cast(dat, layer_types[[lyr]])
  # and write it into the map GeoPackage
  st_write(dat, map_gpkg, layer = lyr, quiet = TRUE)
} # end per layer

### Build an empty deployments layer to record cameras on the phone:
## only point_id, because EpiCollect holds the rest of the metadata, and QField is for
## finding the camera again and seeing where it went
deployments <- st_sf(
  # one text column for the ID typed in the field
  point_id = character(0),
  # and an empty point column, kept as POINT so QField can add points to it
  geometry = st_sfc(st_point(), crs = 4326)[0])
# write it into the map GeoPackage beside the other layers
st_write(deployments, map_gpkg, layer = "deployments", quiet = TRUE)

## copy the two basemaps in beside the GeoPackage
invisible(file.copy(basemaps, map_dir))

# view the layers in the map GeoPackage, expecting the 12 above plus deployments
print(st_layers(map_gpkg))


#
##
### Hand over to QGIS to write the two projects ----

## QGIS ships its own Python, which needs to be told where its libraries live
qgis_res <- file.path(qgis_app, "Contents", "Resources")
# list the environment settings QGIS's Python needs to start without a screen
qgis_env <- c(
  paste0("PYTHONHOME=", qgis_res),
  paste0("PYTHONPATH=", paste(file.path(qgis_res, "python3.11",
                                        c("", "lib-dynload", "site-packages")),
                              collapse = ":")),
  paste0("PROJ_DATA=", file.path(qgis_res, "qgis", "proj")),
  paste0("GDAL_DATA=", file.path(qgis_res, "qgis", "gdal")),
  "QT_QPA_PLATFORM=offscreen")
# run the project builder in QGIS's Python, pointing it at the map folder
qgis_status <- system2(file.path(qgis_app, "Contents", "MacOS", "python3.12"),
                       args = shQuote(c(file.path(campaign_dir, "03_build_field_map.py"),
                                        map_dir)),
                       env = qgis_env)
# if QGIS reported a problem,
if (qgis_status != 0) {
  # stop the script because the projects are missing or have an invalid layer
  stop("QGIS could not build the projects (exit status ", qgis_status, ").\n",
       "Read the messages above: an invalid layer is named there.")
} # end QGIS status check


#
##
### Zip the folder for QField ----

## the zip holds the folder itself, so QField unpacks it as one project folder
# grab the folder name on its own
map_folder <- basename(map_dir)
# name the zip after it
zip_path <- file.path(dirname(map_dir), paste0(map_folder, ".zip"))
# delete any old zip first
unlink(zip_path)
# remember where we are, because zip needs to run from the outputs folder
old_wd <- setwd(dirname(map_dir))
# zip the folder, quietly and without macOS extras
zip(basename(zip_path), map_folder, flags = "-r9Xq")
# and go back
setwd(old_wd)

# view where the zip went and how big it is
message(sprintf("Wrote %s (%.1f MB)", zip_path, file.size(zip_path) / 1e6))
