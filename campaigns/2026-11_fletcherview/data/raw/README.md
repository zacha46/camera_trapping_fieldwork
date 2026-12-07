# Raw inputs — 2026-11 Fletcherview

None of these files are committed. Put them in this folder before running the scripts.

| File | What it is | Source | Used by |
|---|---|---|---|
| `FletcherviewTropicalRangeland_2023_L3.nc` | OzFlux L3 30-minute flux and met data, 2023 | OzFlux data portal, site AU-Fle (CC BY 4.0) | `01_wind_footprint.R` |
| `FletcherviewTropicalRangeland_2024_L3.nc` | as above, 2024 | as above | `01_wind_footprint.R` |
| `FletcherviewTropicalRangeland_2025_L3.nc` | as above, 2025 to 18 July | as above | `01_wind_footprint.R` |
| `QTopo_25k_8158-31.pdf`, `QTopo_25k_8158-32.pdf` | QTopo 1:25k GeoPDF sheets covering the station | Queensland Government QTopo (CC BY 4.0) | `02_water_and_basemap.R` (basemap) |
| `QTopo_25k_8158-33.pdf`, `QTopo_25k_8158-34.pdf` | neighbouring sheets, wholly west of the station | as above | not used |
| `Fletcherview_Camera_Trap_Survey.docx` | collaborator's v5 survey document, 24 November 2026; its first table is the provisional field register of 30 relocated points | supplied by a collaborator, not ours to redistribute | v5 points in the frozen v8 layers (commit `850d9c5`) |
| `GPS_fletcher_values.csv` | handheld GPS fixes taken 23 July 2026: flux tower base and top, station, and the four A2O site 61 acoustic recorders (`point_type` "sensor"; wet A/B and dry A/B) | supplied by ZDA | A2O recorders in the frozen v8 layers (commit `850d9c5`) |
| `propertyScreenshot.png` | Google satellite screenshot, 1458 x 1013 px, north-up; property boundary hand-drawn in red | screenshot by ZDA | provenance only: the v1 to v4 boundary was traced from it |
| `qfield/qfield_deployments_20261207.gpkg` | QField export from ZDA's phone after deployment: the v5 points, the A2O recorders and the `deployments` layer (one point per camera, with its `point_id`) | recorded in the field by ZDA | cleaned and joined to EpiCollect separately |
| `epicollect/` | EpiCollect deployment exports | EpiCollect5 project for the campaign | `04_prepare_wimp_deployments.R` |

The hydrography is downloaded by `02_water_and_basemap.R` from the Queensland
Government "Water courses and bodies" map service, so it needs no file here. The
cadastral parcel, roads, regional ecosystems, Esri imagery and NVIS subgroups were
fetched by the v6 to v8 design scripts (commit `850d9c5`). Their results are frozen in
`data/processed/fletcherview_v8_layers.gpkg` and `data/processed/esri_imagery.tif`.
