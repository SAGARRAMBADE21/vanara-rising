# Asset sources

| Asset | Source | Licence | State |
| --- | --- | --- | --- |
| Shape of the valley | USGS 3D Elevation Program, 1 m maps, project CA_YosemiteNP_2019_D19, four maps (x26y418, x26y419, x27y418, x27y419) | public domain | cut out and mirrored by `land/cut.py`, to be judged by the owner |
| Ground and rock, 11 scans: Rock Face 03, Cliff Side, Mossy Rock, Aerial Grass Rock, Brown Mud Leaves 01, Forest Ground 01, Leafy Grass, Sparse Grass, Ganges River Pebbles, Coast Sand Rocks 02, Red Mud Stones | [Poly Haven](https://polyhaven.com/textures), 491 MB, fetched by `ground/fetch.py` | CC0, free for any use | ten in use, brightness and colour levelled by `ground/pack.py`; Cliff Side is kept for the caves |
