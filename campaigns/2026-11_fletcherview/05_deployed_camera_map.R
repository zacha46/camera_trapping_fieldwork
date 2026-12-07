### Map where the Fletcherview cameras were actually deployed
## 7 December 2026, after the Fletcherview deployment
# Zachary Amir

### The cameras as deployed, not as planned:
## This script reads the cleaned deployment table written by
## 04_prepare_wimp_deployments.R and maps every camera over satellite imagery, for
## the landholder, the team and the retrieval trip. It writes:
##   a PNG to share, with labels, legend and scale bar drawn inside the map;
##   the same picture as a GeoTIFF, which QField places on its map like a basemap;
##   a GeoPackage of the cameras, which opens on its own in QField, with each
##   camera's metadata on a tap;
##   a summary table of camera counts by group, for the README to point to.

### Inputs and outputs:
## Reads data/processed/full_deployments_20261207.csv, esri_imagery.tif and the
## parcel in fletcherview_v8_layers.gpkg. Writes fletcherview_deployed_cameras_v1.png,
## .tif and .gpkg to outputs/ (all ignored by git, as they carry camera locations) and
## deployment_summary_v1.csv (tracked, no coordinates).


## Load libraries
library(sf)    # For everything spatial
library(terra) # For reading the imagery and writing the GeoTIFF
library(here)  # For project-relative paths so this runs on any machine

## version stamped on every output
map_version <- "v1"
# where this campaign lives
campaign_dir <- here("campaigns", "2026-11_fletcherview")
# the cleaned deployment table from 04_prepare_wimp_deployments.R
deps_path <- file.path(campaign_dir, "data", "processed", "full_deployments_20261207.csv")
# the satellite imagery, in UTM zone 55S
imagery_path <- file.path(campaign_dir, "data", "processed", "esri_imagery.tif")
# the frozen planning layers, for the parcel outline and the flux tower
layers_gpkg <- file.path(campaign_dir, "data", "processed", "fletcherview_v8_layers.gpkg")
# where the outputs go, and the stem of their file names
out_dir <- file.path(campaign_dir, "outputs")
out_stem <- file.path(out_dir, paste0("fletcherview_deployed_cameras_", map_version))
# work in UTM zone 55S, the grid the imagery uses
crs_utm <- 32755

### Which deployment group is the core-hectare trial?
## the core hectare is a separate trial and is drawn apart from the standard sites
core_group <- "Fletcherview_core_hectare_2026-11"


#
##
### First, read and check the deployments ----

# if any input is missing,
missing_inputs <- c(deps_path, imagery_path, layers_gpkg)[
  !file.exists(c(deps_path, imagery_path, layers_gpkg))]
if (length(missing_inputs) > 0) {
  # stop the script because the map needs all three
  stop("Missing input: ", paste(missing_inputs, collapse = ", "), "\n",
       "Run 04_prepare_wimp_deployments.R first; the others are listed in data/raw/README.md.")
} # end input check

# read the cleaned deployment table
deps <- read.csv(deps_path)
# if any camera lacks coordinates,
if (any(is.na(deps$latitude) | is.na(deps$longitude))) {
  # stop the script because a camera would silently vanish from the map
  stop("Some deployments in ", basename(deps_path), " have no coordinates.\n",
       "Fix them in 04_prepare_wimp_deployments.R and rerun it.")
} # end coordinate check
# if a location ID appears twice,
if (any(duplicated(deps$locationID))) {
  # stop the script because each camera must be findable by a unique ID
  stop("Repeated locationID in ", basename(deps_path), ": ",
       paste(unique(deps$locationID[duplicated(deps$locationID)]), collapse = ", "))
} # end duplicate check

## label each camera and its group
# mark which cameras belong to the core-hectare trial
deps$group <- ifelse(deps$deploymentGroups == core_group, "Core hectare", "Standard site")
# shorten the label by dropping the date, so FV20_20261127 shows as FV20
deps$map_label <- sub("_[0-9]{8}$", "", deps$locationID)

## turn the table into points, in latitude and longitude as recorded
cams <- st_as_sf(deps, coords = c("longitude", "latitude"), crs = 4326, remove = FALSE)
# and a copy in UTM metres for drawing over the imagery
cams_utm <- st_transform(cams, crs_utm)


#
##
### Summarise the deployments for the README ----

## count cameras and their first and last start dates by group
summary_tab <- do.call(rbind, lapply(split(deps, deps$group), function(g) {
  data.frame(
    # name the group
    group = g$group[1],
    # count its cameras
    n_cameras = nrow(g),
    # and give its first and last deployment day, local time
    first_deployed = min(substr(g$deploymentStartLocal, 1, 10)),
    last_deployed = max(substr(g$deploymentStartLocal, 1, 10)))
})) # end per group
# add a total row across both groups
summary_tab <- rbind(summary_tab, data.frame(
  group = "All", n_cameras = nrow(deps),
  first_deployed = min(summary_tab$first_deployed),
  last_deployed = max(summary_tab$last_deployed)))
# view the summary, expecting a standard and a core-hectare row plus the total
print(summary_tab)
# save it for the README to point to
write.csv(summary_tab, file.path(out_dir, sprintf("deployment_summary_%s.csv", map_version)),
          row.names = FALSE)


#
##
### Write the cameras as a GeoPackage for QField ----

## keep the columns that help find and recognise a camera in the field
keep_cols <- c("locationID", "map_label", "group", "cameraID", "featureTypeForm",
               "cameraHeight", "cameraHeading", "deploymentStartLocal", "setupBy",
               "habitat", "latitude", "longitude")
# delete any earlier copy, because st_write will not overwrite a GeoPackage layer
unlink(paste0(out_stem, ".gpkg"))
# and write one layer of points in latitude and longitude
st_write(cams[, keep_cols], paste0(out_stem, ".gpkg"), layer = "deployed_cameras",
         quiet = TRUE)


#
##
### Draw the map over the imagery ----

## frame the map on the parcel with a margin, so every camera and the context fit
parcel <- st_transform(st_read(layers_gpkg, layer = "boundary", quiet = TRUE), crs_utm)
# grab the flux tower as a landmark
tower <- st_transform(st_read(layers_gpkg, layer = "flux_tower", quiet = TRUE), crs_utm)
# take the box around the parcel and the cameras together
frame <- st_bbox(c(st_geometry(parcel), st_geometry(cams_utm)))
# and widen it by 300 m on every side
frame <- frame + c(-300, -300, 300, 300)

## crop the imagery to the frame and turn it into a picture R can draw
imagery <- crop(rast(imagery_path), ext(frame["xmin"], frame["xmax"],
                                        frame["ymin"], frame["ymax"]))
# the crop snaps to whole pixels, so adopt the imagery's own edges as the frame
frame[c("xmin", "xmax", "ymin", "ymax")] <- as.vector(ext(imagery))
# grab the red, green and blue values as an array
rgb_values <- as.array(imagery)[, , 1:3]
# paint the few empty pixels at the imagery's edge white, since a picture cannot hold gaps
rgb_values[is.na(rgb_values)] <- 255
# and turn it into a picture, scaled from 0-255 to 0-1
picture <- as.raster(rgb_values / 255)

## size the PNG so one pixel covers the same ground across and down
png_width <- 2400
# the height follows from the frame's shape
png_height <- round(png_width * (frame["ymax"] - frame["ymin"]) / (frame["xmax"] - frame["xmin"]))
# open the PNG
png(paste0(out_stem, ".png"), width = png_width, height = png_height, res = 200)
# fill the whole picture with the map, with no margins, so it can be georeferenced
par(mar = c(0, 0, 0, 0), xaxs = "i", yaxs = "i")
# set up an empty plot spanning exactly the frame
plot.new()
plot.window(xlim = frame[c("xmin", "xmax")], ylim = frame[c("ymin", "ymax")], asp = 1)
# lay the imagery across it
rasterImage(picture, frame["xmin"], frame["ymin"], frame["xmax"], frame["ymax"])
# outline the parcel in red
plot(st_geometry(parcel), border = "#e31a1c", lwd = 2.5, add = TRUE)
# mark the flux tower as a white star
points(st_coordinates(tower), pch = 8, col = "white", cex = 1.6, lwd = 2)

## draw the standard sites as yellow dots, each labelled with its site ID
std <- cams_utm[cams_utm$group == "Standard site", ]
# draw the dots
points(st_coordinates(std), pch = 21, bg = "#ffff33", col = "black", cex = 1.5)
# and label each one just to its upper right, in white so it reads over imagery
text(st_coordinates(std), labels = std$map_label, pos = 4, offset = 0.5,
     col = "white", cex = 0.75, font = 2)

## draw the core-hectare cameras as cyan triangles with one label for the group,
## because the four sit too close together to label one by one at this scale
core <- cams_utm[cams_utm$group == "Core hectare", ]
# draw the triangles
points(st_coordinates(core), pch = 24, bg = "#00e5ff", col = "black", cex = 1.3)
# and label the group just below the cluster, clear of the flux tower beside it
text(mean(st_coordinates(core)[, "X"]), min(st_coordinates(core)[, "Y"]),
     labels = "Core hectare", pos = 1, offset = 0.8, col = "#00e5ff", cex = 0.75, font = 2)

## add the legend, with the title and image credit, in the top-left corner
legend("topleft", inset = 0.01, bg = "white", cex = 0.8,
       title = "Fletcherview camera traps as deployed",
       legend = c("Standard site", "Core hectare (separate trial)", "Flux tower",
                  "Property (Lot 4 DV450)"),
       pch = c(21, 24, 8, NA), pt.bg = c("#ffff33", "#00e5ff", NA, NA),
       col = c("black", "black", "black", "#e31a1c"), lty = c(NA, NA, NA, 1),
       lwd = c(NA, NA, 2, 2.5))
# credit the imagery and the date range in the bottom-right corner
mtext(sprintf("Deployed %s to %s | Imagery: Esri World Imagery | UTM zone 55S",
              summary_tab$first_deployed[summary_tab$group == "All"],
              summary_tab$last_deployed[summary_tab$group == "All"]),
      side = 1, line = -1.2, adj = 0.99, col = "white", cex = 0.6)

## draw a 1 km scale bar and a north arrow in the bottom-left corner
# place the bar 5% in from the left and bottom edges
bar_x <- frame["xmin"] + 0.05 * (frame["xmax"] - frame["xmin"])
bar_y <- frame["ymin"] + 0.05 * (frame["ymax"] - frame["ymin"])
# draw the bar, 1000 m long since the map is in metres
segments(bar_x, bar_y, bar_x + 1000, bar_y, col = "white", lwd = 4)
# label it
text(bar_x + 500, bar_y, "1 km", pos = 3, col = "white", cex = 0.75, font = 2)
# draw the north arrow above the bar, since the UTM grid runs north-up
arrows(bar_x, bar_y + 250, bar_x, bar_y + 650, col = "white", lwd = 3, length = 0.1)
# and label it
text(bar_x, bar_y + 650, "N", pos = 3, col = "white", cex = 0.8, font = 2)
# close the PNG
invisible(dev.off())


#
##
### Turn the PNG into a GeoTIFF that QField can place on its map ----

## the PNG fills the frame exactly, so its corners are the frame's corners
# read it back; the warning that a PNG has no extent is expected, as we set one below
map_tif <- suppressWarnings(rast(paste0(out_stem, ".png")))
# keep the red, green and blue bands, dropping any transparency band
map_tif <- map_tif[[1:3]]
## an 8-bit GeoTIFF reserves 255 to mean "no data", which would punch see-through holes
## in white and yellow, so cap values at 254, a difference the eye cannot see
map_tif <- clamp(map_tif, lower = 0, upper = 254)
# give it the frame's position on the ground
ext(map_tif) <- ext(frame["xmin"], frame["xmax"], frame["ymin"], frame["ymax"])
# and its coordinate system
crs(map_tif) <- paste0("EPSG:", crs_utm)
# write it as a compressed 8-bit GeoTIFF, the kind QField has always loaded
writeRaster(map_tif, paste0(out_stem, ".tif"), datatype = "INT1U", overwrite = TRUE,
            gdal = c("COMPRESS=LZW"))

# view where everything went
message(sprintf("Wrote %s.png, .tif and .gpkg, and deployment_summary_%s.csv",
                out_stem, map_version))
