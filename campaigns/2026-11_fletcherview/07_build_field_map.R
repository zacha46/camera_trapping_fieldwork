### Build a simple QField map for deploying cameras at the v5 points
## 25 November 2026, Fletcherview Research Station, QLD
# Zachary Amir

### One field map, few layers:
## The full v8 QField project carries every design layer, and on the phone some of
## them (v5 points, v4 grid, tracks, cadastral parcel) opened as invalid layers. This
## map keeps only what a deployment day needs: the v5 points, an editable layer to
## record each camera, tracks, the property boundary, the fixed sites, the NVIS
## subgroups and the two basemaps. Reference layers are GeoJSON, which QField reads
## without SQLite; only the editable deployments layer is a GeoPackage.

### Inputs and outputs:
## Reads the per-layer GeoPackages and basemaps that 05_design_hectares.R writes to
## outputs/qfield_v8/. Writes outputs/qfield_v8_field/ and its zip, ready for QField's
## "Import project from ZIP".


## Load libraries
library(tidyverse) # For basic data wrangling
library(sf)        # For everything spatial
library(here)      # For project-relative paths so this runs on any machine

## Load the site settings and the shared helpers this script uses
source(here("campaigns", "2026-11_fletcherview", "v6_site_config.R"))
source(here("R", "qgis_layer_xml.R"))
source(here("R", "write_qgis_project.R"))

### Build the bare test map, or the full field map?
## TRUE writes only the v5 points and the Esri imagery, to check that QField draws them
v5_only_test <- TRUE

## name of this field map, stamped on the folder, project and zip
field_version <- paste0(design_version, ifelse(v5_only_test, "_v5test", "_field"))
# where the full QField project from 05 sits
source_dir <- file.path(campaign_dir, "outputs", paste0("qfield_", design_version))
# where the field map goes
field_dir <- file.path(campaign_dir, "outputs", paste0("qfield_", field_version))
# if the full project is missing,
if (!dir.exists(source_dir)) {
  # stop because every layer here is copied from it
  stop("No QField project at ", source_dir, "\n",
       "Run campaigns/2026-11_fletcherview/05_design_hectares.R first.")
} # end source check


#
##
### Read the layers the field map keeps ----

## a quick helper to read one layer from its own GeoPackage in the full project
read_qfield_layer <- function(lyr) {
  # grab the file path for this layer
  path <- file.path(source_dir, paste0(lyr, ".gpkg"))
  # if the file is missing,
  if (!file.exists(path)) {
    # stop because the field map would open without it
    stop("No ", lyr, " layer at ", path, "\n",
         "Rerun 05_design_hectares.R to rebuild the full QField project.")
  } # end file check
  # read it, quietly
  st_read(path, layer = lyr, quiet = TRUE)
} # end reader helper

## the v5 points: rebuilt from their coordinates so the file carries nothing but them
v5_points <- read_qfield_layer("v5_points") |>
  # drop the geometry read from the file
  st_drop_geometry() |>
  # keep the attributes worth seeing when a point is tapped
  select(point_id, access, move_m, mvs_code, lat, lon) |>
  # and make fresh point geometry from the lat and lon columns
  st_as_sf(coords = c("lon", "lat"), crs = 4326, remove = FALSE)
# how many points will be on the map? expecting the 30 v5 sites
message(sprintf("%d v5 points read, %d with no point_id", nrow(v5_points),
                sum(is.na(v5_points$point_id))))

## the reference layers, each kept to its useful columns
# mapped tracks (OSM and QLD), for navigating between points
tracks <- read_qfield_layer("tracks") |> select(name, highway, source)
# the cadastral parcel, the edge of where cameras can go
boundary <- read_qfield_layer("boundary") |> select(lotplan)
# the flux tower
flux_tower <- read_qfield_layer("flux_tower") |> select(name)
# the A2O recorders
a2o_recorders <- read_qfield_layer("a2o_recorders") |> select(name)
# the vegetation subgroups, which the v5 points sit in
nvis <- read_qfield_layer("nvis_subgroups") |> select(mvs_code, mvs_name, eligible)

## an empty point layer for QField to record where each camera actually went
deployments <- st_sf(
  # the deployment ID typed in the field
  deployment_id = "x",
  # the v5 point the camera serves, picked from a drop-down
  point_id = "x",
  # anything worth noting at the site
  notes = "x",
  # filled with the phone's clock when the point is added
  recorded_at = as.POSIXct("2026-01-01 00:00:00", tz = "UTC"),
  # a placeholder point at the tower, dropped by the [0, ] below
  geometry = st_sfc(st_point(c(tower_lon, tower_lat)), crs = 4326)
)[0, ] # end deployments layer


#
##
### Write the field map folder ----

## start the folder fresh so stale files never linger
unlink(field_dir, recursive = TRUE)
# and make it again, empty
dir.create(field_dir)

## write each reference layer to its own GeoJSON file
reference_layers <- list(
  v5_points = v5_points,
  tracks = tracks,
  boundary = boundary,
  flux_tower = flux_tower,
  a2o_recorders = a2o_recorders,
  nvis_subgroups = nvis
) # end reference layer list
# if this is the bare test, keep only the v5 points
if (v5_only_test) reference_layers <- reference_layers["v5_points"]
# for each reference layer,
for (lyr in names(reference_layers)) {
  # write it to a GeoJSON named after the layer, in WGS84 as GeoJSON requires
  st_write(reference_layers[[lyr]], file.path(field_dir, paste0(lyr, ".geojson")),
           driver = "GeoJSON", quiet = TRUE)
} # end per reference layer

## write the editable deployments layer, the only GeoPackage in the folder
# if this is the full field map, not the bare test,
if (!v5_only_test) {
  # write it next to the project
  deployments_path <- file.path(field_dir, "deployments.gpkg")
  st_write(deployments, deployments_path, layer = "deployments", quiet = TRUE)
  # grab the geometry type GDAL recorded for it
  deployments_type <- as.character(st_layers(deployments_path)$geomtype[[1]])
  # if it is not a point layer,
  if (!deployments_type %in% c("Point", "3D Point")) {
    # stop because QField only offers to add points to a layer declared as points
    stop("deployments.gpkg was written as '", deployments_type, "', not Point, in ",
         "07_build_field_map.R.\n",
         "Check that the deployments geometry is built with st_point() before writing.")
  } # end geometry type check
} # end deployments condition

## copy the basemaps from the full project
# name the QTopo 1:25k basemap and the satellite imagery, for checking tracks offline
basemaps <- c("qtopo_basemap.tif", "esri_imagery.tif")
# if this is the bare test, keep only the imagery
if (v5_only_test) basemaps <- "esri_imagery.tif"
# copy them, noting which ones made it
copied <- file.copy(file.path(source_dir, basemaps), file.path(field_dir, basemaps))
# if either did not copy,
if (!all(copied)) {
  # stop because the map would open with no basemap offline
  stop("Could not copy ", paste(basemaps[!copied], collapse = ", "), " from ", source_dir,
       " in 07_build_field_map.R.\n",
       "Rerun 05_design_hectares.R to rebuild the full QField project.")
} # end basemap check


#
##
### Describe how QField draws each layer ----

## shared settings
crs_ll <- st_crs(4326)
# source string for a reference layer: its own GeoJSON, next to the project
src <- function(lyr) paste0("./", lyr, ".geojson")
# one colour per subgroup, as in the PDF
sub_cols <- hcl.colors(nrow(nvis), "Set 2")

## every layer, top layer first
qgis_layers <- list(
  # where cameras actually went: editable, with a v5 drop-down and an automatic timestamp
  qgis_layer_xml("deployments", "Deployments (record here)",
                 "./deployments.gpkg|layername=deployments", crs_ll,
                 list(kind = "single", geom = "marker", shape = "star", size = 5,
                      fill = "#33A02C", outline = "#000000"),
                 label_field = "deployment_id", read_only = FALSE,
                 field_defaults = c(recorded_at = "now()"),
                 value_maps = list(point_id = sort(v5_points$point_id))),
  # the v5 points, large and labelled because they are the day's targets
  qgis_layer_xml("v5_points", "v5 points (targets)", src("v5_points"), crs_ll,
                 list(kind = "single", geom = "marker", shape = "triangle", size = 5,
                      fill = "#377EB8", outline = "#FFFFFF"),
                 label_field = "point_id"),
  # the flux tower and the A2O recorders, labelled by name
  qgis_layer_xml("flux_tower", "Flux tower", src("flux_tower"), crs_ll,
                 list(kind = "single", geom = "marker", shape = "triangle", size = 4,
                      fill = "#1F78B4", outline = "#000000")),
  qgis_layer_xml("a2o_recorders", "A2O site 61 recorders", src("a2o_recorders"), crs_ll,
                 list(kind = "single", geom = "marker", shape = "star", size = 4,
                      fill = "#6A3D9A", outline = "#FFFFFF"),
                 label_field = "name"),
  # mapped tracks
  qgis_layer_xml("tracks", "Tracks (OSM / QLD)", src("tracks"), crs_ll,
                 list(kind = "single", geom = "line", outline = "#FF7F00", outline_width = 0.8),
                 geometry = "Line"),
  # the property boundary, dashed
  qgis_layer_xml("boundary", "Cadastral parcel", src("boundary"), crs_ll,
                 list(kind = "single", geom = "fill", fill = NULL, outline = "#000000",
                      outline_style = "dash", outline_width = 0.7),
                 geometry = "Polygon"),
  # the subgroups, lightly shaded
  qgis_layer_xml("nvis_subgroups", "NVIS subgroups", src("nvis_subgroups"), crs_ll,
                 list(kind = "categorized", attr = "mvs_code", geom = "fill",
                      categories = data.frame(value = nvis$mvs_code,
                                              label = sprintf("%d %s", nvis$mvs_code, nvis$mvs_name),
                                              fill = substr(sub_cols, 1, 7), alpha = 90,
                                              outline = substr(sub_cols, 1, 7), outline_width = 0.2)),
                 geometry = "Polygon"),
  # satellite imagery and the QTopo basemap at the bottom
  qgis_layer_xml("esri_imagery", "Esri World Imagery", "./esri_imagery.tif", st_crs(crs_utm),
                 list(kind = "raster")),
  qgis_layer_xml("qtopo_basemap", "QTopo 1:25k basemap", "./qtopo_basemap.tif", st_crs(crs_utm),
                 list(kind = "raster"))
) # end layer list
# if this is the bare test, draw only the v5 points over the imagery
if (v5_only_test) {
  # grab the ID of every layer described above
  layer_ids <- vapply(qgis_layers, function(l) l$id, character(1))
  # and keep just the two
  qgis_layers <- qgis_layers[layer_ids %in% c("v5_points", "esri_imagery")]
} # end bare test condition

## open on the property, with a little margin
bb <- st_bbox(st_transform(boundary, crs_utm))
view <- c(bb[["xmin"]] - 300, bb[["ymin"]] - 300, bb[["xmax"]] + 300, bb[["ymax"]] + 300)
# write the project next to its layers
qgs_path <- write_qgis_project(file.path(field_dir, sprintf("%s_%s.qgs", site_name, field_version)),
                               title = paste("Fletcherview field map", field_version),
                               crs = st_crs(crs_utm), layers = qgis_layers, extent = view)
message("Wrote QField project ", qgs_path)


#
##
### Zip the folder for QField's "Import project from ZIP" ----

## zip from outputs/ so the archive holds one top-level folder, as QField expects
zip_path <- paste0(field_dir, ".zip")
# remove an old zip so no stale file survives inside it
unlink(zip_path)
# step into outputs/ for the zip, remembering where we were
old_wd <- setwd(dirname(field_dir))
# zip the folder recursively and quietly
utils::zip(basename(zip_path), files = basename(field_dir), flags = "-r9Xq")
# and step back out
setwd(old_wd)
message("Wrote ", zip_path)
