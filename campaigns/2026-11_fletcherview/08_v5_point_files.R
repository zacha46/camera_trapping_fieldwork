### Write the v5 points as plain files, and a QField test of four ways to load them
## 25 November 2026, Fletcherview Research Station, QLD
# Zachary Amir

### Why this script exists:
## QField on iOS reports the v5 layer as invalid even in a project holding nothing but
## the v5 points and the Esri imagery. This script writes the points as a CSV and a
## KML, which need no QField, and a test project with the same points in three file
## formats beside a layer known to load. Which layers QField marks invalid says whether
## the fault is the data, the file name or the format.

### Inputs and outputs:
## Reads outputs/qfield_v8/ from 05_design_hectares.R. Writes outputs/v5_points_v8.csv,
## outputs/v5_points_v8.kml and outputs/qfield_v8_v5variants/ with its zip.


## Load libraries
library(tidyverse) # For basic data wrangling
library(sf)        # For everything spatial
library(here)      # For project-relative paths so this runs on any machine

## Load the site settings and the shared helpers this script uses
source(here("campaigns", "2026-11_fletcherview", "v6_site_config.R"))
source(here("R", "qgis_layer_xml.R"))
source(here("R", "write_qgis_project.R"))
source(here("R", "write_kml_points.R"))

# where the full QField project from 05 sits
source_dir <- file.path(campaign_dir, "outputs", paste0("qfield_", design_version))
# where the outputs go
out_dir <- file.path(campaign_dir, "outputs")
# if the full project is missing,
if (!dir.exists(source_dir)) {
  # stop because the points and the control layer are copied from it
  stop("No QField project at ", source_dir, "\n",
       "Run campaigns/2026-11_fletcherview/05_design_hectares.R first.")
} # end source check


#
##
### Read the v5 points ----

## rebuild the points from their lat and lon columns
v5_points <- st_read(file.path(source_dir, "v5_points.gpkg"), layer = "v5_points", quiet = TRUE) |>
  # drop the geometry read from the file
  st_drop_geometry() |>
  # keep the columns worth carrying into the field
  select(point_id, lat, lon, access, move_m) |>
  # and make fresh point geometry from the lat and lon columns
  st_as_sf(coords = c("lon", "lat"), crs = 4326, remove = FALSE)
# how many points? expecting the 30 v5 sites
message(sprintf("%d v5 points read, %d with no point_id", nrow(v5_points),
                sum(is.na(v5_points$point_id))))


#
##
### Write the plain files that need no QField ----

## a CSV of IDs and coordinates, for typing into any GPS or map app
csv_path <- file.path(out_dir, sprintf("v5_points_%s.csv", design_version))
write.csv(st_drop_geometry(v5_points), csv_path, row.names = FALSE)
message("Wrote ", csv_path)

## a KML with the property outline, for Google Earth or a phone's map app
# grab the property outline from the full project
boundary <- st_read(file.path(source_dir, "boundary.gpkg"), layer = "boundary", quiet = TRUE)
# write the points in one blue folder, each pop-up listing its access note and move
kml_path <- write_kml_points(
  # every point shares one status so they sit in one folder
  points = mutate(v5_points, status = "v5 target"),
  file = file.path(out_dir, sprintf("v5_points_%s.kml", design_version)),
  status_colours = c("v5 target" = "#377EB8"),
  description_cols = c("point_id", "access", "move_m"),
  # and the property outline
  boundary = boundary, boundary_name = "Cadastral parcel (Lot 4 DV450)",
  doc_name = "Fletcherview v5 points")
message("Wrote ", kml_path)


#
##
### Write the QField test of four ways to load the points ----

## start the test folder fresh so stale files never linger
variants_dir <- file.path(out_dir, sprintf("qfield_%s_v5variants", design_version))
unlink(variants_dir, recursive = TRUE)
# and make it again, empty
dir.create(variants_dir)

### The four layers:
## A, B and C hold the same v5 points under new file names in three formats; the
## control is the A2O recorders file from qfield_v8, copied unchanged, which loads
# A: GeoPackage, read by the OGR provider
st_write(v5_points, file.path(variants_dir, "targets_a.gpkg"), layer = "targets_a", quiet = TRUE)
# B: KML, read by the OGR provider
st_write(v5_points, file.path(variants_dir, "targets_b.kml"), layer = "targets_b",
         driver = "KML", quiet = TRUE)
# C: CSV, read by QGIS's own delimited-text provider, which uses no GDAL
write.csv(st_drop_geometry(v5_points), file.path(variants_dir, "targets_c.csv"), row.names = FALSE)
# control: copy the A2O recorders file and the imagery byte for byte
copied <- file.copy(file.path(source_dir, c("a2o_recorders.gpkg", "esri_imagery.tif")),
                    variants_dir)
# if either did not copy,
if (!all(copied)) {
  # stop because the test needs its control layer and backdrop
  stop("Could not copy the A2O recorders or the imagery from ", source_dir,
       " in 08_v5_point_files.R.\n",
       "Rerun 05_design_hectares.R to rebuild the full QField project.")
} # end copy check

## describe each layer, top first, each in its own colour and shape
crs_ll <- st_crs(4326)
# the CSV layer, built by the same helper and then pointed at the delimited-text provider
layer_c <- qgis_layer_xml("targets_c", "C: v5 points (CSV)",
                          paste0("file:./targets_c.csv?type=csv&xField=lon&yField=lat",
                                 "&crs=EPSG:4326&spatialIndex=no&subsetIndex=no&watchFile=no"),
                          crs_ll,
                          list(kind = "single", geom = "marker", shape = "square", size = 3,
                               fill = "#00FFFF", outline = "#000000"))
# swap the provider the helper wrote for vector layers
layer_c$provider <- "delimitedtext"
layer_c$xml <- sub("<provider encoding=\"UTF-8\">ogr</provider>",
                   "<provider encoding=\"UTF-8\">delimitedtext</provider>", layer_c$xml, fixed = TRUE)
# all five layers
qgis_layers <- list(
  layer_c,
  qgis_layer_xml("targets_b", "B: v5 points (KML)", "./targets_b.kml|layername=targets_b", crs_ll,
                 list(kind = "single", geom = "marker", shape = "circle", size = 4,
                      fill = "#FFFF33", outline = "#000000")),
  qgis_layer_xml("targets_a", "A: v5 points (GeoPackage)", "./targets_a.gpkg|layername=targets_a",
                 crs_ll,
                 list(kind = "single", geom = "marker", shape = "triangle", size = 6,
                      fill = "#E41A1C", outline = "#FFFFFF"),
                 label_field = "point_id"),
  # the control, styled exactly as in qfield_v8
  qgis_layer_xml("a2o_recorders", "Control: A2O recorders", "./a2o_recorders.gpkg|layername=a2o_recorders",
                 crs_ll,
                 list(kind = "single", geom = "marker", shape = "star", size = 5,
                      fill = "#6A3D9A", outline = "#FFFFFF"),
                 label_field = "name"),
  qgis_layer_xml("esri_imagery", "Esri World Imagery", "./esri_imagery.tif", st_crs(crs_utm),
                 list(kind = "raster"))
) # end layer list

## open on the property, with a little margin
bb <- st_bbox(st_transform(boundary, crs_utm))
view <- c(bb[["xmin"]] - 300, bb[["ymin"]] - 300, bb[["xmax"]] + 300, bb[["ymax"]] + 300)
# write the project next to its layers
qgs_path <- write_qgis_project(file.path(variants_dir, sprintf("%s_%s_v5variants.qgs", site_name,
                                                               design_version)),
                               title = "Fletcherview v5 load test",
                               crs = st_crs(crs_utm), layers = qgis_layers, extent = view)
message("Wrote QField project ", qgs_path)

## zip from outputs/ so the archive holds one top-level folder, as QField expects
zip_path <- paste0(variants_dir, ".zip")
# remove an old zip so no stale file survives inside it
unlink(zip_path)
# step into outputs/ for the zip, remembering where we were
old_wd <- setwd(out_dir)
# zip the folder recursively and quietly
utils::zip(basename(zip_path), files = basename(variants_dir), flags = "-r9Xq")
# and step back out
setwd(old_wd)
message("Wrote ", zip_path)
