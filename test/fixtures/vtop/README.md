# VTOP Time Table captures

Captured 2026-12-09 from the user's own VTOP account (vtop.vitap.ac.in, Academics → Time Table), with the
user's permission, read-only: only the semester dropdown was changed. The user logged in themselves; no
credentials were handled. Contains the user's registration number, course list and faculty names
(user-approved, DEC-004/DEC-010; repo is private).

One folder per semester (`<VTOP semesterSubId>_<name>`):

| File | What it is |
|---|---|
| `page_text.txt` | `document.body.innerText` of the page |
| `ctrlA_selection.txt` | Chrome's plain-text selection after pressing Ctrl+A on the page (same serialiser as copy; the clipboard itself could not be read from the automation tool). **This is the closest thing to what a student pastes.** |
| `tables.html` | `outerHTML` of the page's tables only (course list + `#timeTableStyle` grid). No scripts, forms or tokens (scanned 2026-12-09). |
| `screenshot.png` | Full-page screenshot, 1920 px wide desktop Chrome |
| `*.width390.*` | Same page with the window at phone width (390 px viewport). Desktop Chrome, **not a real phone**. |
| `meta.json` | Semester name, capture date, whether a grid exists |

| Folder | Semester | Grid | Days | Columns | Registered cells |
|---|---|---|---|---|---|
| AP2023243_fall_2023-24 | user sem 1 | yes | TUE–SAT | 18 | 27 |
| AP2023247_winter_2023-24 | user sem 2 | yes | TUE–SAT | 19 | 26 |
| AP2024252_fall_2024-25 | user sem 3 | yes | TUE–SAT | 19 | 23 |
| AP2024254_winter_2024-25 | user sem 4 | yes | TUE–SAT | 22 | 22 |
| AP2024257_summer_2024-25 | Short Summer I | yes | MON–SAT | 11 | 40 |
| AP2025262_fall_2025-26 | sem 5 | yes | TUE–SAT | 21 | 26 |
| AP2025264_winter_2025-26 | sem 6 | yes | TUE–SAT | 21 | 22 |
| AP2025266_summer_2025-26 | Short Summer I | yes | MON–SAT | 11 | 40 |
| AP2026272_fall_2026-27 | sem 7 | no (Capstone project only, `NILL - NIL-ONL`) | — | — | 0 |
| AP2026275_winter_2026-27 | sem 8 | no (Internship only, `NILL - NIL-ONL`) | — | — | 0 |

Counts from `ctrlA_selection.txt` (2026-12-09). The four user-semester grids match the hand-transcribed
screenshot fixtures cell for cell: `python -I MD/assets/check_fixtures_against_vtop.py`.
