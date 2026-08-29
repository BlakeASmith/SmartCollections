local logger = require("logger")
local _ = require("gettext")
local ok_lfs, lfs = pcall(require, "libs/libkoreader-lfs")

local METADATA_FILENAMES = {
    "metadata.calibre",
    ".metadata.calibre",
    ".calibre.metadata",
}

local MetaIndex = {
    _books = nil,
    _columns = {},
    tag_index = {},
    custom_index = {},
    _meta_source = nil,
    _meta_path = nil,
    _meta_stripped = false,
}

local function trim(s)
    if not s then return "" end
    return s:match("^%s*(.-)%s*$")
end

local function split_csv(val)
    if not val or val == "" then
        return {}
    end
    if type(val) == "table" then
        local out = {}
        for _, entry in ipairs(val) do
            local cleaned = trim(entry)
            if cleaned ~= "" then
                table.insert(out, cleaned)
            end
        end
        return out
    end
    local t = {}
    for part in string.gmatch(val, "[^,]+") do
        local cleaned = trim(part)
        if cleaned ~= "" then
            table.insert(t, cleaned)
        end
    end
    return t
end

local function split_hier(val)
    if not val or val == "" then
        return {}
    end
    local parts = {}
    for part in string.gmatch(val, "[^%.]+") do
        local cleaned = trim(part)
        if cleaned ~= "" then
            table.insert(parts, cleaned)
        end
    end
    return parts
end

local function get_data_dir()
    local ok_ds, DataStorage = pcall(require, "datastorage")
    if not ok_ds or not DataStorage then
        return nil
    end
    local ok_dir, dir = pcall(function()
        return DataStorage:getDataDir()
    end)
    if ok_dir and type(dir) == "string" and dir ~= "" then
        return dir
    end
    return nil
end

local function detect_library_root()
    local root

    -- 1) User-configured home_dir.
    local ok_settings, G = pcall(function() return G_reader_settings end)
    if ok_settings and G and type(G.readSetting) == "function" then
        local home = G:readSetting("home_dir")
        if type(home) == "string" and home ~= "" then
            root = home
        end
    end

    -- 2) Device default library root.
    if not root or root == "" then
        local ok_dev, Device = pcall(require, "device")
        if ok_dev and Device and type(Device.home_dir) == "string" and Device.home_dir ~= "" then
            root = Device.home_dir
        end
    end

    -- 3) File manager default dir.
    if not root or root == "" then
        local ok_fm, filemanagerutil = pcall(require, "apps/filemanager/filemanagerutil")
        if ok_fm and filemanagerutil and type(filemanagerutil.getDefaultDir) == "function" then
            local ok_def, def = pcall(filemanagerutil.getDefaultDir)
            if ok_def and type(def) == "string" and def ~= "" then
                root = def
            end
        end
    end

    -- 4) Last resort: KOReader data dir.
    if not root or root == "" then
        local ok_ds, DataStorage = pcall(require, "datastorage")
        if ok_ds then
            local ok_root, res = pcall(function()
                if DataStorage.getFullDataDir then
                    return DataStorage:getFullDataDir() or DataStorage:getDataDir()
                else
                    return DataStorage:getDataDir()
                end
            end)
            if ok_root and type(res) == "string" and res ~= "" then
                root = res
            end
        end
    end

    return root
end

local function get_file_fingerprint(prefix, path)
    if not ok_lfs or not lfs or not path or path == "" then
        return nil
    end
    if lfs.attributes(path, "mode") ~= "file" then
        return nil
    end
    local size = lfs.attributes(path, "size") or 0
    local mtime = lfs.attributes(path, "modification") or 0
    return string.format("%s|%s|%s|%s", prefix, path, tostring(size), tostring(mtime))
end

function MetaIndex:invalidate()
    self._books = nil
    self._columns = {}
    self.tag_index = {}
    self.custom_index = {}
    self._meta_source = nil
    self._meta_path = nil
    self._meta_stripped = false
end

local function find_metadata_in_dir(dir)
    if not ok_lfs or not lfs or not dir or dir == "" then
        return nil, nil
    end
    for _, name in ipairs(METADATA_FILENAMES) do
        local path = dir .. "/" .. name
        if lfs.attributes(path, "mode") == "file" then
            return path, dir
        end
    end
    return nil, nil
end

local function resolve_column_name(key, meta)
    if type(meta) == "table" then
        if type(meta.label) == "string" and meta.label ~= "" then
            return meta.label
        end
        if type(meta.name) == "string" and meta.name ~= "" then
            return meta.name
        end
        if type(meta.search_terms) == "table" then
            for _, term in ipairs(meta.search_terms) do
                if type(term) == "string" and term ~= "" and not term:match("^#") then
                    return term
                end
            end
            if type(meta.search_terms[1]) == "string" and meta.search_terms[1] ~= "" then
                return meta.search_terms[1]:gsub("^#", "")
            end
        end
    end
    if type(key) == "string" then
        return key:gsub("^#", "")
    end
    return key
end

local function normalize_custom_value(val)
    if val == nil then
        return nil
    end
    if type(val) == "table" then
        local collected = {}
        local has_array = false
        for _, part in ipairs(val) do
            has_array = true
            local cleaned = trim(tostring(part))
            if cleaned ~= "" then
                table.insert(collected, cleaned)
            end
        end
        if not has_array then
            for _, part in pairs(val) do
                if type(part) == "string" or type(part) == "number" then
                    local cleaned = trim(tostring(part))
                    if cleaned ~= "" then
                        table.insert(collected, cleaned)
                    end
                end
            end
        end
        if #collected == 0 then
            return nil
        end
        return table.concat(collected, ",")
    end
    local cleaned = trim(tostring(val))
    if cleaned == "" then
        return nil
    end
    return cleaned
end

local function register_custom_column(self, colname, val, datatype)
    if not colname or colname == "" then
        return
    end
    self._columns[colname] = self._columns[colname] or { hierarchical = false, numeric = false }
    if datatype then
        self._columns[colname].datatype = datatype
        if datatype == "int" or datatype == "float" or datatype == "rating" then
            self._columns[colname].numeric = true
        end
    end
    if type(val) == "string" and val ~= "" then
        if val:find("%.") then
            self._columns[colname].hierarchical = true
        end
        if not self._columns[colname].numeric then
            local cleaned = val:gsub("[,%s]", "")
            if tonumber(cleaned) then
                self._columns[colname].numeric = true
            end
        end
    end
end

local function extract_user_metadata_columns(self, book, user_metadata)
    if type(user_metadata) ~= "table" then
        return
    end
    for key, meta in pairs(user_metadata) do
        if type(meta) == "table" then
            local colname = resolve_column_name(key, meta)
            local datatype = type(meta.datatype) == "string" and meta.datatype or nil
            register_custom_column(self, colname, nil, datatype)
            local val = normalize_custom_value(meta["#value#"])
            if not val then
                val = normalize_custom_value(meta["#extra#"])
            end
            if val then
                book.calibre_custom[colname] = val
                register_custom_column(self, colname, val, datatype)
            end
        end
    end
end

-- Search for a Calibre metadata JSON file starting at `root_dir`.
-- Walks parent directories first, then subfolders.
-- Returns (metadata_path, library_root_dir) or (nil, nil) if not found.
local function find_calibre_metadata(root_dir)
    if not ok_lfs or not lfs or not root_dir or root_dir == "" then
        return nil, nil
    end

    -- 1) Walk up from the starting directory (common when home_dir is a subfolder).
    do
        local dir = root_dir:gsub("/+$", "")
        local up_depth = 0
        local max_up = 8
        while dir and dir ~= "" and up_depth <= max_up do
            local meta_path, lib_root = find_metadata_in_dir(dir)
            if meta_path then
                return meta_path, lib_root
            end
            local parent = dir:match("(.+)/[^/]+$")
            if not parent or parent == dir then
                break
            end
            dir = parent
            up_depth = up_depth + 1
        end
    end

    -- 2) Walk down into subfolders.
    local max_depth = 4
    local queue = { { path = root_dir, depth = 0 } }

    -- We skip some KOReader-internal directories that will never contain a
    -- Calibre library to keep traversal cheap.
    local skip = {
        cache = true,
        plugins = true,
        ota = true,
        screenshots = true,
        history = true,
        docsettings = true,
        hashdocsettings = true,
        settings = true,
        clipboard = true,
        styletweaks = true,
    }

    local head = 1
    while head <= #queue do
        local item = queue[head]
        head = head + 1
        local dir = item.path
        local depth = item.depth

        local meta_path, lib_root = find_metadata_in_dir(dir)
        if meta_path then
            return meta_path, lib_root
        end

        if depth < max_depth then
            local ok_iter, iter, dir_obj, err = pcall(lfs.dir, dir)
            if ok_iter and iter then
                for entry in iter, dir_obj do
                    if entry ~= "." and entry ~= ".." then
                        local child = dir .. "/" .. entry
                        local mode = lfs.attributes(child, "mode")
                        if mode == "directory" and not skip[entry] then
                            table.insert(queue, { path = child, depth = depth + 1 })
                        end
                    end
                end
            else
                logger.dbg("SmartCollections.MetaIndex: unable to scan directory", dir, err)
            end
        end
    end

    return nil, nil
end

-- Load a Calibre metadata JSON file in a way that's friendly to low‑memory
-- devices: try full rapidjson.load first (to preserve user_metadata and
-- custom columns), and only fall back to rapidjson.load_calibre if that
-- fails (e.g., due to memory constraints).
local function load_calibre_metadata_json(path)
    local ok_json, rapidjson = pcall(require, "rapidjson")
    if not ok_json or not rapidjson then
        return nil, "rapidjson not available"
    end
    -- First, try the generic loader, which returns the full JSON tree.
    local ok, data, err = pcall(rapidjson.load, path)
    if not ok or not data then
        -- If that failed and load_calibre is available (optimized for
        -- Calibre's metadata format), try that as a fallback.
        if type(rapidjson.load_calibre) == "function" then
            ok, data, err = pcall(rapidjson.load_calibre, path)
        end
    end
    if not ok then
        return nil, err
    end
    return data, err
end

function MetaIndex:ensureLoaded()
    if self._books then
        return
    end

    self._meta_source = nil
    self._meta_path = nil
    self._meta_stripped = false

    local books
    local saw_user_metadata = false

    -- 1) Primary source: Calibre `.metadata.calibre` / `.calibre.metadata`
    --    discovered by walking from the user's KOReader home folder (file browser root).
    do
        local ok_json = pcall(require, "rapidjson")
        if ok_json then
            local root

            -- 1a) User-configured home_dir, if available.
            local ok_settings, G = pcall(function() return G_reader_settings end)
            if ok_settings and G and type(G.readSetting) == "function" then
                local home = G:readSetting("home_dir")
                if type(home) == "string" and home ~= "" then
                    root = home
                end
            end

            -- 1b) Device.home_dir as a fallback (per-device default library root).
            if (not root or root == "") then
                local ok_dev, Device = pcall(require, "device")
                if ok_dev and Device and type(Device.home_dir) == "string" and Device.home_dir ~= "" then
                    root = Device.home_dir
                end
            end

            -- 1c) File manager default dir as another fallback.
            if (not root or root == "") then
                local ok_fm, filemanagerutil = pcall(require, "apps/filemanager/filemanagerutil")
                if ok_fm and filemanagerutil and type(filemanagerutil.getDefaultDir) == "function" then
                    local ok_def, def = pcall(filemanagerutil.getDefaultDir)
                    if ok_def and type(def) == "string" and def ~= "" then
                        root = def
                    end
                end
            end

            -- 1d) Last resort: KOReader data dir (for desktop/dev setups).
            if not root or root == "" then
                local ok_ds, DataStorage = pcall(require, "datastorage")
                if ok_ds then
                    local ok_root, res = pcall(function()
                        if DataStorage.getFullDataDir then
                            return DataStorage:getFullDataDir() or DataStorage:getDataDir()
                        else
                            return DataStorage:getDataDir()
                        end
                    end)
                    if ok_root and type(res) == "string" and res ~= "" then
                        root = res
                    end
                end
            end

            if root then
                -- 1e) Optional manual override: a single metadata file placed
                --     under KOReader's cache directory so it works even if
                --     the real Calibre library lives on a storage location
                --     that lfs cannot traverse (e.g., SAF-only SD card).
                do
                    local ok_ds, DataStorage = pcall(require, "datastorage")
                    if ok_ds then
                        local base = DataStorage:getDataDir()
                        local manual = base .. "/cache/smartcollections.metadata.calibre"
                        if ok_lfs and lfs and lfs.attributes(manual, "mode") == "file" then
                            local data, jerr = load_calibre_metadata_json(manual)
                            if data and type(data) == "table" then
                                books = self:normalizeFromCalibreJson(root, data)
                                self._meta_source = "manual"
                                self._meta_path = manual
                                for _, item in ipairs(data) do
                                    if type(item.user_metadata) == "table" and next(item.user_metadata) then
                                        saw_user_metadata = true
                                        break
                                    end
                                end
                                logger.dbg("SmartCollections.MetaIndex: loaded metadata from manual override", manual)
                            else
                                logger.warn("SmartCollections.MetaIndex: unable to load manual override metadata from", manual, jerr)
                            end
                        end
                    end
                end

                -- 1f) Automatic discovery: look for `.metadata.calibre` /
                --     `.calibre.metadata` around the home folder.
                if not books then
                    local meta_path, lib_root = find_calibre_metadata(root)
                    if meta_path and lib_root then
                        local data, jerr = load_calibre_metadata_json(meta_path)
                        if data and type(data) == "table" then
                            books = self:normalizeFromCalibreJson(lib_root, data)
                            self._meta_source = "calibre_json"
                            self._meta_path = meta_path
                            for _, item in ipairs(data) do
                                if type(item.user_metadata) == "table" and next(item.user_metadata) then
                                    saw_user_metadata = true
                                    break
                                end
                            end
                            logger.dbg("SmartCollections.MetaIndex: loaded metadata from", meta_path)
                        else
                            logger.warn("SmartCollections.MetaIndex: unable to load calibre metadata from", meta_path, jerr)
                        end
                    end
                end
            end
        end
    end

    -- 2) Last-resort Calibre search cache (core KOReader cache file, no plugin dependency).
    if not books or #books == 0 then
        local ok_ds, DataStorage = pcall(require, "datastorage")
        local ok_persist, Persist = pcall(require, "persist")
        if ok_ds and ok_persist then
            local cache_path = DataStorage:getDataDir() .. "/cache/calibre/books.dat"
            local cache = Persist:new{
                path = cache_path,
                codec = "zstd",
            }
            local exists_ok, exists = pcall(function() return cache:exists() end)
            if exists_ok and exists then
                local raw, err = cache:load()
                if raw then
                    books = self:normalizeFromCalibreCompanion(raw)
                    self._meta_source = "calibre_cache"
                    self._meta_path = cache_path
                    logger.dbg("SmartCollections.MetaIndex: loaded metadata from Calibre search cache")
                else
                    logger.warn("SmartCollections.MetaIndex: failed to load Calibre cache:", err)
                end
            end
        end
    end

    -- 3) Fallback when no Calibre metadata is available.
    if not books then
        -- 3a) Last-resort fallback: KOReader's ReadHistory so we at least
        --     see books the user has opened.
        local rh_ok, ReadHistory = pcall(require, "readhistory")
        if rh_ok and ReadHistory and type(ReadHistory.hist) == "table" then
            books = self:normalizeFromReadHistory(ReadHistory.hist)
            self._meta_source = "readhistory"
            logger.dbg("SmartCollections.MetaIndex: loaded metadata from ReadHistory")
        else
            logger.warn("SmartCollections.MetaIndex: no metadata source available")
            books = {}
        end
    end

    if self._meta_source == "calibre_json" and books and #books > 0 and not saw_user_metadata then
        self._meta_stripped = true
    end
    if self._meta_source == "manual" and books and #books > 0 and not saw_user_metadata then
        self._meta_stripped = true
    end

    self._books = books or {}
end

-- Lightweight source fingerprint so callers can decide if a rebuild is needed
-- without parsing the full metadata set.
function MetaIndex:getSourceFingerprint()
    local data_dir = get_data_dir()
    local root = detect_library_root()

    if data_dir then
        local manual = data_dir .. "/cache/smartcollections.metadata.calibre"
        local fp = get_file_fingerprint("manual", manual)
        if fp then
            return fp
        end
    end

    if root then
        local meta_path = find_calibre_metadata(root)
        local fp = get_file_fingerprint("calibre", meta_path)
        if fp then
            return fp
        end
    end

    if data_dir then
        local cache = data_dir .. "/cache/calibre/books.dat"
        local fp = get_file_fingerprint("calibre_cache", cache)
        if fp then
            return fp
        end
    end

    return "none"
end

function MetaIndex:normalizeFromCalibreCompanion(raw_list)
    local books = {}
    for _, item in ipairs(raw_list or {}) do
        local path = item.path or item.file or item.filename
        -- Calibre metadata search plugin uses rootpath + lpath instead.
        if not path and item.rootpath and item.lpath then
            path = item.rootpath .. "/" .. item.lpath
        end
        if path then
            local series = item.series
            if type(series) ~= "string" then
                series = nil
            end
            local comments = item.comments or item.description
            if type(comments) ~= "string" then
                comments = nil
            end
            local book = {
                path = path,
                title = item.title or "",
                authors = split_csv(item.authors),
                tags = split_csv(item.tags),
                series = series,
                comments = comments,
                calibre_custom = {},
                status = nil,
                collections = nil,
            }

            if item.custom_columns then
                for col, val in pairs(item.custom_columns) do
                    if type(val) == "table" then
                        local collected = {}
                        for _, part in pairs(val) do
                            table.insert(collected, tostring(part))
                        end
                        book.calibre_custom[col] = table.concat(collected, ",")
                    elseif val ~= nil then
                        book.calibre_custom[col] = tostring(val)
                    end
                    local stored = book.calibre_custom[col]
                    if type(stored) == "string" then
                        self._columns[col] = self._columns[col] or { hierarchical = false, numeric = false }
                        if stored:find("%.") then
                            self._columns[col].hierarchical = true
                        end
                        if not self._columns[col].numeric then
                            local cleaned = stored:gsub("[,%s]", "")
                            if tonumber(cleaned) then
                                self._columns[col].numeric = true
                            end
                        end
                    end
                end
            end

            self:indexBook(book)
            self:enrichWithKoreaderMetadata(book)
            table.insert(books, book)
        end
    end
    return books
end

-- Normalize entries loaded directly from `.metadata.calibre`.
-- `library_path` is the Calibre library root; each item is a raw Calibre JSON object.
function MetaIndex:normalizeFromCalibreJson(library_path, raw_list)
    local books = {}
    for _, item in ipairs(raw_list or {}) do
        local lpath = item.lpath
        local path
        if type(lpath) == "string" then
            path = library_path .. "/" .. lpath
        end
        if path then
            local authors = item.authors
            if type(authors) == "string" then
                authors = split_csv(authors)
            end
            local tags = item.tags
            if type(tags) == "string" then
                tags = split_csv(tags)
            end
            local series = item.series
            if type(series) ~= "string" then
                series = nil
            end
            local comments = item.comments
            if type(comments) ~= "string" then
                comments = nil
            end
            local book = {
                path = path,
                title = item.title or "",
                authors = authors or {},
                tags = tags or {},
                series = series,
                comments = comments,
                calibre_custom = {},
                status = nil,
                collections = nil,
            }

            -- Extract custom columns from user_metadata entries.
            extract_user_metadata_columns(self, book, item.user_metadata)

            self:indexBook(book)
            self:enrichWithKoreaderMetadata(book)
            table.insert(books, book)
        end
    end
    return books
end

function MetaIndex:normalizeFromKoreader(raw_list)
    local books = {}
    for _, item in ipairs(raw_list or {}) do
        local path = item.filepath or item.path or item.file
        if path then
            local tags = item.tags or item.keywords
            local authors = item.authors
            if type(tags) == "string" then
                tags = split_csv(tags)
            end
            if type(authors) == "string" then
                authors = split_csv(authors)
            end
            local series = item.series
            if type(series) ~= "string" then
                series = nil
            end
            local comments = item.comments or item.description
            if type(comments) ~= "string" then
                comments = nil
            end
            local book = {
                path = path,
                title = item.title or "",
                authors = authors or {},
                tags = tags or {},
                series = series,
                comments = comments,
                calibre_custom = {},
                status = nil,
                collections = nil,
            }
            if item.custom_columns then
                for col, val in pairs(item.custom_columns) do
                    if type(val) == "string" then
                        book.calibre_custom[col] = val
                    elseif type(val) == "table" then
                        book.calibre_custom[col] = table.concat(val, ",")
                    end
                    local stored = book.calibre_custom[col]
                    if type(stored) == "string" then
                        self._columns[col] = self._columns[col] or { hierarchical = false, numeric = false }
                        if stored:find("%.") then
                            self._columns[col].hierarchical = true
                        end
                        if not self._columns[col].numeric then
                            local cleaned = stored:gsub("[,%s]", "")
                            if tonumber(cleaned) then
                                self._columns[col].numeric = true
                            end
                        end
                    end
                end
            end
            self:indexBook(book)
            self:enrichWithKoreaderMetadata(book)
            table.insert(books, book)
        end
    end
    return books
end
function MetaIndex:normalizeFromReadHistory(hist)
    local books = {}
    for _, item in ipairs(hist or {}) do
        if item.file then
            local title = item.text
            if type(title) ~= "string" then
                title = ""
            end
            local book = {
                path = item.file,
                title = title,
                authors = {},
                tags = {},
                series = nil,
                comments = nil,
                calibre_custom = {},
                status = nil,
                collections = nil,
            }
            self:indexBook(book)
            self:enrichWithKoreaderMetadata(book)
            table.insert(books, book)
        end
    end
    return books
end

-- Enrich a normalized book entry with KOReader-specific metadata such as
-- reading status and collection membership.
function MetaIndex:enrichWithKoreaderMetadata(book)
    if not book or not book.path then
        return
    end

    -- Reading status: "new", "reading", "abandoned", "complete".
    local ok_bl, BookList = pcall(require, "ui/widget/booklist")
    if ok_bl and BookList and type(BookList.getBookStatus) == "function" then
        local ok_status, status = pcall(BookList.getBookStatus, book.path)
        if ok_status and type(status) == "string" then
            book.status = status
        end
    end

    -- Collections this book belongs to.
    local ok_rc, ReadCollection = pcall(require, "readcollection")
    if ok_rc and ReadCollection and type(ReadCollection.getCollectionsWithFile) == "function" then
        local ok_cols, cols = pcall(ReadCollection.getCollectionsWithFile, ReadCollection, book.path)
        if ok_cols and type(cols) == "table" then
            book.collections = cols
        end
    end
end

function MetaIndex:indexBook(book)
    for _, tag in ipairs(book.tags or {}) do
        local lower = tag:lower()
        if lower:find("%.") then
            for _, part in ipairs(split_hier(lower)) do
                self:addToTagIndex(part, book.path)
            end
        else
            self:addToTagIndex(lower, book.path)
        end
    end

    for col, val in pairs(book.calibre_custom or {}) do
        if type(val) == "string" then
            local lower = val:lower()
            if lower:find("%.") then
                local parts = split_hier(lower)
                local last = parts[#parts]
                if last then
                    self:addToCustomIndex(col, last, book.path)
                end
            else
                self:addToCustomIndex(col, lower, book.path)
            end
        end
    end
end

function MetaIndex:addToTagIndex(tag, path)
    if tag == "" then
        return
    end
    self.tag_index[tag] = self.tag_index[tag] or {}
    table.insert(self.tag_index[tag], path)
end

function MetaIndex:addToCustomIndex(col, val, path)
    if val == "" then
        return
    end
    self.custom_index[col] = self.custom_index[col] or {}
    self.custom_index[col][val] = self.custom_index[col][val] or {}
    table.insert(self.custom_index[col][val], path)
end

function MetaIndex:getBooks()
    self:ensureLoaded()
    return self._books
end

-- Return a list of the most common tags (lowercased),
-- sorted by descending frequency, limited to `limit` entries.
function MetaIndex:getTopTags(limit, books)
    self:ensureLoaded()
    limit = limit or 5

    local counts = {}

    if books and #books > 0 then
        for _, book in ipairs(books) do
            for _, tag in ipairs(book.tags or {}) do
                local lower = tag:lower()
                if lower:find("%.") then
                    for _, part in ipairs(split_hier(lower)) do
                        counts[part] = (counts[part] or 0) + 1
                    end
                else
                    counts[lower] = (counts[lower] or 0) + 1
                end
            end
        end

        local arr = {}
        for tag, count in pairs(counts) do
            table.insert(arr, { tag = tag, count = count })
        end
        table.sort(arr, function(a, b)
            if a.count ~= b.count then
                return a.count > b.count
            end
            return a.tag < b.tag
        end)

        local top = {}
        for i = 1, math.min(limit, #arr) do
            table.insert(top, arr[i].tag)
        end
        return top
    end

    for tag, paths in pairs(self.tag_index or {}) do
        table.insert(counts, { tag = tag, count = #paths })
    end
    table.sort(counts, function(a, b)
        if a.count ~= b.count then
            return a.count > b.count
        end
        return a.tag < b.tag
    end)

    local top = {}
    for i = 1, math.min(limit, #counts) do
        table.insert(top, counts[i].tag)
    end
    return top
end

function MetaIndex:getManualOverridePath()
    local ok_ds, DataStorage = pcall(require, "datastorage")
    if ok_ds then
        return DataStorage:getDataDir() .. "/cache/smartcollections.metadata.calibre"
    end
    return "koreader/cache/smartcollections.metadata.calibre"
end

function MetaIndex:getMetadataDiagnostics()
    self:ensureLoaded()
    local column_count = 0
    for _name in pairs(self._columns or {}) do
        column_count = column_count + 1
    end

    local manual_path = self:getManualOverridePath()
    local manual_exists = false
    if ok_lfs and lfs and manual_path then
        manual_exists = lfs.attributes(manual_path, "mode") == "file"
    end

    local sample_keys = {}
    local sample_key_count = 0
    for _, book in ipairs(self._books or {}) do
        if book.calibre_custom and next(book.calibre_custom) then
            for key in pairs(book.calibre_custom) do
                if not sample_keys[key] then
                    sample_keys[key] = true
                    sample_key_count = sample_key_count + 1
                    if sample_key_count >= 8 then
                        break
                    end
                end
            end
        end
        if sample_key_count >= 8 then
            break
        end
    end

    local key_list = {}
    for key in pairs(sample_keys) do
        table.insert(key_list, key)
    end
    table.sort(key_list)

    return {
        source = self._meta_source,
        path = self._meta_path,
        stripped = self._meta_stripped,
        book_count = #(self._books or {}),
        column_count = column_count,
        manual_override_path = manual_path,
        manual_override_exists = manual_exists,
        sample_column_keys = key_list,
    }
end

local function format_metadata_source(source)
    if source == "manual" then
        return _("manual override file")
    elseif source == "calibre_json" then
        return _("Calibre metadata file on device")
    elseif source == "calibre_cache" then
        return _("KOReader Calibre search cache")
    elseif source == "readhistory" then
        return _("reading history only")
    end
    return _("unknown")
end

function MetaIndex:getMetadataDiagnosticsMessage()
    self:ensureLoaded()
    local diag = self:getMetadataDiagnostics()
    local lines = {
        _("Metadata diagnostics:"),
        _("• Source: ") .. format_metadata_source(diag.source),
    }
    if diag.path then
        table.insert(lines, _("• File: ") .. diag.path)
    end
    table.insert(lines, _("• Books loaded: ") .. tostring(diag.book_count or 0))
    table.insert(lines, _("• Custom columns found: ") .. tostring(diag.column_count or 0))
    table.insert(lines, _("• Override path: ") .. (diag.manual_override_path or ""))
    table.insert(lines, _("• Override file present: ") .. (diag.manual_override_exists and _("yes") or _("no")))
    if diag.stripped then
        table.insert(lines, _("• Custom columns in file: missing (metadata was stripped)"))
    end
    if diag.sample_column_keys and #diag.sample_column_keys > 0 then
        table.insert(lines, _("• Example columns: ") .. table.concat(diag.sample_column_keys, ", "))
    end
    return table.concat(lines, "\n")
end

function MetaIndex:getNoCustomColumnsMessage()
    self:ensureLoaded()
    local diag = self:getMetadataDiagnostics()
    local details = self:getMetadataDiagnosticsMessage()
    if diag.stripped then
        return _(
            "No Calibre custom columns detected. The metadata file was loaded, but it does not contain custom column data (user_metadata).\n\n"
            .. "This usually means the copy on the device is a stripped-down sync file, not the full metadata from your Calibre library on the computer.\n\n"
            .. "On your computer, open the Calibre library folder and copy metadata.calibre to the override path shown below. "
            .. "Use the file from your Calibre library folder on the PC — not a copy already on the e-reader.\n\n"
            .. "fanfic-organizer stores collections in a custom column named collections (lookup: #collections). "
            .. "That is a custom column, not KOReader's Collections shelf filter.\n\n"
        ) .. details
    end
    if diag.source == "readhistory" then
        return _(
            "No Calibre custom columns detected. Smart Collections could not find a Calibre metadata file and is only seeing books from your reading history.\n\n"
            .. "Copy metadata.calibre from your Calibre library on the computer to the override path below. "
            .. "The filename on the device must be exactly smartcollections.metadata.calibre (not just metadata.calibre).\n\n"
        ) .. details
    end
    if diag.source == "calibre_cache" then
        return _(
            "No Calibre custom columns detected. Smart Collections fell back to KOReader's Calibre search cache, which does not include custom columns.\n\n"
            .. "Copy the full metadata.calibre from your Calibre library to the override path below.\n\n"
        ) .. details
    end
    if diag.book_count == 0 then
        return _(
            "No Calibre custom columns detected. A metadata file was found or configured, but no books were loaded from it.\n\n"
            .. "Check that you copied the JSON metadata.calibre file (not metadata.db).\n\n"
        ) .. details
    end
    return _("No Calibre custom columns detected in metadata.\n\n") .. details
end

function MetaIndex:getCustomColumns()
    self:ensureLoaded()
    local cols = {}
    for name, meta in pairs(self._columns) do
        table.insert(cols, {
            name = name,
            hierarchical = meta.hierarchical and true or false,
            numeric = meta.numeric and true or false,
            datatype = meta.datatype,
        })
    end
    table.sort(cols, function(a, b)
        return a.name < b.name
    end)
    return cols
end

-- Return a list of the most common values for the given custom column,
-- sorted by descending frequency, limited to `limit` entries.
function MetaIndex:getTopCustomValues(colname, limit, books)
    self:ensureLoaded()
    if not colname or colname == "" then
        return {}
    end
    limit = limit or 5

    local counts = {}

    if books and #books > 0 then
        for _, book in ipairs(books) do
            local raw = book.calibre_custom and book.calibre_custom[colname]
            if type(raw) == "string" and raw ~= "" then
                local lower = raw:lower()
                if lower:find("%.") then
                    local parts = split_hier(lower)
                    local last = parts[#parts]
                    if last and last ~= "" then
                        counts[last] = (counts[last] or 0) + 1
                    end
                else
                    counts[lower] = (counts[lower] or 0) + 1
                end
            end
        end

        local arr = {}
        for val, count in pairs(counts) do
            table.insert(arr, { val = val, count = count })
        end
        table.sort(arr, function(a, b)
            if a.count ~= b.count then
                return a.count > b.count
            end
            return a.val < b.val
        end)

        local top = {}
        for i = 1, math.min(limit, #arr) do
            table.insert(top, arr[i].val)
        end
        return top
    end

    local per_val = self.custom_index and self.custom_index[colname]
    if not per_val then
        return {}
    end

    for val, paths in pairs(per_val) do
        table.insert(counts, { val = val, count = #paths })
    end
    table.sort(counts, function(a, b)
        if a.count ~= b.count then
            return a.count > b.count
        end
        return a.val < b.val
    end)

    local top = {}
    for i = 1, math.min(limit, #counts) do
        table.insert(top, counts[i].val)
    end
    return top
end

function MetaIndex:filterBooks(filters)
    self:ensureLoaded()
    local results = {}
    for _, book in ipairs(self._books or {}) do
        if self:matches(book, filters) then
            table.insert(results, book)
        end
    end
    return results
end

local function normalize_list(list)
    if not list then
        return nil
    end
    local source = list
    if type(list) == "string" then
        source = split_csv(list)
    end
    local t = {}
    for _, entry in ipairs(source) do
        local cleaned = trim(entry)
        if cleaned ~= "" then
            table.insert(t, cleaned:lower())
        end
    end
    return #t > 0 and t or nil
end

function MetaIndex:matches(book, filters)
    if not filters then
        return true
    end

    local include_tags = normalize_list(filters.include_tags or {})
    if include_tags then
        for _, wanted in ipairs(include_tags) do
            if not self:bookHasTag(book, wanted) then
                return false
            end
        end
    end

    local exclude_tags = normalize_list(filters.exclude_tags or {})
    if exclude_tags then
        for _, banned in ipairs(exclude_tags) do
            if self:bookHasTag(book, banned) then
                return false
            end
        end
    end

    local include_authors = normalize_list(filters.include_authors or {})
    if include_authors then
        local ok = false
        for _, wanted in ipairs(include_authors) do
            if self:bookHasAuthor(book, wanted) then
                ok = true
                break
            end
        end
        if not ok then
            return false
        end
    end

    local exclude_authors = normalize_list(filters.exclude_authors or {})
    if exclude_authors then
        for _, banned in ipairs(exclude_authors) do
            if self:bookHasAuthor(book, banned) then
                return false
            end
        end
    end

    local include_series = normalize_list(filters.include_series or {})
    if include_series then
        local found = false
        local series = book.series and book.series:lower()
        if series then
            for _, s in ipairs(include_series) do
                if series == s then
                    found = true
                    break
                end
            end
        end
        if not found then
            return false
        end
    end

    local exclude_series = normalize_list(filters.exclude_series or {})
    if exclude_series then
        local series = book.series and book.series:lower()
        if series then
            for _, s in ipairs(exclude_series) do
                if series == s then
                    return false
                end
            end
        end
    end

    local status_filters = normalize_list(filters.status or {})
    if status_filters then
        local st = book.status and book.status:lower()
        local ok = false
        if st then
            for _, wanted in ipairs(status_filters) do
                if st == wanted then
                    ok = true
                    break
                end
            end
        end
        if not ok then
            return false
        end
    end

    local include_collections = normalize_list(filters.include_collections or {})
    if include_collections then
        local cols = book.collections
        if not cols or type(cols) ~= "table" then
            return false
        end
        for _, wanted in ipairs(include_collections) do
            local found = false
            for coll_name in pairs(cols) do
                if type(coll_name) == "string" and coll_name:lower() == wanted then
                    found = true
                    break
                end
            end
            if not found then
                return false
            end
        end
    end

    local exclude_collections = normalize_list(filters.exclude_collections or {})
    if exclude_collections then
        local cols = book.collections
        if cols and type(cols) == "table" then
            for _, banned in ipairs(exclude_collections) do
                for coll_name in pairs(cols) do
                    if type(coll_name) == "string" and coll_name:lower() == banned then
                        return false
                    end
                end
            end
        end
    end

    local custom_filters = filters.custom
    if custom_filters then
        for colname, rule in pairs(custom_filters) do
            local raw_val = book.calibre_custom and book.calibre_custom[colname]
            local val = type(raw_val) == "string" and raw_val:lower() or ""
            local meta = self._columns[colname] or {}

            -- Numeric comparison rule: expects rule.op + rule.value.
            if rule.op and rule.value then
                if val == "" then
                    return false
                end
                local cleaned = val:gsub("[,%s]", "")
                local num = tonumber(cleaned)
                local target = tonumber(rule.value)
                if not num or not target then
                    return false
                end
                local ok_cmp
                if rule.op == ">=" then
                    ok_cmp = num >= target
                elseif rule.op == "<=" then
                    ok_cmp = num <= target
                elseif rule.op == ">" then
                    ok_cmp = num > target
                elseif rule.op == "<" then
                    ok_cmp = num < target
                else
                    ok_cmp = (num == target)
                end
                if not ok_cmp then
                    return false
                end
            else
                -- Text / hierarchical matching.
                local base = val
                if meta.hierarchical and val ~= "" then
                    local parts = split_hier(val)
                    base = parts[#parts] or val
                end

                if rule.include then
                    local include_list = normalize_list(rule.include)
                    if include_list then
                        local ok = false
                        for _, wanted in ipairs(include_list) do
                            if base ~= "" and base:find(wanted, 1, true) then
                                ok = true
                                break
                            end
                        end
                        if not ok then
                            return false
                        end
                    end
                end
                if rule.exclude then
                    local exclude_list = normalize_list(rule.exclude)
                    if exclude_list then
                        for _, banned in ipairs(exclude_list) do
                            if base ~= "" and base:find(banned, 1, true) then
                                return false
                            end
                        end
                    end
                end
            end
        end
    end

    return true
end

function MetaIndex:bookHasTag(book, query)
    if not query or query == "" then
        return true
    end
    local lower_query = query:lower()
    for _, tag in ipairs(book.tags or {}) do
        local t = tag:lower()
        if t == lower_query then
            return true
        end
        if t:find("%.") then
            for _, part in ipairs(split_hier(t)) do
                if part == lower_query then
                    return true
                end
            end
        end
    end
    return false
end

function MetaIndex:bookHasAuthor(book, query)
    if not query or query == "" then
        return true
    end
    local lower_query = query:lower()
    for _, author in ipairs(book.authors or {}) do
        if author:lower():find(lower_query, 1, true) then
            return true
        end
    end
    return false
end

return MetaIndex
