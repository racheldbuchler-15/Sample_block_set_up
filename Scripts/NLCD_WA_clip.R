library(terra)

nlcd <- rast("E:/Shared_Data/Rasters/2025_NLCD/Annual_NLCD_LndCov_2025_CU_C1V2.tif")
wa   <- vect("E:/Shared_Data/Vector/WA_state/WA_State_Bndy.gdb")

out_dir <- "E:/Shared_Data/Rasters/2025_NLCD/NLCD_2025_WA"

# Save the original attribute table (class names and colors)
nlcd_table <- cats(nlcd)[[1]]

# Work with plain pixel codes, so empty areas stay NoData when reprojected.
# The attribute table is written back at the end.
levels(nlcd) <- NULL
coltab(nlcd) <- NULL

# Match the boundary to NLCD's projection
wa <- project(wa, crs(nlcd))

# Crop to Washington plus 2 km, so blocks on the border are fully covered
nlcd_wa <- crop(
  nlcd, ext(wa) + 2000, snap = "out",
  filename = file.path(out_dir, "NLCD_WA_R.tif"),
  datatype = "INT1U", NAflag = 250, overwrite = TRUE
)

# Re-open the saved file so its NoData value is used when reprojecting
nlcd_wa <- rast(file.path(out_dir, "NLCD_WA_R.tif"))

# Check the codes
freq(nlcd_wa)

# Reproject to NAD 1983 geographic (EPSG:4269) and write the result
nlcd_wa_nad83 <- project(
  nlcd_wa, "EPSG:4269", method = "near",
  filename = file.path(out_dir, "NLCD_WA_NAD83_4269.tif"),
  datatype = "INT1U", NAflag = 250, overwrite = TRUE
)

# Check the projection and codes
crs(nlcd_wa_nad83, describe = TRUE)
freq(nlcd_wa_nad83)

# Write the original attribute table next to a raster (.tif.vat.dbf, for ArcGIS),
# with pixel counts recalculated for that raster
write_vat <- function(r) {
  f   <- freq(r)
  i   <- match(f$value, nlcd_table[["Pixel Value"]])
  stopifnot("Raster has codes missing from the NLCD table" = !anyNA(i))
  vat <- data.frame(
    Value = as.integer(f$value),
    Count = as.integer(f$count),
    Class = as.character(nlcd_table[["NLCD Land Cover Class"]][i]),
    Red   = as.integer(nlcd_table$Red[i]),
    Green = as.integer(nlcd_table$Green[i]),
    Blue  = as.integer(nlcd_table$Blue[i])
  )
  foreign::write.dbf(vat, paste0(sources(r), ".vat.dbf"))
  vat
}

write_vat(nlcd_wa)
write_vat(nlcd_wa_nad83)
