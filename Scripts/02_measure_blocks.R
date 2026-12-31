#Here we will measure the % WIP wetlands per block and percent NLCD classes per block 

if (!file.exists("config.R")) stop("Set your working directory to the scripts folder.")
source("config.R")

# ---- 1. Load the blocks and rasters ----
need_file(blocks_file, "cant find blocks")
need_file(WIP_file)
need_file(NLCD_file)

blocks <- st_read(blocks_file, quiet = TRUE)
wip    <- rast(WIP_file)[[1]]
nlcd   <- rast(NLCD_file)[[1]]

# Work with the NLCD pixel codes (11, 21, 90...) instead of the class names
levels(nlcd) <- NULL
coltab(nlcd) <- NULL

for (r in list(wip, nlcd)) {
  if (crs(r) == "" || is.lonlat(r)) {
    stop("The WIP and NLCD rasters must have a projected coordinate system.")
  }
}

# ---- 2. Only reuse saved results if the rasters are still the same ----
dir.create(share_dir, recursive = TRUE, showWarnings = FALSE)
inputs <- c(WIP = WIP_file, NLCD = NLCD_file)
stamp  <- data.frame(input = names(inputs), size = file.size(inputs),
                     changed = format(file.mtime(inputs), "%Y-%m-%d %H:%M:%S"))
stamp_file <- file.path(share_dir, "inputs.csv")
if (file.exists(stamp_file)) {
  old <- read.csv(stamp_file)
  if (!identical(paste(old$input, old$size, old$changed),
                 paste(stamp$input, stamp$size, stamp$changed))) {
    stop("The WIP or NLCD file changed since these results were saved.\n",
         "Delete this folder, then run again: ", share_dir)
  }
} else {
  write.csv(stamp, stamp_file, row.names = FALSE)
}

# ---- 3. NLCD groups. Open water (11) and anything unlisted become NA ----
nlcd_groups <- rbind(
  cbind(c(21, 22, 23, 24), 2),                                # developed ground 2
  cbind(31, 3),                                               # barren grounp 3
  cbind(c(90, 95), 4),                                        # wetlands ground 4
  cbind(c(12, 41, 42, 43, 51, 52, 71, 72, 73, 74, 81, 82), 5) # everything else group 5 but not water add 11 if we want open water. 
)

# Cut a raster down to the area around some blocks
crop_to <- function(r, polys) {
  e <- ext(vect(polys)) + 3 * max(res(r))
  a <- as.vector(e)
  z <- as.vector(ext(r))
  apart <- a[1] >= z[2] || a[2] <= z[1] || a[3] >= z[4] || a[4] <= z[3]
  if (apart) return(NULL)
  crop(r, e, snap = "out")
}

# ---- 4. Measure every block in one HUC ----
measure_huc <- function(b) {
  out <- data.frame(BLOCK_ID = b$BLOCK_ID, HUC8 = b$HUC8, USABLE_PCT = 0,
                    WIP_PCT = NA_real_, DEV_PCT = NA_real_, BARREN_PCT = NA_real_,
                    NWET_PCT = NA_real_, NLCD_COVER = 0)
  # Line the blocks up with each raster
  b_wip  <- st_transform(st_geometry(b), crs(wip))
  b_nlcd <- st_transform(st_geometry(b), crs(nlcd))
  w <- crop_to(wip, b_wip)
  n <- crop_to(nlcd, b_nlcd)
  if (is.null(n)) stop("The NLCD raster doesn't cover HUC ", b$HUC8[1], ".")
  if (is.null(w)) return(out)

  top <- global(w, "max", na.rm = TRUE)[1, 1]
  if (is.finite(top) && top > 1) {
    stop("WIP has values above 1 (up to ", top, ") in HUC ", b$HUC8[1],
         ". It should run from 0 to 1.")
  }

  # NLCD shares, out of the block's area that isn't open water
  out$NLCD_COVER <- 100 * exact_extract(n, b_nlcd, "count", progress = FALSE) *
    prod(res(n)) / as.numeric(st_area(b_nlcd))
  grp  <- classify(n, nlcd_groups, others = NA)
  frac <- exact_extract(grp, b_nlcd, "frac", progress = FALSE, force_df = TRUE)
  get_share <- function(code) {
    col <- paste0("frac_", code)
    if (col %in% names(frac)) 100 * frac[[col]] else rep(0, nrow(frac))
  }
  out$DEV_PCT    <- get_share(2)
  out$BARREN_PCT <- get_share(3)
  out$NWET_PCT   <- get_share(4)

  # WIP: 1 is wetland, 0 is upland, NA is open water or no data
  water <- project(ifel(n == 11, 1, 0), w, method = "near")
  water <- ifel(is.na(water), 0, water)
  wet   <- ifel(w < 0, NA, ifel(w >= WIP_threshold, 1, 0))
  wet   <- ifel(water == 1, NA, wet)
  s <- exact_extract(wet, b_wip, c("mean", "count"), progress = FALSE)
  out$WIP_PCT    <- 100 * s$mean
  out$USABLE_PCT <- pmin(100, 100 * s$count * prod(res(wet)) / as.numeric(st_area(b_wip)))
  out
}

# ---- 5. Run one HUC at a time and save ----
todo <- if (testing) Test_HUC else sort(unique(blocks$HUC8))
if (!all(todo %in% blocks$HUC8)) stop("Test_HUC ", Test_HUC, " has no blocks in Washington.")

for (i in seq_along(todo)) {
  f <- file.path(share_dir, paste0("huc_", todo[i], ".csv"))
  if (file.exists(f)) {
    message(i, " of ", length(todo), ": HUC ", todo[i], " is already done")
    next
  }
  start  <- Sys.time()
  shares <- measure_huc(blocks[blocks$HUC8 == todo[i], ])

  # Leave out blocks that NLCD doesn't fully cover, such as on the Canadian border
  edge <- shares$USABLE_PCT >= Min_usable & shares$NLCD_COVER < 95
  if (any(edge)) {
    shares$USABLE_PCT[edge] <- 0
    message("  Left out ", sum(edge), " blocks in HUC ", todo[i],
            " that NLCD doesn't fully cover")
  }
  
  # Write to a temporary name first, so a stopped run can't leave half a file
  write.csv(shares, paste0(f, ".part"), row.names = FALSE)
  file.rename(paste0(f, ".part"), f)
  tmpFiles(current = TRUE, remove = TRUE)
  message(i, " of ", length(todo), ": HUC ", todo[i], ", ", nrow(shares), " blocks, ",
          round(as.numeric(difftime(Sys.time(), start, units = "mins")), 1), " min")
}
message("Finished. Next, run 03_assign_strata.R.")