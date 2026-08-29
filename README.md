# Smart Collections (KOReader plugin)

Smart Collections adds AO3-style, metadata‑driven filtering and auto‑updating “smart shelves” to KOReader’s file browser.

It reuses the metadata KOReader already knows about (especially from Calibre) and lets you:

- Filter your library by tags, authors, series, collections, reading status, and custom Calibre columns.
- Create “smart collections” (saved searches) that automatically stay up to date as your library changes.
- Browse results in a normal book list, with full metadata and summary.
- Optionally bind Smart Collections to gestures/hotkeys or custom toolbar buttons via Dispatcher actions.

This plugin is self‑contained and does not modify KOReader’s core files.

**Note:** This plugin works better if you connect your device directly to calibre when transferring metadata rather than going through the calibre metadata plugin. The calibre metadata plugin that ships with KOReader does not pass custom columns into the metadata JSON file, so you won't be able to search by metadata unless you connect the device directly (i.e. as a folder)

## Installation

### KOReader plugin

1. Download or clone this plugin so that you have a folder named:

   - `smartcollections.koplugin/`

2. Copy that folder into KOReader’s user plugin directory on your device:

   - If you run KOReader from a folder:
     - Put it in `koreader/plugins/`

3. Restart KOReader.

4. In KOReader, go to:

   - `Tools → Plugin management` and ensure **Smart Collections** is enabled if needed.

### Calibre plugin (recommended — automatic metadata sync)

To avoid manually copying `metadata.calibre` to the Kobo, install the companion **Smart Collections Metadata Sync** Calibre plugin. It runs when your Kobo is connected over USB and writes full metadata (including fanfic-organizer custom columns like `collections`) to the path Smart Collections reads on the device.

1. Build the plugin zip (or download it from a release, when available):

   ```bash
   python makeplugin.py zip
   ```

2. In Calibre: **Preferences → Plugins → Load plugin from file** → choose `SmartCollectionsSync.zip`.

3. Restart Calibre.

4. Connect the Kobo over USB and let Calibre open it as usual.

5. The plugin deploys automatically after the device finishes syncing. You can also run it manually from the toolbar: **Smart Collections metadata**.

**What it does:** writes `smartcollections.metadata.calibre` to `.adds/koreader/cache/` on the Kobo (KOReader’s default install location). That file includes all Calibre custom columns from your open library for books currently on the device — including fanfic-organizer’s **collections**, **fandom**, **relationships**, etc.

**Typical workflow with fanfic-organizer + Kobo:**

1. Manage your library in Calibre with fanfic-organizer (recompute collections, etc.).
2. Connect the Kobo via USB and send/sync books as you normally would.
3. The Calibre plugin deploys metadata automatically.
4. On the Kobo, open KOReader → **Tools → Smart Collections → show custom columns** to verify `collections` appears.
5. Enable **collections** in Smart Collections settings, then filter via **More filters → Custom columns…**.

Plugin settings (Calibre → Preferences → Plugins → Smart Collections Metadata Sync → Customize plugin):

- **Deploy automatically when a device is connected** — on by default.
- **KOReader folder on device** — default `.adds/koreader` (standard Kobo + KOReader install).


## Where to find it in KOReader

Once enabled, Smart Collections integrates in three places:

- **Search menu (File browser)**  
  - Open the top toolbar → **Search** tab → **Smart Collections**  
  - This opens the main filter dialog.

- **Tools → Smart Collections submenu**
  - `Tools → Smart Collections ▸`
    - `Smart Collections` — opens the filter dialog (same as above).
    - `Smart Collections: settings` — configure rebuild policy and custom columns.
    - `Smart Collections: refresh now` — force smart collections rebuild now.
    - `Smart Collections: show custom columns` — debug view of detected Calibre custom columns.

- **Dispatcher actions (for gestures/hotkeys/toolbar patches)**
  - `smartcollections_filter` → opens the filter dialog.
  - `smartcollections_settings` → opens the Smart Collections settings screen.
  - `smartcollections_rebuild` → forces an immediate smart collections rebuild.

## Metadata sources and requirements

Smart Collections prefers Calibre metadata when available, but it is designed to degrade gracefully.

It will read metadata from, in order of preference:

1. **Standalone Calibre `.metadata.calibre` / `.calibre.metadata` JSON file**:
   - Smart Collections starts from KOReader’s **home folder** (the file browser root the user configured, or the device’s default library root), first looks in that folder and its parents, then walks subfolders to look for a Calibre metadata export.
   - This works completely independently of Calibre Companion or KOReader’s Calibre metadata plugin; those are not required or consulted, and the metadata file may live on a different storage (e.g. SD card) than KOReader itself.
   - If automatic discovery fails (for example due to Android storage permissions), you can manually copy your Calibre `metadata.calibre` file to `koreader/cache/smartcollections.metadata.calibre` on the device; Smart Collections will then treat that as the library metadata, using your KOReader home folder as the library root.
   - **Important:** the override filename must be exactly `smartcollections.metadata.calibre` (inside the `koreader/cache/` folder). Copying `metadata.calibre` into your book library folder is not the same thing.
   - Use **Tools → Smart Collections → show custom columns** to see diagnostics: which file was loaded, how many books were found, and whether custom columns are present.
2. **KOReader’s Calibre search cache** (`cache/calibre/books.dat`) as a very last resort for Calibre data, if that cache exists.
3. **KOReader’s Read History** if no Calibre metadata is available at all (so you can still filter recent books by status/collections even without Calibre).

For full functionality (especially custom columns), using KOReader with a Calibre library is strongly recommended.

**Important:** the Calibre *device* integration used by KOReader (the “Smart device app” / wireless driver) often writes a stripped‑down `metadata.calibre` that omits `user_metadata` (custom columns). KOReader's built-in Calibre plugin may also strip custom columns from the on-device metadata file after it processes the library. Smart Collections can only see custom columns if they are actually present in the metadata file, so you should:

- Either connect your device as a normal USB device or use **Connect to folder** and export from Calibre so the full `metadata.calibre` (including `user_metadata`) is written — then avoid letting KOReader's Calibre plugin rewrite the metadata file, or re-copy it after.
- Or manually copy a full `metadata.calibre` from your Calibre library into `koreader/cache/smartcollections.metadata.calibre` on the device as described above.

### fanfic-organizer

If you use [fanfic-organizer](https://github.com/BlakeASmith/fanfic-organizer) to manage your library, it creates a multi-value custom column with lookup `#collections` and label `collections`. Smart Collections will show this as **collections** in the custom columns list. To filter by it:

1. Ensure full Calibre metadata (with `user_metadata`) is available on the device (see above).
2. Open `Tools → Smart Collections → Smart Collections: settings → Custom columns` and enable **collections**.
3. In the filter dialog, use **More filters → Custom columns…** and set include/exclude rules for your collection names.

Note: **More filters → Collections…** filters KOReader's own collections (shelves), not fanfic-organizer's Calibre Collections column. Use **Custom columns…** for the latter.

## Quick start: basic filter

1. In the file browser, open the search menu and choose **Smart Collections**.
2. In the main dialog:
   - `Tags to include` — e.g. `fluff, hurt/comfort`
   - `Tags to exclude` — e.g. `angst, incomplete`
3. Tap **Search**.

You’ll see a results screen with:

- A list of matching books (title + authors).
- Long‑press on a book to see full details (series, tags, summary/comments).
- A `+` button in the title bar to save results as a collection or smart collection.

## Filtering options

The filter dialog has two levels: quick tag filters and a “More filters…” screen.

### Tag filters (main dialog)

Fields:

- **Tags to include**
- **Tags to exclude**

Hints:

- Tags are comma‑separated (`fluff, romance, space opera`).
- The dialog shows a “Top tags: …” line above the include field:
  - On the first search: based on the whole library.
  - When refining a search: based only on the current result set.

Hierarchical tags (e.g. `5 - Movies and TV Shows.3 - (G - I).Harry Potter`) are split, and **searching by the last component** (`harry potter`) will match them.

### More filters…

Tap **More filters…** in the main dialog to open an additional menu with:

- **Authors…**
- **Series…**
- **Status…** (`new`, `reading`, `finished`, `abandoned`, etc.)
- **Collections…** (include / exclude KOReader collections)
- **Custom columns…**

Each submenu provides:

- “include” and/or “exclude” fields (comma‑separated, case‑insensitive).
- A compact summary so you can see what’s configured at a glance.

### Custom Calibre columns

Smart Collections detects Calibre custom columns and classifies them as:

- **Hierarchical** — values containing dots (`.`), e.g. nested categories.
- **Numeric** — Calibre datatypes like `int`, `float`, `rating`, or strings that look numeric.

You can pick which columns are filterable under:

- `Tools → Smart Collections ▸ Smart Collections: settings`

Rebuild policy is also configured there. Available modes:

- `Daily` — rebuild once per day.
- `On metadata change` — rebuild when metadata source files change.
- `Daily + metadata change` — rebuild on either condition.
- `Manual only` — never rebuild automatically; use `refresh now`.

Then, in **More filters → Custom columns…**, you can define per‑column rules.

For each enabled column:

- Non‑numeric columns:
  - “Values to include” and “Values to exclude” (comma‑separated).
  - Matching is case‑insensitive substring.
  - Hierarchical columns are matched only against the **last part** of the value.
  - The dialog shows **Top values: …** based on either the whole library or the current result set (when refining).

- Numeric columns:
  - You can use expressions like:
    - `>= 10000`
    - `> 50000`
    - `<= 200000`
    - `= 75000` or simply `75000`
  - Commas and spaces in numbers are ignored (`10,000` is fine).
  - These are interpreted as numeric comparisons on the column value.
  - If parsing fails, the value is treated as a simple include string.

Example:

- `#words` (numeric) with filter `>= 10000` matches books with at least 10,000 words.
- `#fandoms` (hierarchical) with include `Harry Potter` matches values like  
  `5 - Movies and TV Shows.3 - (G - I).Harry Potter`.

## Saving and using Smart Collections

From the results screen:

1. Tap the `+` icon in the title bar.
2. In **Save results as collection**:
   - Enter a collection name.
   - Choose:
     - **Save static** — one‑time snapshot collection.
     - **Save smart** — a “smart collection” backed by the current filters.

Behavior:

- Static collections behave like any other KOReader collection.
- Smart collections:
  - Store both the filter definition and the last generated path list.
  - Are checked at startup and rebuilt according to your configured rebuild policy.
  - Are written into KOReader’s regular collections so they look like normal shelves.

Deleting a smart collection from KOReader’s standard collections menu also removes its saved filter, so it will not be recreated.

## Refining a search

When viewing results:

- Tap the `+` button and choose **Refine search**:
  - The filter dialog opens with your previous filters pre‑filled.
  - “Top tags” and “Top values” hints are computed from **the current result set**, not the full library.
  - After you adjust the filters and press **Search**, the new result list is a **subset** of the previous one (not a full restart).

## Dispatcher integration (gestures, hotkeys, custom buttons)

Smart Collections exposes Dispatcher actions you can bind via:

- `Tools → Taps and gestures → Gesture manager`
- Hotkey plugins
- User patches (e.g. toolbar button replacements)

Actions:

- `smartcollections_filter`
  - Category: `general=true`, `filemanager=true`.
  - Opens the Smart Collections filter dialog in the file browser.

- `smartcollections_settings`
  - Category: `general=true`, `filemanager=true`.
  - Opens the Smart Collections settings menu.

- `smartcollections_rebuild`
  - Category: `general=true`, `filemanager=true`.
  - Forces an immediate smart collections rebuild.

Example (gesture):

1. Enable gestures in settings.
2. Assign a gesture (e.g. “lower corner tap”) to:
   - General → **Smart Collections filter**.

Example (toolbar button via user patch):

- A patch can call:

  ```lua
  Dispatcher:execute({ "smartcollections_filter" })

The user interface may be a bit clunky for the moment, I have some ideas for better design but am not sure which direction to go to. If anyone has suggestions it would be appreciated. 

I have never done something like this before so a lot of this was pieced together from other plugins and patches and chat-gpt. I made this mostly for myself because I desperatly needed something that let me perform more complex metadata searches then what I was seeing shipped with KOReader. 

So far I have only tested it on the linux emulator and on my boox (android) reader, so if you test somewhere else and find a problem, please let me know. It was also only tested in the 2025.10 release of KOReader (https://github.com/koreader/koreader/releases/tag/v2025.10).
