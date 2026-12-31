# Sample_block_set_up
Setting up blocks to create wetland polygons in. 

Sample Design: 
Stratification methods, we will stratify our special blocks across WIP probabilities, and NLDC classes this will allow us to sample the full spectrum of WIP probabilities and target challenging landscapes for the model. For example we have noticed that the model tends to struggle in developed areas so we can use the NLCD stratification to ensure these cases are captured in our validation dataset. 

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
