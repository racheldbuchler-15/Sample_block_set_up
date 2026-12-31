# config.R ---------------------------------------------------------------
# All settings live here.

# ---- Input data ----
WIP_file   <- "E:/TealWaters_WIP/ERDC/WA_10m_WIP/tw_wip_10m_0_1_4_mosaic.tif"
NLCD_file  <- "E:/Shared_Data/Rasters/2025_NLCD/NLCD_2025_WA/NLCD_WA_R.tif"

HUC_file   <- "E:/Shared_Data/Vector/HUCS/WA_HUC8/WBDHU08.shp"    
HUC_field  <- "HUC8"                       # field that holds the HUC8 number

WA_file    <- "E:/Shared_Data/Vector/WA_state/WA_State_Bndy.gdb"
WA_layer   <- "WA_State_Bndy"                         # layer name if WA_file is a .gdb

# ---- Output folder (created if it doesn't exist) ----
Output_folder <- "E:/TealWaters_WIP/ERDC/Val_workflow/Sample_block_set_up/Outputs"

# ---- WIP threshold: a pixel at or above this counts as wetland ----
# After changing this, rerun scripts 02 and 03.
WIP_threshold <- 0.5

# ---- Strata cutoffs, as percent of the block's usable area ----
# After changing any of these, rerun script 03 only.
Low_WIP  <- c(0, 5)      # under 5% wetland
Mid_WIP  <- c(5, 25)     # 5% to 25%
High_WIP <- c(25, 100)   # over 25%

Barren        <- 20      # this percent and up (NLCD 31) I MIGHT WANT TO CHANGE THIS ONE 
Developed     <- 20      # this percent and up (NLCD 21 to 24)
NLCD_wetlands <- 10      # this percent and up (NLCD 90, 95) I MIGHT ALSO CHNAGE THIS ONE. FLAGGING FOR MONDAY MEETING

# Usable area has WIP data and is not open water (NLCD 11).
# Blocks with less than this percent usable are left out of the sample.
Min_usable <- 50

Block_size <- 1 #km 

# ---- Test on one HUC first ----
#Set to NULL for all of Washington.
Test_HUC <- NULL

#when test huc is set to null the scripts will run cross then entire state, but just our test area

# ---- Your eight pilot HUCs
Pilot_HUCs <- c(
  "17010308",  # Little Spokane
  "17020011",  # Wenatchee
  "17030001",  # Upper Yakima
  "17030002",  # Naches
  "17060109",  # Rock
  "17110007",  # Lower Skagit
  "17110009",  # Skykomish
  "17110010"   # Snoqualmie
)

# ---- Which blocks to pull for digitizing (script 04) ----
# One HUC8 only. While testing, this must match Test_HUC.
Pull_HUC   <- "17030001"   # Upper Yakima
Pull_ranks <- 1:2          # rank 1 is round 1, rank 2 is round 2

# ---- Leave these alone once digitizing starts ----
Random_seed  <- 1234
Allow_rerank <- FALSE    # TRUE lets script 03 replace ranks already in use


# SETUP: shared by all the scripts
###############################################################################
suppressPackageStartupMessages({
  library(sf)
  library(terra)
  library(exactextractr)
})

GRID_CRS   <- "EPSG:5070"         # NAD 1983 Contiguous USA Albers, in meters
BLOCK_SIZE <- Block_size * 1000   # km converted to meters

STRATA <- c(
  "High WIP, everything else", "Middle WIP, everything else",
  "Low WIP, everything else",  "High WIP, developed",
  "High WIP, barren",          "Middle WIP, developed",
  "Middle WIP, barren",        "Low WIP, NLCD wetlands",
  "Middle WIP, NLCD wetlands", "High WIP, NLCD wetlands"
)

# ---- Check the settings ----
if (Block_size < 1 || Block_size %% 1 != 0) {
  stop("Block_size must be a whole number of km.")
}
if (Low_WIP[1] != 0 || Low_WIP[2] != Mid_WIP[1] ||
    Mid_WIP[2] != High_WIP[1] || High_WIP[2] != 100 ||
    Low_WIP[2] >= Mid_WIP[2] || Mid_WIP[2] >= 100) {
  stop("The WIP bins must run from 0 to 100 with no gaps or overlaps.")
}
if (WIP_threshold <= 0 || WIP_threshold > 1) {
  stop("WIP_threshold must be above 0 and no more than 1.")
}
if (any(c(Barren, Developed, NLCD_wetlands, Min_usable) <= 0) ||
    any(c(Barren, Developed, NLCD_wetlands, Min_usable) > 100)) {
  stop("Cutoffs are percents, so they must be above 0 and no more than 100.")
}

# ---- Where outputs go ----
testing      <- !is.null(Test_HUC)
blocks_file  <- file.path(Output_folder, "01_blocks.gpkg")
share_dir    <- file.path(Output_folder, "02_shares",
                          paste0("wip_threshold_", WIP_threshold))
result_dir   <- if (testing) file.path(Output_folder, "test") else Output_folder
master_file  <- file.path(result_dir, "03_blocks_ranked.gpkg")
digitize_dir <- file.path(result_dir, "04_to_digitize")
dir.create(result_dir, recursive = TRUE, showWarnings = FALSE)

# ---- Helper functions ----
# Stop with a clear message if a file is missing
need_file <- function(path, hint = "Check the path in config.R.") {
  if (!file.exists(path)) stop("Can't find ", path, ". ", hint, call. = FALSE)
}

# Read a map layer and reproject it to Albers
read_layer <- function(path, layer = NULL) {
  need_file(path)
  x <- if (is.null(layer)) st_read(path, quiet = TRUE)
       else st_read(path, layer = layer, quiet = TRUE)
  if (is.na(st_crs(x))) stop(path, " has no coordinate system.", call. = FALSE)
  st_make_valid(st_transform(st_zm(x), GRID_CRS))
}

# Write a layer, replacing the old file
write_layer <- function(x, path) {
  if (file.exists(path) && !file.remove(path)) {
    stop("Can't replace ", path, ". Is it open in ArcGIS?", call. = FALSE)
  }
  st_write(x, path, quiet = TRUE)
}