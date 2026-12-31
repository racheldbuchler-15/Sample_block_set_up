##this script will make the blocks or grid across all of washington state it will only read the WA shp, and HUC 8 layers

##set up read config, HUC 8 layer, and WA state layer. 
if (!file.exists("config.R")) stop("config an fun functions not found")
source("config.R")

if (file.exists(blocks_file)) {
  stop("The blocks already exist, so nothing was changed. The random numbers ",
       "must stay the same.\nOnly delete ", blocks_file,
       " to start over if nobody has digitized anything.")
}

#read state and huc layers 
wa   <- read_layer(WA_file, WA_layer)
hucs <- read_layer(HUC_file)

# Find the HUC8 field, ignoring upper and lower case
field <- names(hucs)[tolower(names(hucs)) == tolower(HUC_field)]
if (length(field) != 1) {
  stop("HUC_field '", HUC_field, "' isn't in the HUC layer. Its fields are: ",
       paste(names(hucs), collapse = ", "))
}
hucs <- st_sf(HUC8 = as.character(hucs[[field]]), geometry = st_geometry(hucs))
if (any(is.na(hucs$HUC8) | nchar(hucs$HUC8) != 8)) {
  stop("Some values in '", field, "' aren't 8-digit HUC numbers.")
}

# Block corners sit on multiples of the block size so the grid can be extended later
bb <- st_bbox(wa)
x0 <- seq(floor(bb[["xmin"]] / BLOCK_SIZE), floor(bb[["xmax"]] / BLOCK_SIZE)) * BLOCK_SIZE
y0 <- seq(floor(bb[["ymin"]] / BLOCK_SIZE), floor(bb[["ymax"]] / BLOCK_SIZE)) * BLOCK_SIZE
g  <- expand.grid(XMIN = x0, YMIN = y0)

# A block belongs to the state and the HUC that hold its center
centers <- st_as_sf(
  data.frame(g, cx = g$XMIN + BLOCK_SIZE / 2, cy = g$YMIN + BLOCK_SIZE / 2),
  coords = c("cx", "cy"), crs = GRID_CRS
)
centers <- centers[lengths(st_intersects(centers, wa)) > 0, ]
hit     <- st_intersects(centers, hucs)
centers$HUC8 <- hucs$HUC8[vapply(hit, function(i) if (length(i)) i[1] else NA_integer_, 1L)]

no_huc <- sum(is.na(centers$HUC8))
if (no_huc > 0) message(no_huc, " blocks have centers outside every HUC and were left out.")
b <- st_drop_geometry(centers[!is.na(centers$HUC8), ])
if (nrow(b) == 0) stop("No blocks were made. Check that the HUC and state layers overlap.")

##add id for each block 

b$BLOCK_ID <- sprintf("W%04d_N%04d",
                      as.integer(round(-b$XMIN / 1000)), as.integer(round(b$YMIN / 1000)))

# One random number per block, in a fixed order so it can be repeated
b <- b[order(b$BLOCK_ID), ]
RNGkind("Mersenne-Twister", "Inversion", "Rejection")
set.seed(Random_seed)
b$RAND <- sample.int(nrow(b)) / (nrow(b) + 1)
stopifnot(!anyDuplicated(b$BLOCK_ID), !anyDuplicated(b$RAND))

##create the blocks and save them to the outputs folder, we will keep a back up copy of this incase we beed to back step later 

squares <- lapply(seq_len(nrow(b)), function(i) {
  x <- b$XMIN[i]; y <- b$YMIN[i]; s <- BLOCK_SIZE
  st_polygon(list(rbind(c(x, y), c(x + s, y), c(x + s, y + s), c(x, y + s), c(x, y))))
})
blocks <- st_sf(b[, c("BLOCK_ID", "HUC8", "RAND")],
                geometry = st_sfc(squares, crs = GRID_CRS))
write_layer(blocks, blocks_file)

message("Made ", nrow(blocks), " blocks in ", length(unique(blocks$HUC8)), " HUCs.\n",
        "Saved to ", blocks_file, "\nKeep a backup copy of this file.")