# Planning a camera trap deployment

This guide sets out how to plan a camera trap survey in a new landscape, from choosing
sites to carrying a working map on the phone. It distils the November 2026 Fletcherview
campaign. The [Fletcherview README](../campaigns/2026-11_fletcherview/README.md) is the
worked example: it records what was planned, what happened in the field and why.

The central lesson from Fletcherview: **cameras are deployed primarily where you can
drive (4WD), with walking tracks as backup, so access tracks heavily influence the
design.** A plan drawn without tracks will be redrawn on the first day in the field.

## 1. Start from the target species

Name the target species, one or many, before anything else, because they set the
method:

- **where cameras go**: on tracks for species that use them, off tracks for those that
  avoid them, and on particular features such as rock, logs or dense tussock;
- **how cameras are set**: height, angle, orientation, trigger or timelapse;
- **whether to add lures or bait**;
- **how many cameras each site needs.**

Record the targets in the campaign README.

## 2. Find the tracks: the first priority

Track data can be some of the hardest input to find and the one that shapes the
design most. Give it time before choosing sites. Work down this triage, and keep
every source as its own layer so its reliability is visible on the map.

1. **Ask the landholder or manager for their map.** Station, park and forestry managers
   often hold maps of tracks, fences and gates. They are also the only source of gate
   locations.
2. **Check the open layers.**
   - OpenStreetMap (highway types `track`, `path`, `service`) covers main roads well
     and rural tracks poorly.
   - State transport and topographic layers vary by state. Examples: Queensland
     "Roads and tracks", NSW Spatial Services roads (includes vehicular tracks), and
     Vicmap Transport (unusually detailed, including 4WD tracks).
   - Fire trails and breaks from fire and park agencies are often the best source in
     national parks and state forests. The same agencies publish walking tracks.
   - Microsoft's road lines mined from satellite imagery (free, ODbL) catch some
     unmapped roads.
   - Under closed canopy, where imagery fails, a LiDAR hillshade shows tracks well.
     Free LiDAR elevation models are on ELVIS (Geoscience Australia); coverage is
     patchy.

   At Fletcherview, the open layers held almost none of the station's tracks
   (`track_km_on_parcel_*` in its `design_summary_v8.csv`), and Microsoft's lines added
   nothing on the property. Expect step 3 to be needed.
3. **Trace tracks from satellite imagery in QGIS.** Draw lines over the imagery wherever
   a track is visible, into an editable line layer. Google Maps, Strava's heatmap and
   historical imagery (Google Earth, Esri Wayback) can be open beside QGIS as a guide.
   Their data cannot be copied or extracted, and some roads they show do not exist on
   the ground. This works well in open country and poorly under closed canopy.
4. **Record tracks while driving.** Add an empty, editable line layer to the field map,
   and use QField's position tracking to record each track as it is driven or walked.
   These are the only ground-truthed tracks, and they make the next trip's planning
   much easier. Do this on every scouting and deployment day.

Treat every mapped track as a candidate until it is driven, and note fences and gates
as they are found, ideally using location context pins saved to the relevant QField map.

## 3. Choose the sites

- **Sites sit on access tracks**, or a short (~ 100 m) walk from one, including tracks
  along fences with gate access. A camera that cannot be reached again cannot be retrieved.
- **Space sites 800 m to 1 km apart.** Generally speaking, spacing is as the bird flies, not by
  the distance travelled along roads. However, using a vehicle's odometer to determine distance
  can be very handy in the field, and should be used in conjunction with the distances measured
  by QField. Spacing generally tends to be smaller in smaller landscapes, and larger in larger
  landscapes. Ideally, camera spacing is informed by the target species (e.g., should be spaced
  so each camera sits in the home range of one individual), so these guidelines apply to
  community sampling rather than targeted surveys.
- **Stratify the sites across vegetation types.** Use the NVIS Major Vegetation
  Subgroups (or a finer local map) and spread sites across the subgroups the tracks
  reach. Other stratifications (e.g., across fire severity) work as well, but they must
  be defined by the project objectives and goals.
- **Keep backup sites.** These are used when a primary site cannot be reached, for
  example a creek crossing that closes in the wet season, or when spare cameras are left
  over. Rank them before the trip.
- **Log any special-purpose plot as a departure from the plan.** At Fletcherview, four
  cameras in the TERN core hectare form a separate trial, recorded apart from the
  standard sites.

## 4. Set the cameras within a site

The standard unit is a **paired site**: one camera on the track and one about 50 m into
the bush, each with its own deployment settings, so detections can be compared between
the two placements. The spacing between paired cameras may vary ± 15 m and the deployment
settings (e.g., angles, height, detection distance, etc) may vary between the paired cameras.

The design extends to three or more cameras per site when the target species call for
them. Examples include, but are not limited to, the following:

- **small mammals**: a camera mounted vertically, facing down at a bait station;
- **reptiles**: cameras along drift fences, or set to timelapse.

Fletcherview used one camera per site, alternating on and off track, as a pilot.

## 5. Build the field map

The map is one zip that QField imports as a project folder. It holds one GeoPackage of
vector layers, the basemap rasters, and project files written by QGIS. Never hand-write
a QGIS project file from R: those projects loaded with invalid layers on iOS.

**Gather the inputs:**

| Layer | Fletcherview source | Helper in `R/` |
|---|---|---|
| property boundary | Queensland cadastral parcel | `fetch_arcgis_features()` |
| vegetation strata | NVIS 6.0 Major Vegetation Subgroups | `read_nvis_subgroups()` |
| tracks | see section 2 | `fetch_osm_roads()`, `fetch_arcgis_features()` |
| water and barriers | Queensland hydrography | `fetch_qld_hydrography()` |
| imagery | Esri World Imagery | `fetch_esri_imagery()` |
| topographic basemap | QTopo 1:25k GeoPDFs | `build_qtopo_basemap()` |
| candidate sites and backups | chosen as in section 3 | |
| fixed points | flux tower, acoustic recorders | |

**Build it:**

1. Install QGIS desktop (qgis.org) and QField on the phone.
2. Copy `03_build_field_map.R` and `03_build_field_map.py` from the Fletcherview
   campaign into the new campaign.
3. In the R script, point the inputs at the new layers and list them, each with its
   geometry type.
4. In the Python file, edit `load_layers()` to load and style the new layers, and edit
   the layer groups of the two projects at the bottom of the file:
   - the full project carries every layer;
   - the field project carries only what is needed on the day.
   Add an editable line layer for recording tracks (section 2, step 4).
5. Run the R script. It stops if any layer is invalid.
6. Open both projects in QGIS desktop and check every layer draws and toggles.
7. Import the zip on the phone ("Import project from ZIP" in QField on iOS), open both
   projects, and add and delete a test point. Do this before the field trip, with time
   to fix problems.

## 6. In the field

- **Record each camera twice:**
  - in **EpiCollect**, with all deployment metadata;
  - in **QField**, as a point in `deployments` holding only `point_id`, so the camera
    can be found again.
- **Agree the ID format before the trip**, and use exactly the same ID in QField and
  EpiCollect. Each ID must be unique within the campaign, because WIMP matches
  deployments by location name. At Fletcherview, mixed suffixes (`FV02`, `FV05_deploy`,
  `FV17_deployed`) and a repeated ID had to be cleaned afterwards.
    - **Note:** If you have a team of at least 4 individuals, it is possible to split up
      where one pair deploys even-numbered sites, while the second team deploys the odd-
      numbered sites, thus covering more ground in less time.
- **Record tracks as they are driven** (section 2, step 4), and note gates and tracks
  that do not exist.

## 7. After the field

1. Export the QField project from the phone and file its GeoPackage under the
   campaign's `data/raw/qfield/`.
2. Create a project on the [WildObs Image Management Platform](https://wimp.wildobs.org.au/projects)
   (WIMP), so the deployments are ready to receive images when the cameras are collected.
3. Download the EpiCollect export into `data/raw/epicollect/` and prepare the WIMP
   upload with the campaign's WIMP script (Fletcherview: `04_prepare_wimp_deployments.R`).
   Send the cleaned deployment records to WIMP with `post_wimp_deployment()`, which lives
   in camDB's `code_monitor_crosswalk/R/`.
4. Fold the recorded tracks into the campaign's track layer for the retrieval trip and
   for the next campaign at the same site. Make a deployment map of where the true cameras are
   located, so it can be shared with land managers and the retrieval team.
5. Add what happened in the field to the campaign README's decisions log.
