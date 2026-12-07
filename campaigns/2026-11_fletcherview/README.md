# 2026-11 Fletcherview camera trap campaign

Camera trap survey of the TERN Fletcherview Tropical Rangeland SuperSite (JCU
Fletcherview Research Station, about 30 km north of Charters Towers, QLD), deployed in
late November 2026 for about three months. The survey links animal activity, especially
grazing pressure, to the OzFlux eddy covariance tower (AU-Fle) and the A2O acoustic
recorders on the station.

This README is the campaign's decisions log. It records what was planned, what was
done in the field and why. The scripts record how. Derived numbers live in the
summary tables in `outputs/`, not in this file:

- `wind_summary_v1.csv`, `wind_sectors_v1.csv`: the tower's wind record and footprint
  sectors.
- `design_summary_v8.csv`, `nvis_areas_v8.csv`, `hectares_v8.csv`,
  `backup_hectares_v8.csv`, `hectare_distances_v8.csv`, `design_comparison_v8.csv`,
  `design_mcp_v8.csv`: the final plan. These are parcel and subgroup areas, the
  hectares and their backups, and the comparison of the v4 grid, v5 points and v8
  hectares.
- `epicollect_corrections_20261207.csv`: every value corrected in the EpiCollect
  export, with its old and new value.
- `epicollect_qc_summary_20261207.csv`: checks on the corrected EpiCollect export.
- `deployment_summary_v1.csv`: cameras deployed in each group, with first and last
  deployment days.
- `fletcherview_v8.pdf`: maps of the final plan over imagery, with its tables.

Outputs written from December 2026 onwards carry the date their rules were settled
(`_YYYYMMDD`) instead of a `_vN` number. The planning outputs keep their `_v1` and
`_v8` names.

The method used here, rewritten for any landscape, is in
[`templates/deployment_planning_guide.md`](../../templates/deployment_planning_guide.md).

## What happened in the field

Cameras went out in two groups:

- **Standard plan.** One camera per site, with neighbouring sites 800 m to 1 km apart.
  The v5 points and the NVIS subgroups served as candidates on the map. Access tracks
  and fences with gates decided the final position of each camera, because a camera has
  to be reached again for retrieval. Placement varied between on track and off track,
  as did other deployment settings, so this pilot can compare what each method detects.
- **Core hectare.** Four cameras in the TERN core hectare, inside the flux tower's wind
  footprint. This is a separate trial within broader TERN monitoring that departs from
  the standard plan. It is deployed for comparison with the standard sites, and its
  results are kept apart from theirs.

Many of the tracks driven showed in Google Maps through CarPlay, but not all of them,
and some roads in Google Maps did not exist on the ground. Satellite imagery and online
maps are therefore a starting point for finding tracks, and every track must be
confirmed on the ground.

Each camera was recorded twice:

- in **EpiCollect**, which holds the deployment metadata;
- in **QField**, which holds a point and its `point_id`, so the camera can be found
  again and the deployments can be mapped.

The QField record is `data/raw/qfield/qfield_deployments_20261207.gpkg`. EpiCollect is
the record of where each camera is, because it stores the accuracy of each GPS fix;
QField served only as a check on it. The corrected deployment table is
`data/processed/full_deployments_20261207.csv`, and the camera counts by group are in
`outputs/deployment_summary_v1.csv`.

### Settings shared by every camera

Every camera was a Bushnell set the same way. The Camtrap DP fields among these settings
are written on every deployment, even though they do not vary, so the database can
compare them across projects:

- camera delay: 5 s;
- camera model: not yet known (see "Open items").

The settings below are not Camtrap DP fields. They are recorded here once and left off
the WIMP deployments, so no deployment carries a tag identical on every camera:

- photos per trigger: 3;
- flash: low-glow (red infrared);
- batteries: alkaline;
- trigger sensitivity: the camera's baseline, which cannot be changed;
- no python locks were used.

The SD card in each camera carries the camera's number, so the SD card number is
dropped as a duplicate of the camera ID.

## How to run

From the repository root, after placing the raw inputs listed in
[`data/raw/README.md`](data/raw/README.md):

```sh
Rscript campaigns/2026-11_fletcherview/01_wind_footprint.R
Rscript campaigns/2026-11_fletcherview/02_water_and_basemap.R   # needs internet and a system GDAL
Rscript campaigns/2026-11_fletcherview/03_build_field_map.R      # needs QGIS desktop
Rscript campaigns/2026-11_fletcherview/04_prepare_wimp_deployments.R  # after the field days
Rscript campaigns/2026-11_fletcherview/05_deployed_camera_map.R  # after 04
```

`02_water_and_basemap.R` reads the QTopo GeoPDFs with the command-line GDAL tools,
because the GDAL bundled with the CRAN builds of sf and terra cannot read PDFs. On
macOS, `brew install gdal` provides them. Its outputs are cached in `data/processed/`.

`04_prepare_wimp_deployments.R` reads the EpiCollect deployment export from
`data/raw/epicollect/`, corrects it and writes WIMP upload rows to `data/processed/`.
It sources `sync_wimp_deployments()` from camDB's `code_monitor_crosswalk`, at the
local path set in `camdb_repo` at the top of the script. It posts to WIMP only when `run_live_wimp_post` is
`TRUE`. The sync sends only the deployments the project does not already hold, so a
rerun is safe. The API key is read from the `WIMP_API_TESTING` environment variable.

Coordinate-bearing files (GeoPackages, the QField project, point tables) stay local and
are never committed.

## Field map in QField

`03_build_field_map.R` builds one folder, `outputs/qfield_map_v1/`, zipped as
`qfield_map_v1.zip`. R gathers every planning layer into one GeoPackage and copies the
imagery and QTopo basemap beside it. It then runs `03_build_field_map.py` in the Python
that ships with QGIS, which arranges, styles and labels the layers and saves two
projects:

| Project | Layers |
|---|---|
| `fletcherview_full.qgz` | every layer: v4 grid, v5 points, v8 hectares, guides and backups (off at the start, to compare strategies), NVIS, regional ecosystems, tracks, Lolworth Creek, parcel, tower, A2O recorders, deployments, imagery and QTopo |
| `fletcherview_field.qgz` | what is needed to find sites and record cameras: v5 points, NVIS, tracks, Lolworth Creek, parcel, tower, A2O recorders, deployments, imagery and QTopo |

To use it, import the zip in QField ("Import project from ZIP" on iOS) and open either
project; both write to the same `deployments` layer. To log a camera, add a point to
`deployments` and type its `point_id`, the same ID used in EpiCollect. Every other layer
is read-only.

Before zipping, the Python file reopens both projects and stops if any layer is invalid.
ZDA confirmed on 7 December 2026 that both projects open in QGIS desktop and in QField
on iOS, with every layer showing and toggling.

**Tracks are the weak layer.** OpenStreetMap and the Queensland roads and tracks layer
cover almost none of the station's tracks. Microsoft's road lines mined from satellite
imagery (2025) were checked and added nothing on the parcel. The many tracks visible on
the imagery were not traced. The guide makes track data a priority for future
campaigns.

## Map of the deployed cameras

`05_deployed_camera_map.R` maps the cameras as deployed, read from the cleaned
deployment table, for the landholder, the team and the retrieval trip. It writes three
files to `outputs/`, all ignored by git:

| File | Use |
|---|---|
| `fletcherview_deployed_cameras_v1.png` | to share: every camera over the imagery, standard sites labelled by site ID and the core hectare as one labelled cluster, with the parcel, flux tower, legend and a 1 km scale bar |
| `fletcherview_deployed_cameras_v1.tif` | the same picture as a GeoTIFF, which QField places on its map like a basemap |
| `fletcherview_deployed_cameras_v1.gpkg` | one point per camera, which opens on its own in QField; tapping a camera shows its ID, camera, feature, height, heading, start time and who set it |

## How the plan was made

The plan went through several versions before deployment. Each step below is
described by its final rules. The code that built the grid and hectare designs has been removed from
the folder, but it stays in the git history: the v4 grid at commit `7045670`, and the
v6 to v8 hectare design at commit `850d9c5`. The final layers are frozen in
`data/processed/fletcherview_v8_layers.gpkg`:

- the cadastral parcel, NVIS subgroups, regional ecosystems and tracks;
- the v4 grid and v5 points;
- the v8 hectares, camera guides and backup hectares;
- the Lolworth Creek line, the flux tower, the A2O recorders and an empty
  deployments layer.

### Where the tower looks (`01_wind_footprint.R`)

The tower measures fluxes from the land upwind of it, so the footprint is set by the
direction the wind blows *from*. The analysis uses the OzFlux L3 half-hourly record
from 2023 to July 2025. It keeps only half-hours that passed every OzFlux QC check
(`Wd_QCFlag == 0`), had a valid bearing and had wind faster than 0.5 m/s. Daytime is
incoming shortwave radiation above 10 W/m². Directions are binned into 16 sectors of
22.5° and summarised by the circular mean and the mean resultant length R.

In the deployment season (November to February, daytime), the wind comes mostly from
the north-east to east. The footprint is therefore taken as the arc from 10° to 125°
(NNE to ESE) from the tower. The 2025 season contributes only January and February,
because the 2025 file ends in July (see the per-year rows of `wind_summary_v1.csv`).
Tower height is 25 m and canopy height 12 m (OzFlux metadata).

### Mapped water and basemap (`02_water_and_basemap.R`)

Hydrography comes from the Queensland Government "Water courses and bodies" service
(© State of Queensland, CC BY 4.0). The basemap is QTopo 1:25k sheets 8158-31 and
8158-32, cropped to their map frames and mosaicked.

### v1 to v4: an 800 m grid on the tower

The first design was a square 800 m grid in UTM 55S with a node on the tower, clipped
to a property outline traced from a satellite screenshot. Each node had a field status:

- `footprint`: inside the wind wedge plus a 200 m strip;
- `main`;
- `backup`: near a mapped river or creek channel, or thinned out of the far downwind
  block, and ranked by how much it would enlarge the cameras' minimum convex polygon.

Each camera was to go on the best tree within about 100 m of its node.

### v5: the collaborator's points on tracks

A collaborator moved the grid nodes onto tracks seen in satellite imagery. The result
was a register of points in `data/raw/Fletcherview_Camera_Trap_Survey.docx`. These v5
points are what the field team navigated to.

### v6 to v8: hectares stratified by vegetation

v6 replaced the grid with 1 ha plots (100 × 100 m) stratified by NVIS 6.0 extant Major
Vegetation Subgroups on the cadastral parcel (Lot 4 on DV450):

- two hectares per subgroup covering at least 1 km² of the parcel, each crossed by a
  track where possible;
- replicates of one subgroup about 1 km apart.

v7 moved the A2O hectares onto the wet-season recorders. v8 added backup hectares for
the three hectares beyond Lolworth Creek, a crossing that may close in the wet season.
The rules and results are in the v8 tables and PDF.

The hectare design was not deployed as drawn. In the field, the vegetation strata were
sampled with one camera per site along accessible tracks (see "What happened in the
field").

## Decisions log

**2026-11-19: v1 reproduced in R (ZDA with Claude Code).** Design v1 was first built in
a chat session in Python with no saved code. The R scripts reproduced every v1 wind
statistic and grid node, with positions to within 0.1 m. The tower position from v1
(−19.887232, 146.188908) was kept. It differs from the OzFlux metadata by about 25 m,
which is small next to the grid spacing.

**2026-11-19: v2 to v4, grid rules settled after loading the maps in QField (ZDA).**

- The water rule is 250 m from the Burdekin River channel and 150 m from other mapped
  creek channels. The earlier 500 m rule left too few cameras.
- The footprint is widened by 200 m, because the wind sometimes blows from other
  directions.
- One ranked backup list replaces two overlapping categories, and "core" is renamed
  "main", because "core" means something else to the flux community.
- FV04 moved off the Burdekin bank.

**2026-11-25: v6, stratified hectares on the cadastral parcel (ZDA with Claude Code).**
The cadastral parcel replaces the traced outline. Public track data barely cover the
property, so ZDA chose to treat each v5 point as a point on a track. The TERN core plot's
corners are not published, so a placeholder square sits just south of the tower.

**2026-11-25: EpiCollect export to WIMP rows (ZDA with Claude Code).**

- The location ID is the key, because WIMP's sync matches on location name, so each ID
  must be unique within the campaign.
- Start times are AEST wall-clock time in the form and are converted to UTC.
- Feature and bait choices are translated to the Camtrap DP and WIMP labels that the
  camDB crosswalk uses.

**2026-11-25: v7, A2O hectares on the wet-season recorders (ZDA with Claude Code).**
The A2O point used in v6 fell on the station buildings. One hectare now sits on each
wet-season recorder, taken from handheld GPS fixes. Neither recorder is near a track, so
both hectares are exempt from the access rule.

**2026-11-25: v8, backups beyond Lolworth Creek (ZDA with Claude Code).** The creek may
close in the wet season and cut off three hectares. Each has a backup on the tower side,
to be used only if the crossing is closed.

**2026-11-25 and 26: the field map on the phone.** QField on iOS would not show the v5
points, flux tower, tracks or cadastral parcel from any project file written by R. The
cause was never found. A GeoPackage opened directly in QField showed points, but not
when it also held imagery. In the field, the team therefore used two files: a GeoPackage
of the v5 points, A2O recorders and an editable deployments layer to record cameras,
and the earlier QField project to see the NVIS subgroups.

**2026-12-07: the field map is built by QGIS (ZDA with Claude Code).** QGIS desktop is
now installed, so QGIS writes the project files instead of R. Every layer carries an
explicit geometry type, and the tracks layer no longer mixes the v5 points in with its
lines. One import now holds a full and a streamlined project, and both work on the
phone (see "Field map in QField"). The rule for every campaign: build QField projects
with QGIS, check every layer is valid on the computer, then test on the phone before
relying on the map.

**2026-12-07: back from the field; folder stripped to what was used (ZDA with Claude
Code).** Deployment followed access tracks and gates, with one camera per site 800 m to
1 km apart, plus the core-hectare trial. The grid and hectare design scripts, the
failed field-map scripts and all superseded outputs were removed. They remain in the
git history. The method, updated with what the field showed, is in
`templates/deployment_planning_guide.md`.

**2026-12-07: the EpiCollect export corrected and sent to WIMP (ZDA with Claude
Code).** The script corrects the export before converting it, and every change is
listed in `outputs/epicollect_corrections_20261207.csv`. Each correction names the
value it expects to replace, so an entry later fixed in EpiCollect stops the script
instead of being overwritten.

- Camera heights. The form refused heights under 1 m while the low cameras went out,
  so the team entered 1 m (or 0 m) and typed the real height in the comments. The
  heights are taken from the comments, and the notes are removed from them.
- Camera IDs are `AWT` plus the camera number, and "Elisa" is corrected to "Elise".
- Standard site IDs follow `FV##_YYYYMMDD`, with the date taken from the form's start
  date. The rule also corrected one ID typed with the wrong deployment date.
- The core-hectare cameras go in their own deployment group,
  `Fletcherview_core_hectare_2026-11`, because they are a separate trial.
- The shared camera settings are filled or dropped as described under "Settings shared
  by every camera".
- QField was compared with EpiCollect by nearest neighbour, and every QField point
  paired one to one with a deployment. FV03 is the exception that matters: its two
  positions disagree by far more than GPS error. The EpiCollect fix lies nearer mapped
  water, which matches its comment "Near River", so it is kept until ZDA confirms it.
- Bait did not reach WIMP at first. camDB looked up each bait label through a WIMP route
  that has since been removed, so every deployment failed. camDB was fixed to match
  the current API, and the deployments were then sent to the test project.
- Camera delay is not yet sent to WIMP, because camDB does not map that field. It is
  kept in the full deployment table.
- Outputs now carry the date their rules were settled instead of `_vN`. The
  `epicollect_qc_summary_v1.csv` written from a test export was removed.

## Open items

- **QField `point_id`s are not standardised.** They mix suffixes (`FV02`,
  `FV05_deploy`, `FV17_deployed`), and the second `FV17_deployed` is FV18. They need
  fixing only if the QField record is kept beside EpiCollect. The A2O layer in the
  export also holds one more point than the four recorders.
- **Core-hectare location IDs** (`Core_hectare_cam1` to `cam4`) do not yet follow a
  dated format.
- **Confirm FV03's position** on the retrieval trip.
- **Camera model.** Look up the Bushnell model and fill `camera_model` in
  `04_prepare_wimp_deployments.R`.
- **The EpiCollect form JSON in the repo is stale.** The live form was edited in the
  web builder.
- **Retrieval.** A retrieval form is needed before retrieval, about late February 2027.
