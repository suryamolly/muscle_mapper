# Artwork scripts

These scripts turn Ryan Graves' male anatomy (CC BY 4.0) into the other bundled SVGs. Run them from the repository root, in this order:

```bash
pip install shapely
python3 tool/artwork/refine_male.py   # advanced male, changed in place
python3 tool/artwork/make_female.py   # advanced female, from advanced male
python3 tool/artwork/make_minimal.py  # minimal male and female, from advanced
```
