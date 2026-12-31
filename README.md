# Sample_block_set_up
Setting up blocks to create wetland polygons in. 

Sample Design: 

Stratification methods, we will stratify our blocks across WIP probabilities, and NLDC classes this will allow us to sample the full spectrum of WIP probabilities and target challenging landscapes for the model. For example we have noticed that the model tends to struggle in developed areas so we can use the NLCD stratification to ensure these cases are captured in our validation dataset. We aim to create validation blocks across the 8 test hucs, but we will first focus our efforts on the Naches, Upper Yakima, and Wenatchee watersheds. Although this first phase of validation data is focused on a subset of watersheds, we will build the sampling blocks across Washington state, so these methods can easily be scaled up. 

We will be using a stratified random sampling scheme, with 10 distinct stratification (strata) based on WIP defined wetland percentage per block, and targeted NLCD class  percentages per block. We will enforce a priority ranking, so each strata will have at least one block sampled (per watershed) before a second block within the same strata is sampled within the same watershed. This will allow us to have flexibility in the amount of blocks sampled per watershed, and strata wall maintaining our randomized sample. 


List of 8 WA HUC-8s: 

17010308	Little Spokane
17020011	Wenatchee
17030001	Upper Yakima
17030002	Naches
17060109	Rock
17110007	Lower Skagit
17110009	Skykomish
17110010	Snoqualmie


Data needed: 

Washington state boundary: sourced from WA DNR 
WA HUC 8 polygons: sourced from National Watershed Boundary Dataset (WBD)
10m WA WIP raster: provided by TealWaters 
NLCD data: we are using the 2025 land cover classification sourced from mrlc.gov

We aim to sample our blocks across 10 strata of WIP defined wetland are percentage, and NLCD classes. 

| Number | Strata |
|:------:|--------|
| 1 | High WIP (everything else) |
| 2 | Middle WIP (everything else) |
| 3 | Low WIP (everything else) |
| 4 | High WIP + Developed |
| 5 | High WIP + Barren lands |
| 6 | Middle WIP + Developed |
| 7 | Middle WIP + Barren lands |
| 8 | Low WIP + NLCD wetlands |
| 9 | Middle WIP + NLCD wetlands |
| 10 | High WIP + NLCD wetlands |
