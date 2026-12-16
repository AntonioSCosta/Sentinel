# R2-H concept and ground tools

Reproducible chain for `assets/region/r2h_ground.jpg` (set `R2H_WORK` to a scratch folder, `R2H_PROJECT` to the Godot project):
`fetch.py` (elevation tiles, cached in `$R2H_WORK/dem`) -> `r2h_base.py` -> `r2h_drain.py` -> `r2h_sites.py` ->
`r2h_compose.py mask` -> `r2h_region.py` -> `r2h_compose.py draw` (writes `out/r2h_ground.png`) -> save as JPG.
`../../tools/build_region_r2h.py` then builds `region.json` from the committed `tools/r2h/` inputs.
Elevation: Terrain Tiles (AWS Open Data), SRTM-derived. Not run end to end since the move to env paths.
