### Prepare the EpiCollect deployment records for upload to the WildObs image platform
## Dec 7th, 2026, Fletcherview Research Station, QLD
# Zachary Amir & Claude Opus 5.5

### From a field form to WIMP rows:
## The field team records each camera in the EpiCollect deployment form. This script
## reads that form's CSV export and writes one row per deployment in the 25-column
## shape that sync_wimp_deployments() in camDB's code_monitor_crosswalk posts to WIMP.
## It posts nothing itself.

### Inputs and outputs:
## Reads the EpiCollect export from data/raw/epicollect/ and corrects it.
## Writes the corrected export, the WIMP rows and the full deployment record to
## data/processed/ (all carry coordinates and are ignored by git), and the tracked
## corrections log and check counts to outputs/.
## When run_live_wimp_post is TRUE, it also sends the deployments to the WIMP project.

## Make sure we are starting with an empty environment
rm(list = ls())

## Load libraries
library(tidyverse) # For basic data wrangling
library(here)      # For project-relative paths so this runs on any machine

## load the shared helper
source(here("R", "epicollect_deployments_to_wimp.R"))
## specify the cam-DB repo where the API to WIMP function lives
camdb_repo <- file.path("~/GitHub Repositories/WildObs_Repositories/WildObs_cam-DB/code_monitor_crosswalk")
## load the functions
source(file.path(camdb_repo, "R", "post_wimp_deployment.R"))  # components
source(file.path(camdb_repo, "R", "sync_wimp_project.R")) # driver


#
##
### Settings for this campaign ----

## output version: the date these corrections were settled, written YYYYMMDD
## set a new date when the corrections change, and log why in the README;
## a fixed date keeps a rerun from writing a new set of files the README does not name
version <- "20261207"

## the EpiCollect CSV export downloaded after the field days
export_file <- here("campaigns", "2026-11_fletcherview", "data", "raw", "epicollect",
                    "form-1__tern-fletcherview-cam-trap-deployment-nov-2026.csv")

## the WIMP deployment groups; the core hectare is a separate trial, so it gets its own
standard_group <- "Fletcherview_2026-11"
core_group     <- "Fletcherview_core_hectare_2026-11"

## Queensland keeps AEST all year, so every start converts at UTC+10
field_tz <- "Australia/Brisbane"

### Camtrap DP settings shared by every camera:
## filled on every row even though they do not vary, so the database can compare across projects
camera_model   <- NA_character_ ## TODO: look up the Bushnell model! 
camera_delay_s <- 5 

### Tag-only settings shared by every camera:
## not Camtrap DP fields, so the README records them once and they are blanked here
shared_tag_settings <- c(
  photosPerTrigger = "3",
  flashType        = "Low-glow (red IR)",
  batteryType      = "Alkaline"
)

## Are we going to send deployments to the WIMP on this run?
run_live_wimp_post <- FALSE # default to FALSE

## Which project are we sending deployments to on the WIMP?
wimp_projectID <- "745ab0c9-c2ef-4d2d-9afd-0f78b7d3db8a"

## and grab the API key for the WIMP; it is only checked when posting, so the
## corrections run without it
wimp_key <- Sys.getenv("WIMP_API_TESTING")


#
##
### Apply bespoke corrections to the deployment data ---- 
## This is a space to make corrections to specific deployments 
## or apply consistent settings across all cameras as needed

###### First, import the export and clean column names -----
## Import exactly as the helper reads it, keeping every cell as text
raw <- read.csv(export_file, fileEncoding = "UTF-8-BOM", colClasses = "character",
                check.names = FALSE, na.strings = "")

### Use the helper functions from epicollect_deployments_to_wimp.R to rename the export
# drop the question numbers from the export headers
stems <- .epicollect_header_stem(names(raw))
# match each internal name to its full export header
form_col <- setNames(names(raw)[match(.EPICOLLECT_DEPLOYMENT_COLUMNS, stems)],
                     names(.EPICOLLECT_DEPLOYMENT_COLUMNS))
# grab the location IDs as they were entered, which key every correction below
entered_ids <- raw[[form_col[["locationID"]]]]

###### Create a corrections dataframe from the field comments ----
## the form refused heights under 1 m when these cameras went out, so the real height went into the comments
hand_fixes <- rbind(
  # comment says 10 cm
  data.frame(id = "Core_hectare_cam2", field = "cameraHeight", old = "1", new = "0.10"),
  # comment says 15 cm
  data.frame(id = "Core_hectare_cam4", field = "cameraHeight", old = "1", new = "0.15"),
  # comment says 15 cm
  data.frame(id = "FV03_20261126", field = "cameraHeight", old = "1", new = "0.15"),
  # comment says 20 cm
  data.frame(id = "FV04_20261126", field = "cameraHeight", old = "1", new = "0.20"),
  # entered as 0 to get past the form; comment says 15 cm
  data.frame(id = "FV15_20261126", field = "cameraHeight", old = "0", new = "0.15"),
  # drop each height note now that cameraHeight holds it
  data.frame(id = "Core_hectare_cam2", field = "comments",
             old = "Height is 10 cm, invalid on form. NW corner",
             new = "NW corner"),
  # drop the height note
  data.frame(id = "Core_hectare_cam4", field = "comments",
             old = "NW corner of plot. Height is 15 cm",
             new = "NW corner of plot"),
  # drop the height note
  data.frame(id = "FV03_20261126", field = "comments",
             old = "15 cm high. Near River, zip tied and near a young eucalyptus grove",
             new = "Near River, zip tied and near a young eucalyptus grove"),
  # drop the height note
  data.frame(id = "FV04_20261126", field = "comments",
             old = "20 cm height, saw rock wallabies nearby, basalt outcrop near road",
             new = "Saw rock wallabies nearby, basalt outcrop near road"),
  # drop the height note, which was the whole comment
  data.frame(id = "FV15_20261126", field = "comments",
             old = "Height is 15 cm (.15 m)",
             new = NA_character_)
) # end hand fixes

###### Corrections that follow a rule ----
## each rule writes one row per value it changes, in the same shape as hand_fixes, so every change lands in one log

## every camera ID is AWT plus the camera's number
# grab the camera IDs as entered
cam_entered <- raw[[form_col[["cameraID"]]]]
# find the ones missing the AWT prefix
no_prefix <- !grepl("^AWT", cam_entered)
# and write a correction adding it to each
cam_fixes <- data.frame(id = entered_ids[no_prefix], field = "cameraID",
                        old = cam_entered[no_prefix],
                        new = paste0("AWT", cam_entered[no_prefix]))

## Elise set up cameras under two spellings
# grab the setup names as entered
setup_entered <- raw[[form_col[["setupBy"]]]]
# find the other spelling
elisa <- setup_entered %in% "Elisa"
# and write a correction for each
setup_fixes <- data.frame(id = entered_ids[elisa], field = "setupBy",
                          old = setup_entered[elisa], new = "Elise")

## standard sites follow FV##_YYYYMMDD: the site number from the entered ID and the
## date the camera was set from the form, which also mends a mistyped date in the ID
# find the standard sites, whatever case their FV was typed in
is_fv <- grepl("^fv", entered_ids, ignore.case = TRUE)
# pull out each site number, skipping a stray underscore after FV
site_no <- ifelse(is_fv, sub("^fv_?([0-9]+).*$", "\\1", entered_ids, ignore.case = TRUE), NA)
# rewrite the day-first start date as YYYYMMDD
start_ymd <- format(as.Date(raw[[form_col[["start_date"]]]], format = "%d/%m/%Y"), "%Y%m%d")
# build the standard ID for every row
standard_id <- sprintf("FV%02d_%s", as.integer(site_no), start_ymd)
# find the standard sites whose entered ID differs from it
id_change <- is_fv & entered_ids != standard_id
# and write a correction for each
id_fixes <- data.frame(id = entered_ids[id_change], field = "locationID",
                       old = entered_ids[id_change], new = standard_id[id_change])

###### Apply every correction ---- 
# stack all corrections into one table, the log of what this script changed
corrections <- rbind(hand_fixes, cam_fixes, setup_fixes, id_fixes)
# find each correction's entry by its ID as entered, before any ID changes
corrections$row <- match(corrections$id, entered_ids)

# if any correction names an ID that is not in the export,
if (anyNA(corrections$row)) {
  # stop because that correction would land nowhere
  stop("Corrections name location IDs not in the export: ",
       paste(unique(corrections$id[is.na(corrections$row)]), collapse = ", "), ".\n",
       "Use the ID exactly as it was entered in EpiCollect.")
} # end ID match check

# for each correction,
for (i in seq_len(nrow(corrections))) {
  # grab the export column this field lives in
  col <- form_col[[corrections$field[i]]]
  # grab the value the export holds now
  current <- raw[[col]][corrections$row[i]]
  # if it is no longer the wrong value we expect,
  if (!identical(current, corrections$old[i])) {
    # stop because the entry was probably fixed in EpiCollect and this correction is stale
    stop(sprintf("Correction %d: %s for %s is '%s', not '%s'.\n",
                 i, corrections$field[i], corrections$id[i], current, corrections$old[i]),
         "Drop the correction if the entry was fixed in EpiCollect, then rerun.")
  } # end old value check
  # replace it with the corrected value
  raw[[col]][corrections$row[i]] <- corrections$new[i]
} # end per correction

###### Fill the settings shared by every camera ----
### starting with the relevant camtrapDP columns 
# grab the delays that were entered
entered_delay <- unique(na.omit(raw[[form_col[["cameraDelay"]]]]))
# if any differs from the shared delay,
if (!all(entered_delay %in% as.character(camera_delay_s))) {
  # stop because the delay varied after all and must be kept per camera
  stop(sprintf("Entered camera delays (%s) differ from camera_delay_s (%s).\n",
               paste(entered_delay, collapse = ", "), camera_delay_s),
       "Correct the entries row by row instead of filling one value.")
} # end delay check
# write the shared delay on every row
raw[[form_col[["cameraDelay"]]]] <- as.character(camera_delay_s)
# and the shared camera model
raw[[form_col[["cameraModel"]]]] <- camera_model

### Blank the tag-only settings shared by every camera:
# for each shared setting,
for (field in names(shared_tag_settings)) {
  # grab the answers that were entered
  entered <- unique(na.omit(raw[[form_col[[field]]]]))
  # if any disagrees with the shared value,
  if (!all(entered %in% shared_tag_settings[[field]])) {
    # stop because the setting varied, so it should stay a tag
    stop(sprintf("%s was entered as %s, not the shared value '%s'.\n",
                 field, paste(entered, collapse = ", "), shared_tag_settings[[field]]),
         "Drop it from shared_tag_settings so it stays a tag on each deployment.")
  } # end agreement check
  # blank it, since the README records the shared value
  raw[[form_col[[field]]]] <- NA_character_
} # end per shared setting

### Drop the SD card number, which repeats the camera number:
# grab the SD card numbers that were entered
sd_card <- raw[[form_col[["sdCardNumber"]]]]
# grab each camera's number without its AWT prefix
cam_no <- sub("^AWT", "", raw[[form_col[["cameraID"]]]])
# if any card does not carry its camera's number,
if (any(!is.na(sd_card) & sd_card != cam_no)) {
  # stop because that card number holds information the camera ID does not
  stop("SD card numbers differ from the camera number for: ",
       paste(raw[[form_col[["locationID"]]]][!is.na(sd_card) & sd_card != cam_no],
             collapse = ", "), ".\n",
       "Keep sdCardNumber as a tag, or correct the entries first.")
} # end SD card check
# blank it, since the camera ID already says which card went in
raw[[form_col[["sdCardNumber"]]]] <- NA_character_

### Confirm the corrected IDs follow their formats:
# grab the corrected location IDs
fixed_ids <- raw[[form_col[["locationID"]]]]
# find standard sites that still break FV##_YYYYMMDD, or cameras without AWT
bad <- (grepl("^fv", fixed_ids, ignore.case = TRUE) & !grepl("^FV[0-9]{2}_[0-9]{8}$", fixed_ids)) |
  !grepl("^AWT[0-9]+$", raw[[form_col[["cameraID"]]]])
# if any do,
if (any(bad)) {
  # stop because a rule above missed a case
  stop("IDs still out of format after the corrections: ",
       paste(fixed_ids[bad], collapse = ", "), ".\n",
       "Add a row to hand_fixes for each.")
} # end format check

###### Save the output for reference later -----
## the corrected export carries coordinates, so it goes to data/processed/, which git ignores
corrected_file <- here("campaigns", "2026-11_fletcherview", "data", "processed",
                       sprintf("epicollect_deployments_corrected_%s.csv", version))
# write it with the original headers, so the helper reads it like the raw export
write.csv(raw, corrected_file, row.names = FALSE, na = "")
# write the corrections log, which holds no coordinates and is tracked
write.csv(corrections[, c("id", "field", "old", "new")],
          here("campaigns", "2026-11_fletcherview", "outputs",
               sprintf("epicollect_corrections_%s.csv", version)),
          row.names = FALSE, na = "")


#
##
### Convert the export into WIMP rows ----

# read, check and translate the export
deps <- epicollect_deployments_to_wimp(
  # the corrected CSV written above
  path = corrected_file,
  # the group label written on every row, before the core hectare moves to its own
  deployment_groups = standard_group,
  # the time zone the start date and time were typed in
  tz = field_tz
) # end conversion

## the core hectare is a separate trial, so its cameras move to their own group
# put them in the core hectare group in the WIMP rows
deps$wimp$deploymentGroups[grepl("^Core_hectare", deps$wimp$locationID)] <- core_group
# and in the full record, which lists deployments in the same order
deps$full$deploymentGroups[grepl("^Core_hectare", deps$wimp$locationID)] <- core_group

# view the check counts, expecting zeros below the first row except camera model
deps$qc
# view one WIMP row on its side, to compare against the form entry
glimpse(deps$wimp)


#
##
### Send the deployments to the image platform ----
## sync_wimp_deployments() reads what the project already holds and sends
## only what's missing. Therefore, re-running is safe. 

## We need the following information from the settings page: 
# wimp_key           -> API key for sending data
# wimp_projectID     -> the specific project that will have data sent
# run_live_wimp_post -> a T/F gate to send data 

## pull out the relevant table from the output of epicollect conversion
wimp_table <- deps$wimp

## only proceed when explicitly opted in
if (run_live_wimp_post) {

  # if the key is empty, it isn't configured yet,
  if (!nzchar(wimp_key)) {
    # so stop with the steps to set it up
    stop("WIMP_API_TESTING is not set.\n",
         "Add it via usethis::edit_r_environ(), save, and restart R before posting.")
  } # end key check

  ## say which project is about to receive the deployments
  message("\n--- WIMP target: ", wimp_projectID, " ---")

  ## plan (dry run) or post every row of the chosen project
  bulk_log <- sync_wimp_deployments(rows       = wimp_table,
                                    project_id = wimp_projectID,
                                    api_key    = wimp_key,
                                    dry_run    = FALSE) # FALSE means it actually goes online!

  ## the full plan / log, one row per deployment
  print(bulk_log, n = nrow(bulk_log))

} else {
  # gate is closed: say so plainly
  message("\n--- bulk WIMP sync skipped (run_live_wimp_post <- FALSE) ---")
} # end bulk gate




#
##
### Write the outputs ----

## both tables carry camera coordinates, so they go to data/processed/, which git ignores
processed_dir <- here("campaigns", "2026-11_fletcherview", "data", "processed")

# write the 25-column rows that sync_wimp_deployments() takes
write.csv(deps$wimp, file.path(processed_dir, sprintf("wimp_deployments_%s.csv", version)),
          row.names = FALSE, na = "")
# write the full record for camDB, which keeps what WIMP has no field for
write.csv(deps$full, file.path(processed_dir, sprintf("full_deployments_%s.csv", version)),
          row.names = FALSE, na = "")
# write the check counts, which hold no coordinates and are tracked
write.csv(deps$qc, here("campaigns", "2026-11_fletcherview", "outputs",
                        sprintf("epicollect_qc_summary_%s.csv", version)),
          row.names = FALSE)
