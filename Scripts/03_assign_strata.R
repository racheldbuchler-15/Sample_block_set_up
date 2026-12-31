#Here we will take the results from script 02 and apply them across all the block, this script will use cut offs set in the config. 

if (!file.exists("config.R")) stop("Set your working directory to the scripts folder.")
source("config.R")

need_file(blocks_file, "Run 01_make_blocks.R first.")
if (!testing && !Allow_rerank && length(list.files(digitize_dir, "[.]gpkg$")) > 0) {
  stop("Blocks have already been pulled for digitizing, so the ranks were not changed.\n",
       "Set Allow_rerank to TRUE in config.R only if you mean to replace them.")
}

# ---- 1. Join the script 2 CSVs to the blocks ----
blocks <- st_read(blocks_file, quiet = TRUE)
if (testing) blocks <- blocks[blocks$HUC8 == Test_HUC, ]

files   <- file.path(share_dir, paste0("huc_", unique(blocks$HUC8), ".csv"))
missing <- files[!file.exists(files)]
if (length(files) == 0 || length(missing) > 0) {
  stop(length(missing), " HUCs haven't been measured at this WIP threshold. ",
       "Run 02_measure_blocks.R first.")
}
shares <- do.call(rbind, lapply(files, read.csv, colClasses = c(HUC8 = "character")))
i <- match(blocks$BLOCK_ID, shares$BLOCK_ID)
if (anyNA(i)) stop("Some blocks have no measurements. Run 02_measure_blocks.R again.")
cols <- c("USABLE_PCT", "WIP_PCT", "DEV_PCT", "BARREN_PCT", "NWET_PCT")
blocks[cols] <- round(shares[i, cols], 4)

# ---- 2. Assign strata ----
# Barren is checked first, then developed, then NLCD wetlands.
# Low WIP barren and low WIP developed go to stratum 3.
usable <- blocks$USABLE_PCT >= Min_usable
low    <- blocks$WIP_PCT <  Low_WIP[2]
high   <- blocks$WIP_PCT >  High_WIP[1]
barren <- blocks$BARREN_PCT >= Barren
dev    <- blocks$DEV_PCT    >= Developed
nwet   <- blocks$NWET_PCT   >= NLCD_wetlands

blocks$STRATUM <- ifelse(!usable, 0L,
  ifelse(low, ifelse(nwet, 8L, 3L),
  ifelse(barren, ifelse(high, 5L, 7L),
  ifelse(dev,    ifelse(high, 4L, 6L),
  ifelse(nwet,   ifelse(high, 10L, 9L),
                 ifelse(high, 1L, 2L))))))
if (anyNA(blocks$STRATUM)) stop("Some usable blocks have no stratum. Check the inputs.")

message(sum(blocks$STRATUM == 0), " of ", nrow(blocks), " blocks are left out because less than ",
        Min_usable, "% of their area is usable.")
frame <- blocks[blocks$STRATUM > 0, ]
if (nrow(frame) == 0) stop("No usable blocks. Check that WIP covers this area.")
frame$STRATUM_NAME <- STRATA[frame$STRATUM]

# ---- 3. Rank by random number within each stratum in each HUC ----
frame <- frame[order(frame$HUC8, frame$STRATUM, frame$RAND), ]
group <- paste(frame$HUC8, frame$STRATUM)
frame$RANK      <- as.integer(ave(frame$RAND, group, FUN = seq_along))
frame$N_STRATUM <- as.integer(ave(frame$RAND, group, FUN = length))   # for weights
write_layer(frame, master_file)

# ---- 4. Counts to check ----
s      <- factor(frame$STRATUM, levels = 1:10)
by_huc <- as.data.frame.matrix(table(frame$HUC8, s))
names(by_huc) <- paste0("S", 1:10)
write.csv(cbind(HUC8 = rownames(by_huc), by_huc),
          file.path(result_dir, "03_counts_by_huc.csv"), row.names = FALSE)

summary_table <- data.frame(
  Stratum = 1:10, Name = STRATA, Blocks = as.integer(table(s)),
  Percent = round(100 * as.numeric(table(s)) / nrow(frame), 1),
  HUCs_with_2_or_more = as.integer(colSums(by_huc >= 2))
)
if (!is.null(Pilot_HUCs)) {
  summary_table$Pilot_blocks <- as.integer(table(s[frame$HUC8 %in% Pilot_HUCs]))
}
write.csv(summary_table, file.path(result_dir, "03_counts_by_stratum.csv"), row.names = FALSE)

# ---- 5. Record the settings behind these ranks ----
writeLines(c(
  paste("Run on:", format(Sys.time(), "%Y-%m-%d %H:%M")),
  paste("Area:", if (testing) paste("test HUC", Test_HUC) else "all HUCs"),
  paste("WIP threshold:", WIP_threshold),
  paste0("Low WIP: under ", Low_WIP[2], "%"),
  paste0("Middle WIP: ", Mid_WIP[1], "% to ", Mid_WIP[2], "%"),
  paste0("High WIP: over ", High_WIP[1], "%"),
  paste0("Barren: ", Barren, "% and up"),
  paste0("Developed: ", Developed, "% and up"),
  paste0("NLCD wetlands: ", NLCD_wetlands, "% and up"),
  paste0("Minimum usable: ", Min_usable, "%")
), file.path(result_dir, "03_settings_used.txt"))

print(summary_table, row.names = FALSE)
message("Saved to ", master_file)