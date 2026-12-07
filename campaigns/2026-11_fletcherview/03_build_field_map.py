### Write the two QField projects for the Fletcherview map, using QGIS itself
## 7 December 2026, after the Fletcherview deployment
# Zachary Amir

### Run by 03_build_field_map.R, not on its own:
## The R script gathers the layers and basemaps into one folder, then runs this file in
## the Python that ships with QGIS, passing that folder. This file only arranges, styles
## and labels the layers, then saves two projects beside the data with relative paths:
##   fletcherview_full.qgz   every layer, so the design strategies can be compared
##   fletcherview_field.qgz  only what is needed to find sites and record cameras
## It then reopens both projects and stops with an error if any layer is invalid.

import os
import sys

from qgis.core import (
    QgsApplication, QgsProject, QgsVectorLayer, QgsRasterLayer,
    QgsCoordinateReferenceSystem, QgsCoordinateTransform, QgsReferencedRectangle,
    QgsMarkerSymbol, QgsLineSymbol, QgsFillSymbol,
    QgsCategorizedSymbolRenderer, QgsRendererCategory,
    QgsPalLayerSettings, QgsTextFormat, QgsTextBufferSettings,
    QgsVectorLayerSimpleLabeling)
from qgis.PyQt.QtGui import QColor


## start QGIS without a screen, from the app installed on this Mac
QgsApplication.setPrefixPath("/Applications/QGIS.app/Contents/MacOS", True)
# make the QGIS application object, with no window (False)
app = QgsApplication([], False)
# and load its data providers, so it can read GeoPackages and GeoTIFFs
app.initQgis()

## grab the map folder the R script passed in
map_dir = sys.argv[1]
# name the GeoPackage that holds every vector layer
gpkg = os.path.join(map_dir, "fletcherview_layers.gpkg")
# work in UTM zone 55S, the grid the imagery and QTopo already use
project_crs = QgsCoordinateReferenceSystem("EPSG:32755")


#
##
### Styles: one small function per kind of symbol ----

def label_by(layer, field, size=9):
    """Label each feature with one field, in dark text with a white halo."""
    # make a text format with the given size
    text = QgsTextFormat()
    text.setSize(size)
    # add a white halo so labels read over imagery
    halo = QgsTextBufferSettings()
    halo.setEnabled(True)
    halo.setSize(1)
    halo.setColor(QColor("white"))
    text.setBuffer(halo)
    # set the label to come from the field
    settings = QgsPalLayerSettings()
    settings.fieldName = field
    settings.enabled = True
    settings.setFormat(text)
    # and switch labelling on for the layer
    layer.setLabeling(QgsVectorLayerSimpleLabeling(settings))
    layer.setLabelsEnabled(True)


def points(layer, colour, shape="circle", size="3"):
    """Draw points as one simple marker with a black outline."""
    layer.renderer().setSymbol(QgsMarkerSymbol.createSimple(
        {"name": shape, "color": colour, "size": size, "outline_color": "black"}))


def lines(layer, colour, width="0.8", style="solid"):
    """Draw lines in one colour, width and dash style."""
    layer.renderer().setSymbol(QgsLineSymbol.createSimple(
        {"color": colour, "width": width, "line_style": style}))


def outline(layer, colour, width="0.8", style="solid"):
    """Draw polygons as an outline only, with no fill, so imagery shows through."""
    layer.renderer().setSymbol(QgsFillSymbol.createSimple(
        {"style": "no", "outline_color": colour, "outline_width": width,
         "outline_style": style}))


def categories(layer, field, colours, kind):
    """Colour features by the values of one field, one category per value."""
    # grab the distinct values of the field, sorted so colours are stable between runs
    values = sorted(layer.uniqueValues(layer.fields().indexOf(field)))
    # init an empty list to store one category per value
    cats = []
    # for each value,
    for i, value in enumerate(values):
        # pick its colour, cycling through the list if there are more values than colours
        colour = colours[i % len(colours)]
        # make the symbol for a point or a polygon layer
        if kind == "point":
            symbol = QgsMarkerSymbol.createSimple(
                {"name": "circle", "color": colour, "size": "3", "outline_color": "black"})
        else:
            symbol = QgsFillSymbol.createSimple(
                {"color": colour, "outline_color": colour, "outline_width": "0.2"})
        # and save the category, labelled with the value in the legend
        cats.append(QgsRendererCategory(value, symbol, str(value)))
    # end per value
    # swap in the categorised renderer
    layer.setRenderer(QgsCategorizedSymbolRenderer(field, cats))


#
##
### Load and style every layer ----

def vector(layer_name, title):
    """Load one layer from the GeoPackage; stop if QGIS cannot read it."""
    # point QGIS at the layer inside the GeoPackage
    layer = QgsVectorLayer(f"{gpkg}|layername={layer_name}", title, "ogr")
    # if QGIS cannot read it,
    if not layer.isValid():
        # stop the build because the project would carry a broken layer
        sys.exit(f"QGIS could not read layer '{layer_name}' from {gpkg}")
    return layer


def raster(file_name, title):
    """Load one basemap GeoTIFF; stop if QGIS cannot read it."""
    # point QGIS at the GeoTIFF in the map folder
    layer = QgsRasterLayer(os.path.join(map_dir, file_name), title)
    # if QGIS cannot read it,
    if not layer.isValid():
        # stop the build because the project would carry a broken layer
        sys.exit(f"QGIS could not read basemap {file_name} in {map_dir}")
    return layer


def load_layers():
    """Load and style every layer, returned by a short key."""
    # init an empty dictionary to store the layers
    lyr = {}

    ## basemaps
    lyr["imagery"] = raster("esri_imagery.tif", "Esri imagery")
    lyr["qtopo"] = raster("qtopo_basemap.tif", "QTopo 1:25k")

    ## vegetation: NVIS subgroups filled by subgroup and half see-through
    lyr["nvis"] = vector("nvis_subgroups", "NVIS subgroups")
    categories(lyr["nvis"], "mvs_name", kind="polygon", colours=[
        "#1b9e77", "#d95f02", "#7570b3", "#e7298a", "#66a61e", "#e6ab02", "#a6761d",
        "#666666"])
    lyr["nvis"].setOpacity(0.45)
    ## regional ecosystems outlined and labelled by RE code
    lyr["re"] = vector("re_polygons", "Regional ecosystems")
    outline(lyr["re"], "#555555", width="0.3")
    label_by(lyr["re"], "re", size=7)

    ## access: the parcel, tracks and the creek that may close in the wet
    lyr["boundary"] = vector("boundary", "Cadastral parcel")
    outline(lyr["boundary"], "#e31a1c", width="1.2")
    lyr["tracks"] = vector("tracks", "Tracks (OSM and QLD)")
    lines(lyr["tracks"], "#ffffff", width="0.8")
    lyr["creek"] = vector("access_barrier", "Lolworth Creek crossing")
    lines(lyr["creek"], "#1f78b4", width="1.2", style="dash")
    label_by(lyr["creek"], "name")

    ## design strategies, coloured so they can be told apart when several are on
    lyr["v4"] = vector("v4_grid", "v4 grid (800 m)")
    categories(lyr["v4"], "status", kind="point",
               colours=["#bdbdbd", "#fdae61", "#2c7bb6"])
    label_by(lyr["v4"], "point_id", size=8)
    lyr["v8"] = vector("v8_hectares", "v8 hectares")
    outline(lyr["v8"], "#33a02c", width="1")
    label_by(lyr["v8"], "map_label", size=8)
    lyr["guides"] = vector("v8_camera_guides", "v8 camera guides")
    points(lyr["guides"], "#b2df8a", size="2")
    label_by(lyr["guides"], "guide_id", size=7)
    lyr["backups"] = vector("v8_backup_hectares", "v8 backup hectares")
    outline(lyr["backups"], "#33a02c", width="1", style="dash")
    label_by(lyr["backups"], "map_label", size=8)

    ## field: the points navigated to, fixed sensors, and the cameras recorded
    lyr["v5"] = vector("v5_points", "v5 points (on tracks)")
    points(lyr["v5"], "#ffff33", size="3.5")
    label_by(lyr["v5"], "point_id")
    lyr["tower"] = vector("flux_tower", "Flux tower")
    points(lyr["tower"], "#e31a1c", shape="star", size="5")
    label_by(lyr["tower"], "name")
    lyr["a2o"] = vector("a2o_recorders", "A2O recorders")
    points(lyr["a2o"], "#984ea3", shape="diamond", size="3.5")
    label_by(lyr["a2o"], "name", size=8)
    lyr["deployments"] = vector("deployments", "Deployments (record here)")
    points(lyr["deployments"], "#00ffff", shape="triangle", size="4.5")
    label_by(lyr["deployments"], "point_id")

    ## every layer except deployments is read-only, so nothing is edited by accident
    for key, layer in lyr.items():
        # skip the basemaps, which cannot be edited anyway, and the deployments layer
        if isinstance(layer, QgsVectorLayer) and key != "deployments":
            layer.setReadOnly(True)
    # end per layer
    return lyr


#
##
### Build and save one project ----

def build_project(file_name, title, groups):
    """Save one project holding the given groups of (layer key, shown at start)."""
    # start from an empty project
    project = QgsProject.instance()
    project.clear()
    # give it a title and work in UTM 55S
    project.setTitle(title)
    project.setCrs(project_crs)
    # load fresh copies of every layer for this project
    lyr = load_layers()
    # grab the layer panel's root, where the groups go
    root = project.layerTreeRoot()
    # for each group, in panel order from top to bottom,
    for group_name, members in groups:
        # add the group to the panel
        group = root.addGroup(group_name)
        # for each layer in the group,
        for key, shown in members:
            # add the layer to the project without putting it in the panel twice
            project.addMapLayer(lyr[key], False)
            # put it in its group, and switch it on or off for the opening view
            group.addLayer(lyr[key]).setItemVisibilityChecked(shown)
        # end per layer
    # end per group

    ## open on the parcel with a little margin
    to_project = QgsCoordinateTransform(lyr["boundary"].crs(), project_crs, project)
    extent = to_project.transformBoundingBox(lyr["boundary"].extent())
    extent.grow(500)
    project.viewSettings().setDefaultViewExtent(QgsReferencedRectangle(extent, project_crs))

    # save the project beside the data, with relative paths so the folder can move
    path = os.path.join(map_dir, file_name)
    if not project.write(path):
        sys.exit(f"QGIS could not save {path}: {project.error()}")
    print(f"Saved {file_name}", flush=True)
    return path


## the full map: every layer, design strategies off at the start so they can be compared
full = build_project("fletcherview_full.qgz", "Fletcherview: full plan", [
    ("Field", [("deployments", True), ("v5", True), ("tower", True), ("a2o", True)]),
    ("Design strategies", [("v8", False), ("backups", False), ("guides", False),
                           ("v4", False)]),
    ("Access", [("creek", True), ("tracks", True), ("boundary", True)]),
    ("Vegetation", [("nvis", True), ("re", False)]),
    ("Basemaps", [("imagery", True), ("qtopo", False)]),
])

## the field map: only what is needed to find sites and record cameras
field = build_project("fletcherview_field.qgz", "Fletcherview: field map", [
    ("Field", [("deployments", True), ("v5", True), ("tower", True), ("a2o", True)]),
    ("Access", [("creek", True), ("tracks", True), ("boundary", True)]),
    ("Vegetation", [("nvis", True)]),
    ("Basemaps", [("imagery", True), ("qtopo", False)]),
])


#
##
### Reopen both projects and check every layer is valid ----

# init a count of invalid layers
n_invalid = 0
# for each saved project,
for path in (full, field):
    # read it back from disk, as QField will
    project = QgsProject.instance()
    project.clear()
    project.read(path)
    # for each layer in it,
    for layer in project.mapLayers().values():
        # say whether it loaded
        state = "ok" if layer.isValid() else "INVALID"
        print(f"  {os.path.basename(path)}: {layer.name()} ... {state}", flush=True)
        # and count it if not
        n_invalid += 0 if layer.isValid() else 1
    # end per layer
# end per project

## release the GeoPackage before leaving, so no lock files ride along in the zip
QgsProject.instance().clear()
# leave without QGIS's own shutdown, which crashes when run without a screen;
# a non-zero exit tells the R script that a layer is invalid
os._exit(1 if n_invalid > 0 else 0)
