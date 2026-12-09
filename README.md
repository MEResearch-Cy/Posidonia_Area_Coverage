# Posidonia_Area_Coverage
A MATLAB script for estimating seagrass (e.g. Posidonia oceanica) percentage cover over sand from top-down photo-quadrats. 
For each photo, the user clicks the four frame corners. The script straightens the quadrat to a square, classifies seagrass 
and sand pixels with an Otsu threshold on the blue channel, and masks the frame bars. It then reports cover for the whole quadrat 
and for each grid cell. A set of random points is pre-labelled automatically and can be corrected by eye. The point-count estimate 
and its 95% confidence interval are given alongside the pixel-based value.

Requirements: MATLAB R2020a or later; no toolboxes.
