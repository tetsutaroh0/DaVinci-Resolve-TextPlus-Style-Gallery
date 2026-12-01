-- Text+ Style Gallery for DaVinci Resolve / Fusion
-- Version 1.3.3
-- Release date: 2026-12-01
--
-- A native Lua Text+ style manager with 100 style slots, SVG previews,
-- multiple Shading Element support, and import/export.
--
-- Copyright (c) 2026 Text+ Style Gallery contributors
-- Licensed under the MIT License.

local VERSION = "1.3.3"
local RELEASE_DATE = "2026-12-01"

local PAGE_SIZE = 10
local PAGE_COUNT = 10
local SLOT_COUNT = PAGE_SIZE * PAGE_COUNT
local FIXED_STYLES_NAME = "textplus_styles_10x10_lua.json"
local PYTHON_STYLES_NAME = "textplus_styles_10x10.json"
local LEGACY_STYLES_NAME = "textplus_styles_8x8.json"
local CURRENT_CLIP_OPTION = "Playhead Clip"
-- v1.3.0: apply to the clips selected on the timeline (Timeline:GetSelectedClips)
local SELECTED_CLIPS_OPTION = "Selected Clips"
local PREVIEW_TEXT = "Aaあア123"
local THUMB_W, THUMB_H = 190, 54
-- Bump when the SVG renderer changes; cached thumbnails without this stamp
-- are re-rendered automatically (v1.2.0: real gradient thumbnails).
local THUMB_RENDERER_STAMP = "tpsg-thumb-renderer:1.2.7"
local CARD_BG = "#252525"

local COLOR_OPTIONS = {
    SELECTED_CLIPS_OPTION, CURRENT_CLIP_OPTION, "Any",
    "Orange", "Apricot", "Yellow", "Lime", "Olive", "Green",
    "Teal", "Navy", "Blue", "Purple", "Violet", "Pink",
    "Tan", "Beige", "Brown", "Chocolate"
}

-- ---------------------------------------------------------------------------
-- Small compatibility helpers
-- ---------------------------------------------------------------------------

local function safe_call(fn, ...)
    local ok, a, b, c = pcall(fn, ...)
    if ok then return a, b, c end
    return nil
end

local function script_dir()
    local src = debug.getinfo(1, "S").source or ""
    if src:sub(1, 1) == "@" then src = src:sub(2) end
    local dir = src:match("^(.*)[/\\][^/\\]+$")
    if dir and dir ~= "" then return dir end
    return "."
end

local function path_join(a, b)
    if not a or a == "" then return b end
    local sep = package.config:sub(1, 1)
    if a:sub(-1) == "/" or a:sub(-1) == "\\" then return a .. b end
    return a .. sep .. b
end

local function file_exists(path)
    local f = io.open(path, "rb")
    if f then f:close(); return true end
    return false
end

local function ensure_dir(path)
    if not path or path == "" then return false end
    if bmd and bmd.createdir then
        local ok = pcall(function() bmd.createdir(path) end)
        if ok then return true end
    end
    if package.config:sub(1,1) == "\\" then
        os.execute('mkdir "' .. path .. '" >nul 2>nul')
    else
        os.execute('mkdir -p "' .. path .. '" >/dev/null 2>&1')
    end
    return true
end

local function user_data_dir()
    local candidates = {}
    local appdata = os.getenv("APPDATA")
    local localappdata = os.getenv("LOCALAPPDATA")
    local home = os.getenv("HOME") or os.getenv("USERPROFILE")
    if appdata and appdata ~= "" then table.insert(candidates, path_join(appdata, "TextPlusStyleGallery")) end
    if localappdata and localappdata ~= "" then table.insert(candidates, path_join(localappdata, "TextPlusStyleGallery")) end
    if home and home ~= "" then table.insert(candidates, path_join(home, ".TextPlusStyleGallery")) end
    table.insert(candidates, path_join(script_dir(), "TextPlusStyleGalleryData"))

    for _, p in ipairs(candidates) do
        ensure_dir(p)
        local probe = path_join(p, ".write_test")
        local f = io.open(probe, "wb")
        if f then
            f:write("ok"); f:close(); os.remove(probe)
            return p
        end
    end
    return script_dir()
end

local USER_DATA_DIR = user_data_dir()
local GRADIENT_THUMB_DIAG_LOG = path_join(USER_DATA_DIR, "textplus_style_gallery_gradient_thumbnail_diagnostic.log")
local STYLES_FILE = path_join(USER_DATA_DIR, FIXED_STYLES_NAME)
local LOG_FILE = path_join(USER_DATA_DIR, "textplus_style_gallery_lua.log")
local THUMB_DIR = path_join(USER_DATA_DIR, "thumb_cache_lua")
ensure_dir(THUMB_DIR)

local function log_line(msg)
    local f = io.open(LOG_FILE, "ab")
    if not f then return end
    f:write(os.date("[%Y-%m-%d %H:%M:%S] "), tostring(msg), "\n")
    f:close()
end

-- v1.3.3: small key=value settings file for UI options that should persist
-- between sessions (currently only "apply_alignment").
local SETTINGS_FILE = path_join(USER_DATA_DIR, "textplus_style_gallery_settings.txt")

local function load_settings()
    local s = {}
    local f = io.open(SETTINGS_FILE, "rb")
    if not f then return s end
    for line in f:lines() do
        local k, v = tostring(line):match("^%s*([%w_]+)%s*=%s*(.-)%s*$")
        if k then s[k] = v end
    end
    f:close()
    return s
end

local function save_settings(s)
    local f = io.open(SETTINGS_FILE, "wb")
    if not f then return false end
    local keys = {}
    for k in pairs(s) do keys[#keys+1] = k end
    table.sort(keys)
    for _, k in ipairs(keys) do f:write(k, "=", tostring(s[k]), "\n") end
    f:close()
    return true
end

local SETTINGS = load_settings()
-- v1.3.3: Anchor / Justify are NOT applied unless the user opts in
-- (GitHub issue #1: applying a style should not move the destination text).
local APPLY_ALIGNMENT = (SETTINGS.apply_alignment == "1")

-- v1.1.0-test2 diagnostic log. This is intentionally separate from the normal
-- runtime log so users can share one compact file containing only Text+ input
-- diagnostics captured while testing Gradient / Border Fill / Border Outline.
local DIAG_LOG_FILE = path_join(USER_DATA_DIR, "textplus_style_gallery_gradient_diagnostic.log")
local DIAG_GRADIENT_SETTINGS_FILE = path_join(USER_DATA_DIR, "textplus_style_gallery_gradient_probe.setting")

local function diag_line(msg)
    local f = io.open(DIAG_LOG_FILE, "ab")
    if not f then return end
    f:write(tostring(msg), "\n")
    f:close()
end

local function diag_escape_string(v)
    local s = tostring(v or "")
    s = s:gsub("\\", "\\\\"):gsub("\r", "\\r"):gsub("\n", "\\n"):gsub("\t", "\\t")
    if #s > 500 then s = s:sub(1, 500) .. "...<truncated>" end
    return s
end

local function diag_repr(v, depth, seen)
    depth = depth or 0
    seen = seen or {}
    local tv = type(v)
    if tv == "nil" then return "nil" end
    if tv == "string" then return '"' .. diag_escape_string(v) .. '"' end
    if tv == "number" or tv == "boolean" then return tostring(v) end
    if tv ~= "table" then
        return "<" .. tv .. ":" .. diag_escape_string(v) .. ">"
    end
    if seen[v] then return "<cycle>" end
    if depth >= 8 then return "<table depth-limit>" end
    seen[v] = true
    local keys = {}
    for k in pairs(v) do keys[#keys+1] = k end
    table.sort(keys, function(a,b) return tostring(a) < tostring(b) end)
    local parts = {}
    local limit = math.min(#keys, 120)
    for n=1,limit do
        local k = keys[n]
        parts[#parts+1] = "[" .. diag_repr(k, depth+1, seen) .. "]=" .. diag_repr(v[k], depth+1, seen)
    end
    if #keys > limit then parts[#parts+1] = "...<" .. tostring(#keys-limit) .. " more>" end
    seen[v] = nil
    return "{" .. table.concat(parts, ", ") .. "}"
end

local function diag_attr(attrs, key)
    if type(attrs) ~= "table" then return "" end
    local v = attrs[key]
    if v == nil then return "" end
    return tostring(v)
end

local function diag_json_safe_value(v, depth)
    depth = depth or 0
    if depth > 8 then return nil, false end
    local tv = type(v)
    if tv == "nil" then return nil, true end
    if tv == "number" or tv == "string" or tv == "boolean" then return v, true end
    if tv ~= "table" then
        local n = tonumber(v)
        if n then return n, true end
        return nil, false
    end
    local out = {}
    for k,value in pairs(v) do
        local converted, ok = diag_json_safe_value(value, depth+1)
        if not ok then return nil, false end
        out[k] = converted
    end
    return out, true
end

-- v1.1.0-test3: deep Gradient probe. Fusion exposes ShadingGradientN as a
-- Gradient userdata, so normal JSON conversion cannot inspect its color stops.
-- This probe tries several read-only representations and, most importantly,
-- asks Fusion to serialize the Text+ tool to a .setting file. The serialized
-- setting often exposes the internal Gradient { ... } structure in plain text.
local function diag_read_file(path)
    local f = io.open(path, "rb")
    if not f then return nil end
    local s = f:read("*a")
    f:close()
    return s
end

local function diag_gradient_setting_excerpt(text)
    if type(text) ~= "string" or text == "" then return end
    local lines = {}
    for line in (text .. "\n"):gmatch("(.-)\n") do lines[#lines+1] = line end
    local hits = {}
    for i,line in ipairs(lines) do
        local low = line:lower()
        if low:find("shadinggradient", 1, true) or low:find("gradient {", 1, true) or
           low:find("colors =", 1, true) then
            hits[#hits+1] = i
        end
    end
    if #hits == 0 then
        diag_line("SETTING_EXCERPT no Gradient/ShadingGradient text found")
        return
    end
    local emitted = {}
    for _,hit in ipairs(hits) do
        local a = math.max(1, hit - 18)
        local b = math.min(#lines, hit + 45)
        for j=a,b do
            if not emitted[j] then
                diag_line(string.format("SETTING[%d] %s", j, lines[j]))
                emitted[j] = true
            end
        end
    end
end

local function diag_probe_userdata(label, obj)
    diag_line(label .. " type=" .. type(obj) .. " tostring=" .. diag_repr(obj))
    if obj == nil then return end

    local okmt, mt = pcall(function() return getmetatable(obj) end)
    diag_line(label .. " getmetatable ok=" .. tostring(okmt) .. " value=" .. diag_repr(mt))

    -- Probe likely read-only userdata members. Merely looking up a member is
    -- useful because some Fusion userdata exposes methods through __index.
    local member_names = {
        "GetAttrs", "GetValue", "GetKeyFrames", "GetKeys", "GetStops",
        "GetColors", "GetTable", "ToTable", "Colors", "Stops", "Keys"
    }
    for _,name in ipairs(member_names) do
        local ok, value = pcall(function() return obj[name] end)
        diag_line(label .. "." .. name .. " lookup_ok=" .. tostring(ok) ..
            " type=" .. (ok and type(value) or "error") .. " value=" .. (ok and diag_repr(value) or diag_repr(value)))
        if ok and type(value) == "function" and
           (name == "GetAttrs" or name == "GetValue" or name == "GetKeyFrames" or
            name == "GetKeys" or name == "GetStops" or name == "GetColors" or
            name == "GetTable" or name == "ToTable") then
            local cok, result = pcall(function() return value(obj) end)
            diag_line(label .. ":" .. name .. "() ok=" .. tostring(cok) ..
                " type=" .. (cok and type(result) or "error") .. " value=" .. diag_repr(result))
        end
    end
end

local function diagnostic_gradient_deep_probe(tool)
    diag_line("-- GRADIENT DEEP PROBE --")
    for i=1,8 do
        local iid = "ShadingGradient" .. i
        local g = safe_call(function() return tool:GetInput(iid) end)
        if g ~= nil then
            diag_probe_userdata("GRADIENT " .. iid, g)
            local inp = safe_call(function() return tool:FindInput(iid) end)
            if inp then
                local attrs = safe_call(function() return inp:GetAttrs() end)
                diag_line("GRADIENT_INPUT " .. iid .. " attrs=" .. diag_repr(attrs))
                local iv = safe_call(function() return inp:GetValue() end)
                diag_line("GRADIENT_INPUT " .. iid .. " GetValue type=" .. type(iv) .. " value=" .. diag_repr(iv))
            end
        end
    end

    diag_line("-- TOOL SETTINGS SERIALIZATION PROBE --")
    -- First try the documented/commonly available filename form.
    local ok_file, result_file = pcall(function()
        return tool:SaveSettings(DIAG_GRADIENT_SETTINGS_FILE)
    end)
    diag_line("tool:SaveSettings(filename) ok=" .. tostring(ok_file) .. " result=" .. diag_repr(result_file))

    -- Also obtain the in-memory settings table, then try bmd.writefile if the
    -- host exposes it. This gives us a second path without modifying the tool.
    local ok_table, settings = pcall(function() return tool:SaveSettings() end)
    diag_line("tool:SaveSettings() ok=" .. tostring(ok_table) .. " type=" .. (ok_table and type(settings) or "error") ..
        " value=" .. (ok_table and diag_repr(settings) or diag_repr(settings)))
    if ok_table and settings ~= nil and type(bmd) == "table" and type(bmd.writefile) == "function" then
        local wok, wres = pcall(function() return bmd.writefile(DIAG_GRADIENT_SETTINGS_FILE, settings) end)
        diag_line("bmd.writefile(settings) ok=" .. tostring(wok) .. " result=" .. diag_repr(wres))
    else
        diag_line("bmd.writefile(settings) unavailable")
    end

    local setting_text = diag_read_file(DIAG_GRADIENT_SETTINGS_FILE)
    if setting_text then
        diag_line("Gradient setting file: " .. DIAG_GRADIENT_SETTINGS_FILE)
        diag_line("Gradient setting bytes: " .. tostring(#setting_text))
        diag_gradient_setting_excerpt(setting_text)
    else
        diag_line("Gradient setting file could not be read: " .. DIAG_GRADIENT_SETTINGS_FILE)
    end
    diag_line("-- END GRADIENT DEEP PROBE --")
end

local function diagnostic_capture_dump(tool, clip_name)
    local ok, err = pcall(function()
        diag_line("")
        diag_line("================================================================")
        diag_line("Text+ Style Gallery shading diagnostic")
        diag_line("Version: " .. VERSION)
        diag_line("Time: " .. os.date("%Y-%m-%d %H:%M:%S"))
        diag_line("Clip: " .. tostring(clip_name or ""))
        diag_line("Diagnostic file: " .. DIAG_LOG_FILE)

        local tattrs = safe_call(function() return tool:GetAttrs() end) or {}
        diag_line("TOOL_ATTRS " .. diag_repr(tattrs))

        local input_list = safe_call(function() return tool:GetInputList() end) or {}
        local records = {}
        for key, inp in pairs(input_list) do
            local attrs = safe_call(function() return inp:GetAttrs() end) or {}
            local iid = tostring(attrs.INPS_ID or key)
            local name = tostring(attrs.INPS_Name or attrs.LINKS_Name or attrs.LINKS_Name or "")
            local raw = safe_call(function() return tool:GetInput(iid) end)
            local inp_value = safe_call(function() return inp:GetValue() end)
            local combined = (iid .. " " .. name .. " " .. diag_attr(attrs, "INPID_InputControl") .. " " .. diag_attr(attrs, "INPS_DataType")):lower()
            local candidate = false
            if iid:match("^Enabled%d+$") or iid:match("^Name%d+$") or iid:match("^ElementShape%d+$") or
               iid:match("^Red%d+$") or iid:match("^Green%d+$") or iid:match("^Blue%d+$") or iid:match("^Alpha%d+$") or
               iid:match("^Thickness%d+$") or iid:match("^Opacity%d+$") or iid:match("^Softness.*%d+$") or
               iid:match("^OutsideOnly%d+$") or iid:match("^PriorityBack%d+$") or iid:match("^OverrideColor%d+$") or
               iid:match("^Offset.*%d+$") or iid:match("^Position.*%d+$") or iid:match("^Rotation.*%d+$") or
               iid:match("^Pivot.*%d+$") or iid:match("^Shear.*%d+$") or iid:match("^Size.*%d+$") or
               iid:match("^Shading.*%d+$") or iid:match("^ImageShading.*%d+$") or iid:match("Clone$") then candidate = true end
            if combined:find("shad",1,true) or combined:find("gradient",1,true) or combined:find("border",1,true) or
               combined:find("fill",1,true) or combined:find("element",1,true) or combined:find("clone",1,true) or
               combined:find("shape",1,true) then candidate = true end
            records[#records+1] = {key=key, inp=inp, attrs=attrs, iid=iid, name=name, raw=raw, inp_value=inp_value, candidate=candidate}
        end
        table.sort(records, function(a,b) return a.iid < b.iid end)

        diag_line("INPUT_COUNT " .. tostring(#records))
        diag_line("-- ALL INPUTS (compact inventory) --")
        for _,r in ipairs(records) do
            local a=r.attrs
            diag_line(string.format("ALL iid=%s | name=%s | type=%s | control=%s | page=%s | raw_type=%s | input_value_type=%s | candidate=%s",
                r.iid, r.name, diag_attr(a,"INPS_DataType"), diag_attr(a,"INPID_InputControl"),
                diag_attr(a,"INP_DefaultPage"), type(r.raw), type(r.inp_value), tostring(r.candidate)))
        end

        diag_line("-- SHADING / GRADIENT / BORDER CANDIDATES (full detail) --")
        for _,r in ipairs(records) do
            if r.candidate then
                local converted, json_ok = diag_json_safe_value(r.raw)
                diag_line("INPUT " .. r.iid)
                diag_line("  key=" .. diag_repr(r.key))
                diag_line("  name=" .. diag_repr(r.name))
                diag_line("  attrs=" .. diag_repr(r.attrs))
                diag_line("  tool:GetInput type=" .. type(r.raw) .. " value=" .. diag_repr(r.raw))
                diag_line("  inp:GetValue type=" .. type(r.inp_value) .. " value=" .. diag_repr(r.inp_value))
                diag_line("  json_safe=" .. tostring(json_ok and converted ~= nil) .. " converted=" .. diag_repr(converted))
            end
        end

        diag_line("-- ENABLED ELEMENT CORE VALUES --")
        for i=1,8 do
            local enabled = safe_call(function() return tool:GetInput("Enabled"..i) end)
            if enabled ~= nil then
                local function gv(p) return safe_call(function() return tool:GetInput(p..i) end) end
                diag_line(string.format("ELEMENT %d Enabled=%s Name=%s Shape=%s Thickness=%s OutsideOnly=%s PriorityBack=%s OverrideColor=%s",
                    i, diag_repr(enabled), diag_repr(gv("Name")), diag_repr(gv("ElementShape")), diag_repr(gv("Thickness")),
                    diag_repr(gv("OutsideOnly")), diag_repr(gv("PriorityBack")), diag_repr(gv("OverrideColor"))))
            end
        end
        diagnostic_gradient_deep_probe(tool)
        diag_line("END DIAGNOSTIC BLOCK")
        diag_line("================================================================")
    end)
    if not ok then log_line("diagnostic dump failed: " .. tostring(err)) end
end

local function copy_table(value, seen)
    if type(value) ~= "table" then return value end
    seen = seen or {}
    if seen[value] then return seen[value] end
    local out = {}
    seen[value] = out
    for k, v in pairs(value) do out[copy_table(k, seen)] = copy_table(v, seen) end
    return out
end

local function clamp01(v)
    v = tonumber(v) or 0
    if v < 0 then return 0 end
    if v > 1 then return 1 end
    return v
end

local function rgb_hex(r, g, b)
    return string.format("#%02X%02X%02X", math.floor(clamp01(r)*255+0.5), math.floor(clamp01(g)*255+0.5), math.floor(clamp01(b)*255+0.5))
end

local function xml_escape(s)
    s = tostring(s or "")
    s = s:gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;")
    s = s:gsub('"', "&quot;"):gsub("'", "&apos;")
    return s
end

-- ---------------------------------------------------------------------------
-- Minimal JSON codec (Lua 5.1 compatible)
-- ---------------------------------------------------------------------------

local json = {}

local escape_char_map = {
    ['"'] = '\\"', ['\\'] = '\\\\', ['\b'] = '\\b', ['\f'] = '\\f',
    ['\n'] = '\\n', ['\r'] = '\\r', ['\t'] = '\\t'
}

local function json_escape_string(s)
    return '"' .. tostring(s):gsub('[%z\1-\31\\"]', function(c)
        return escape_char_map[c] or string.format('\\u%04x', c:byte())
    end) .. '"'
end

local function is_array(t)
    local max, count = 0, 0
    for k, _ in pairs(t) do
        if type(k) ~= "number" or k < 1 or k % 1 ~= 0 then return false, 0 end
        if k > max then max = k end
        count = count + 1
    end
    if max ~= count then return false, 0 end
    return true, max
end

local function encode_value(v, stack, indent, level)
    local tv = type(v)
    if v == nil then return "null" end
    if tv == "boolean" then return v and "true" or "false" end
    if tv == "number" then
        if v ~= v or v == math.huge or v == -math.huge then return "null" end
        return tostring(v)
    end
    if tv == "string" then return json_escape_string(v) end
    if tv ~= "table" then return "null" end
    if stack[v] then error("circular reference") end
    stack[v] = true
    local arr, n = is_array(v)
    local pieces = {}
    local pad = indent and string.rep(" ", level * indent) or ""
    local childpad = indent and string.rep(" ", (level + 1) * indent) or ""
    local sep = indent and ",\n" or ","
    if arr then
        for i = 1, n do
            local ev = encode_value(v[i], stack, indent, level + 1)
            if indent then ev = childpad .. ev end
            table.insert(pieces, ev)
        end
        stack[v] = nil
        if #pieces == 0 then return "[]" end
        return indent and ("[\n" .. table.concat(pieces, sep) .. "\n" .. pad .. "]") or ("[" .. table.concat(pieces, sep) .. "]")
    else
        local keys = {}
        for k, _ in pairs(v) do table.insert(keys, tostring(k)) end
        table.sort(keys)
        for _, ks in ipairs(keys) do
            local vv = v[ks]
            if vv == nil then
                -- Recover non-string original key if needed.
                for k, x in pairs(v) do if tostring(k) == ks then vv = x; break end end
            end
            local ev = json_escape_string(ks) .. ":" .. (indent and " " or "") .. encode_value(vv, stack, indent, level + 1)
            if indent then ev = childpad .. ev end
            table.insert(pieces, ev)
        end
        stack[v] = nil
        if #pieces == 0 then return "{}" end
        return indent and ("{\n" .. table.concat(pieces, sep) .. "\n" .. pad .. "}") or ("{" .. table.concat(pieces, sep) .. "}")
    end
end

function json.encode(v, indent)
    return encode_value(v, {}, indent, 0)
end

local function utf8_from_codepoint(cp)
    if cp <= 0x7F then return string.char(cp) end
    if cp <= 0x7FF then return string.char(0xC0 + math.floor(cp/64), 0x80 + (cp % 64)) end
    if cp <= 0xFFFF then
        return string.char(0xE0 + math.floor(cp/4096), 0x80 + (math.floor(cp/64) % 64), 0x80 + (cp % 64))
    end
    return string.char(0xF0 + math.floor(cp/262144), 0x80 + (math.floor(cp/4096) % 64), 0x80 + (math.floor(cp/64) % 64), 0x80 + (cp % 64))
end

function json.decode(str)
    local pos, len = 1, #str
    local parse_value
    local function skip_ws()
        while pos <= len and str:sub(pos,pos):match("%s") do pos = pos + 1 end
    end
    local function parse_string()
        pos = pos + 1
        local out = {}
        while pos <= len do
            local c = str:sub(pos,pos)
            if c == '"' then pos = pos + 1; return table.concat(out) end
            if c == '\\' then
                local e = str:sub(pos+1,pos+1)
                local map = { ['"']='"', ['\\']='\\', ['/']='/', ['b']='\b', ['f']='\f', ['n']='\n', ['r']='\r', ['t']='\t' }
                if e == 'u' then
                    local hex = str:sub(pos+2,pos+5)
                    local cp = tonumber(hex, 16)
                    if not cp then error("invalid unicode escape at " .. pos) end
                    pos = pos + 6
                    if cp >= 0xD800 and cp <= 0xDBFF and str:sub(pos,pos+1) == "\\u" then
                        local low = tonumber(str:sub(pos+2,pos+5), 16)
                        if low and low >= 0xDC00 and low <= 0xDFFF then
                            cp = 0x10000 + (cp - 0xD800) * 0x400 + (low - 0xDC00)
                            pos = pos + 6
                        end
                    end
                    table.insert(out, utf8_from_codepoint(cp))
                else
                    if not map[e] then error("invalid escape at " .. pos) end
                    table.insert(out, map[e]); pos = pos + 2
                end
            else
                table.insert(out, c); pos = pos + 1
            end
        end
        error("unterminated string")
    end
    local function parse_number()
        local start = pos
        while pos <= len and str:sub(pos,pos):match("[%d%+%-%eE%.]") do pos = pos + 1 end
        local n = tonumber(str:sub(start,pos-1))
        if n == nil then error("invalid number at " .. start) end
        return n
    end
    local function parse_array()
        pos = pos + 1; skip_ws()
        local out = {}
        if str:sub(pos,pos) == "]" then pos = pos + 1; return out end
        while true do
            table.insert(out, parse_value()); skip_ws()
            local c = str:sub(pos,pos)
            if c == "]" then pos = pos + 1; return out end
            if c ~= "," then error("expected ',' or ']' at " .. pos) end
            pos = pos + 1; skip_ws()
        end
    end
    local function parse_object()
        pos = pos + 1; skip_ws()
        local out = {}
        if str:sub(pos,pos) == "}" then pos = pos + 1; return out end
        while true do
            if str:sub(pos,pos) ~= '"' then error("expected string key at " .. pos) end
            local key = parse_string(); skip_ws()
            if str:sub(pos,pos) ~= ":" then error("expected ':' at " .. pos) end
            pos = pos + 1; skip_ws(); out[key] = parse_value(); skip_ws()
            local c = str:sub(pos,pos)
            if c == "}" then pos = pos + 1; return out end
            if c ~= "," then error("expected ',' or '}' at " .. pos) end
            pos = pos + 1; skip_ws()
        end
    end
    parse_value = function()
        skip_ws()
        local c = str:sub(pos,pos)
        if c == '"' then return parse_string() end
        if c == "{" then return parse_object() end
        if c == "[" then return parse_array() end
        if c == "-" or c:match("%d") then return parse_number() end
        if str:sub(pos,pos+3) == "true" then pos = pos + 4; return true end
        if str:sub(pos,pos+4) == "false" then pos = pos + 5; return false end
        if str:sub(pos,pos+3) == "null" then pos = pos + 4; return nil end
        error("unexpected token at " .. pos)
    end
    local result = parse_value(); skip_ws()
    if pos <= len then error("trailing data at " .. pos) end
    return result
end

local function read_json(path)
    local f = io.open(path, "rb")
    if not f then return nil end
    local text = f:read("*a"); f:close()
    local ok, data = pcall(json.decode, text)
    if not ok then log_line("JSON read failed: " .. tostring(data)); return nil end
    return data
end

local function write_json(path, data)
    local f, err = io.open(path, "wb")
    if not f then return false, err end
    local ok, text = pcall(json.encode, data, 2)
    if not ok then f:close(); return false, text end
    f:write(text); f:close(); return true
end

-- ---------------------------------------------------------------------------
-- Resolve / Fusion access
-- ---------------------------------------------------------------------------

local function get_resolve()
    if resolve then return resolve end
    if bmd and bmd.scriptapp then return safe_call(function() return bmd.scriptapp("Resolve") end) end
    return nil
end

local function get_fusion()
    if fusion then return fusion end
    if bmd and bmd.scriptapp then return safe_call(function() return bmd.scriptapp("Fusion") end) end
    return nil
end

local function get_current_timeline()
    local r = get_resolve(); if not r then return nil end
    local pm = safe_call(function() return r:GetProjectManager() end); if not pm then return nil end
    local project = safe_call(function() return pm:GetCurrentProject() end); if not project then return nil end
    return safe_call(function() return project:GetCurrentTimeline() end)
end

local function get_comp_list(item)
    local out = {}
    local count = safe_call(function() return item:GetFusionCompCount() end) or 0
    for i = 1, tonumber(count) or 0 do
        local comp = safe_call(function() return item:GetFusionCompByIndex(i) end)
        if comp then table.insert(out, comp) end
    end
    return out
end

local function find_text_tools(comp)
    local out = {}
    local tools = safe_call(function() return comp:GetToolList(false, "TextPlus") end)
    if type(tools) == "table" then
        for _, tool in pairs(tools) do table.insert(out, tool) end
    end
    if #out == 0 then
        tools = safe_call(function() return comp:GetToolList(false) end)
        if type(tools) == "table" then
            for _, tool in pairs(tools) do
                local attrs = safe_call(function() return tool:GetAttrs() end) or {}
                if attrs.TOOLS_RegID == "TextPlus" or attrs.TOOLS_Name == "Text+" then table.insert(out, tool) end
            end
        end
    end
    return out
end

-- ---------------------------------------------------------------------------
-- Style capture / application
-- ---------------------------------------------------------------------------

local EXCLUDED_IDS = {
    -- Text content / visibility / animation controls must stay with the target clip.
    StyledText=true, TextText=true,
    Start=true, End=true, Scroll=true, ScrollPosition=true,

    -- Timeline / frame-format / render plumbing.
    GlobalIn=true, GlobalOut=true,
    Width=true, Height=true, PixelAspect=true, UseFrameFormatSettings=true, Depth=true,
    HideInputs=true, ProcessMode=true, MotionBlur=true, Quality=true,
    ShutterAngle=true, CenterBias=true, SampleSpread=true,

    -- Mask / scripting / bookkeeping.
    EffectMask=true, ApplyMaskInverted=true, MultiplyByMask=true, FitMask=true,
    MaskChannel=true, MaskLow=true, MaskHigh=true, MaskClipBlack=true, MaskClipWhite=true,
    Comments=true, FrameRenderScript=true, StartRenderScripts=true, StartRenderScript=true,
    EndRenderScripts=true, EndRenderScript=true,
}

-- IDs that move/reflow the destination text are intentionally not part of an
-- appearance style.  The first generic Lua build copied almost every simple
-- Text+ input; that also copied layout/transform values and could make the text
-- jump off-screen late in the Apply loop.
local SPATIAL_IDS = {
    Center=true, LayoutType=true, LayoutRotation=true, LayoutAngle=true,
    LayoutWidth=true, LayoutHeight=true, LayoutSize=true,
    Position=true, PositionX=true, PositionY=true, PositionZ=true,
    Offset=true, OffsetX=true, OffsetY=true, OffsetZ=true,
    Rotation=true, AngleX=true, AngleY=true, AngleZ=true,
    Pivot=true, PivotX=true, PivotY=true, PivotZ=true,
    Shear=true, ShearX=true, ShearY=true,
    Transform=true, TransformSize=true, TransformRotation=true,
}

local function is_shading_input_id(iid)
    -- Text+ exposes many Shading Element controls beyond the obvious color /
    -- thickness fields.  Crucially, Position1/Rotation1/Pivot1/Size1 and the
    -- *Clone fields also belong to the Shading stack.  Replaying those through
    -- the generic pass can make the rendered text walk off-screen or fade while
    -- Apply is still running.  Keep every per-element shading control out of the
    -- generic pass and let apply_shading_elements() own the stack.
    local patterns = {
        "^Enabled%d+$", "^Name%d+$", "^ElementShape%d+$",
        "^Red%d+$", "^Green%d+$", "^Blue%d+$", "^Alpha%d+$",
        "^Red%d+Clone$", "^Green%d+Clone$", "^Blue%d+Clone$", "^Alpha%d+Clone$",
        "^Thickness%d+$", "^Opacity%d+$",
        "^Softness%d+$", "^SoftnessX%d+$", "^SoftnessY%d+$",
        "^SoftnessGlow%d+$", "^SoftnessBlend%d+$", "^SoftnessOnFillColorToo%d+$",
        "^OutsideOnly%d+$", "^PriorityBack%d+$", "^OverrideColor%d+$",
        "^Offset%d+$", "^OffsetZ%d+$",
        "^Position%d+$", "^Rotation%d+$", "^AngleX%d+$", "^AngleY%d+$", "^AngleZ%d+$",
        "^Pivot%d+$", "^PivotZ%d+$",
        "^Shear%d+$", "^ShearX%d+$", "^ShearY%d+$",
        "^Size%d+$", "^SizeX%d+$", "^SizeY%d+$",
        "^Type%d+$", "^ColorBrush%d+$", "^ColorFile%d+$", "^ImageSource%d+$",
        "^Level%d+$", "^LineStyle%d+$", "^JoinStyle%d+$", "^MiterLimit%d+$",
        "^Round%d+$", "^ExtendHorizontal%d+$", "^ExtendVertical%d+$",
        "^CleanIntersections%d+$", "^AdaptThicknessToPerspective%d+$", "^Overlap%d+$",
        "^Shading.*%d+$", "^ImageShading.*%d+$"
    }
    for _, pat in ipairs(patterns) do
        if iid:match(pat) then return true end
    end
    return false
end

local SHADING_LEGACY_ALIAS_IDS = {
    Outline=true, DropShadow=true,
    ShdwDistance=true, ShdwSoftness=true, ShdwAngle=true, ShdwOpacity=true,
}

-- Forward declaration is required in Lua: is_safe_generic_apply_id() is
-- defined before the implementation below and must reference this local, not
-- an accidental global named is_style_input_id.
local is_style_input_id

-- v1.3.3: Anchor (H/V Anchor and their anchor-mode buttons) and Justify
-- controls.  They are captured as before but only applied when the
-- "Apply alignment (Anchor / Justify)" option is on.
local ALIGNMENT_IDS = {
    HorizontalLeftCenterRight=true, VerticalTopCenterBottom=true,
    HorizontalJustificationLeft=true, HorizontalJustificationCenter=true, HorizontalJustificationRight=true,
    VerticalJustificationTop=true, VerticalJustificationCenter=true, VerticalJustificationBottom=true,
    HorizontalJustification=true, HorizontalJustificationNew=true, HorizontallyJustified=true,
    VerticalJustification=true, VerticalJustificationNew=true, VerticallyJustified=true,
    CenterOnBaseOfFirstLine=true,
}

local function is_safe_generic_apply_id(iid)
    -- Capture may remain broad for diagnostics / future compatibility, but Apply
    -- is deliberately conservative.  Only typography controls that cannot move
    -- the text off-screen or blank the Shading stack are replayed generically.
    if not is_style_input_id(iid) then return false end
    if iid == "Font" or iid == "Style" or iid == "Size" then return true end
    if iid == "CharacterSpacing" or iid == "CharacterSpacingClone" then return true end
    if iid == "LineSpacing" or iid == "LineSpacingClone" then return true end
    if iid == "Strikeout" or iid == "Underline" then return true end
    if iid == "Direction" or iid == "LineDirection" then return true end
    if iid == "HorizontalJustification" or iid == "HorizontalJustificationNew" or
       iid == "HorizontalJustificationLeft" or iid == "HorizontalJustificationCenter" or
       iid == "HorizontalJustificationRight" or iid == "HorizontalLeftCenterRight" or
       iid == "HorizontallyJustified" then return true end
    if iid == "VerticalJustification" or iid == "VerticalJustificationNew" or
       iid == "VerticalJustificationTop" or iid == "VerticalJustificationCenter" or
       iid == "VerticalJustificationBottom" or iid == "VerticalTopCenterBottom" or
       iid == "VerticallyJustified" or iid == "CenterOnBaseOfFirstLine" then return true end
    if iid == "TabSpacing" or iid == "Tab" or iid:match("^Tab%d+Position$") or iid:match("^Tab%d+Alignment$") then return true end
    return false
end

is_style_input_id = function(iid)
    iid = tostring(iid or "")
    if iid == "" or EXCLUDED_IDS[iid] or SPATIAL_IDS[iid] then return false end
    if is_shading_input_id(iid) then return false end
    if iid:sub(1,6) == "Gamut." then return false end
    if iid:match("Nest$") or iid:match("Spacer$") or iid:match("Separator$") then return false end
    if iid:match("^Properties%d+$") or iid == "Select" or iid == "SelectElement" or iid == "SortShadingElements" then return false end

    -- Broad safety net for layout / transform / animation plumbing.  Keep
    -- typography names such as HorizontalJustification, VerticalJustification,
    -- CharacterSpacing and LineSpacing, but reject coordinates and tool motion.
    local low = iid:lower()
    if low == "center" or low:match("^center[xyz]$") then return false end
    if low:match("^layout.*(center|position|width|height|rotation|angle|size)") then return false end
    if low:match("^transform") then return false end
    if low:match("^pivot") or low:match("^shear") then return false end
    if low:match("^angle[xyz]$") or low:match("^rotation[xyz]$") then return false end
    return true
end

local function json_safe_value(v, depth)
    depth = depth or 0
    if depth > 6 then return nil, false end
    local tv = type(v)
    if tv == "nil" then return nil, true end
    if tv == "number" or tv == "string" or tv == "boolean" then return v, true end
    if tv ~= "table" then
        local n = tonumber(v)
        if n then return n, true end
        return nil, false
    end
    local out = {}
    for k, value in pairs(v) do
        local converted, ok = json_safe_value(value, depth + 1)
        if not ok then return nil, false end
        out[k] = converted
    end
    return out, true
end

local function scalar(v)
    local c, ok = json_safe_value(v)
    if ok and (type(c)=="number" or type(c)=="string" or type(c)=="boolean") then return c end
    return nil
end

local function capture_all_style_inputs(tool)
    local params, complex, excluded, total = {}, {}, {}, 0
    local input_list = safe_call(function() return tool:GetInputList() end) or {}
    for key, inp in pairs(input_list) do
        total = total + 1
        local attrs = safe_call(function() return inp:GetAttrs() end) or {}
        local iid = tostring(attrs.INPS_ID or key)
        if not is_style_input_id(iid) then
            table.insert(excluded, iid)
        else
            local raw = safe_call(function() return tool:GetInput(iid) end)
            local converted, ok = json_safe_value(raw)
            if ok and converted ~= nil then params[iid] = converted
            elseif raw ~= nil then table.insert(complex, iid) end
        end
    end
    log_line(string.format("capture: generic inputs total=%d saved=%d excluded=%d complex_skipped=%d", total,
        (function() local n=0 for _ in pairs(params) do n=n+1 end return n end)(), #excluded, #complex))
    if #complex > 0 then
        local s = {} for i=1, math.min(40,#complex) do s[#s+1]=complex[i] end
        log_line("capture: complex values skipped: " .. table.concat(s, ", "))
    end
    return params
end

local STANDARD_SHADING_PREFIXES = {
    Enabled=true, Name=true, ElementShape=true,
    Red=true, Green=true, Blue=true, Alpha=true,
    Thickness=true, Opacity=true,
    Softness=true, SoftnessX=true, SoftnessY=true, SoftnessGlow=true,
    OutsideOnly=true, PriorityBack=true, OverrideColor=true,
    Offset=true,
}

local function shading_element_index_from_id(iid)
    iid = tostring(iid or "")
    local n = iid:match("(%d+)Clone$") or iid:match("(%d+)$")
    n = tonumber(n)
    if n and n >= 1 and n <= 8 then return n end
    return nil
end

local function is_standard_shading_id(iid, index)
    iid = tostring(iid or "")
    local suffix = tostring(index)
    if iid:sub(-#suffix) ~= suffix then return false end
    local prefix = iid:sub(1, #iid - #suffix)
    return STANDARD_SHADING_PREFIXES[prefix] == true
end


-- v1.1.0-test4 ---------------------------------------------------------------
-- Gradient values are Fusion userdata and cannot be written to JSON directly.
-- SaveSettings() can serialize them in .setting syntax, so capture only the
-- color-stop data into a portable JSON-safe table. Apply reconstructs a Fusion
-- Gradient object. The normal numbered ShadingMapping* / Border controls remain
-- in extra_inputs and are replayed with the element.
local function extract_balanced_block(text, start_pos)
    if type(text) ~= "string" or not start_pos then return nil end
    local brace = text:find("{", start_pos, true)
    if not brace then return nil end
    local depth, in_string, esc = 0, false, false
    for p=brace,#text do
        local c=text:sub(p,p)
        if in_string then
            if esc then esc=false elseif c=="\\" then esc=true elseif c=='"' then in_string=false end
        else
            if c=='"' then in_string=true
            elseif c=='{' then depth=depth+1
            elseif c=='}' then
                depth=depth-1
                if depth==0 then return text:sub(brace,p) end
            end
        end
    end
    return nil
end

local function find_key_recursive(t, wanted, seen, depth)
    if type(t) ~= "table" then return nil end
    seen = seen or {}
    depth = depth or 0
    if seen[t] or depth > 12 then return nil end
    seen[t] = true
    local direct = rawget(t, wanted)
    if direct ~= nil then return direct end
    for _, v in pairs(t) do
        if type(v) == "table" then
            local hit = find_key_recursive(v, wanted, seen, depth + 1)
            if hit ~= nil then return hit end
        end
    end
    return nil
end

local function gradient_colors_from_settings_value(node)
    if type(node) ~= "table" then return nil end
    -- SaveSettings() normally stores ShadingGradientN = Input { Value = Gradient { Colors = ... } }.
    local g = node.Value or node.value or node
    if type(g) ~= "table" then return nil end
    local colors = g.Colors or g.colors
    if type(colors) ~= "table" then return nil end

    local stops = {}
    for pos, rgba in pairs(colors) do
        if type(rgba) == "table" then
            local p = tonumber(pos)
            if p == nil then p = #stops end
            local r = tonumber(rgba[1] or rgba["1"])
            local gg = tonumber(rgba[2] or rgba["2"])
            local b = tonumber(rgba[3] or rgba["3"])
            local a = tonumber(rgba[4] or rgba["4"])
            if r and gg and b then
                stops[#stops+1] = {position=p, r=r, g=gg, b=b, a=a or 1}
            end
        end
    end
    if #stops < 2 then return nil end
    table.sort(stops, function(a,b) return (a.position or 0) < (b.position or 0) end)
    local maxp = tonumber(stops[#stops].position) or 1
    if maxp > 1 then
        for _, st in ipairs(stops) do st.position = (tonumber(st.position) or 0) / maxp end
    end
    return {colors=stops}
end

local function capture_gradient_table(tool, index, saved_settings)
    -- test6: do NOT serialize SaveSettings() to text.  The diagnostic build proved
    -- that SaveSettings() already contains ShadingGradientN -> Value -> Colors as
    -- ordinary Lua tables.  Read that structure directly, which also avoids any
    -- current-working-directory / temporary-file dependency.
    local settings = saved_settings
    if type(settings) ~= "table" then
        settings = safe_call(function() return tool:SaveSettings() end)
    end
    if type(settings) ~= "table" then
        log_line("capture: SaveSettings() unavailable for Gradient element "..tostring(index))
        return nil
    end
    local iid = "ShadingGradient" .. tostring(index)
    local node = find_key_recursive(settings, iid)
    local g = gradient_colors_from_settings_value(node)
    if g then
        log_line("capture: Gradient element "..tostring(index).." captured directly from SaveSettings(), stops="..tostring(#g.colors))
    else
        log_line("capture: Gradient element "..tostring(index).." not found/decoded in SaveSettings()")
    end
    return g
end

local function gradient_setting_text(i, gdata)
    if type(gdata)~="table" or type(gdata.colors)~="table" or #gdata.colors<2 then return nil end
    local rows={}
    for _,st in ipairs(gdata.colors) do
        local p=tonumber(st.position) or 0
        local r=tonumber(st.r) or 0
        local g=tonumber(st.g) or 0
        local b=tonumber(st.b) or 0
        local a=tonumber(st.a) or 1
        rows[#rows+1]=string.format("[%0.12g] = { %0.12g, %0.12g, %0.12g, %0.12g }",p,r,g,b,a)
    end
    return string.format([[{
Tools = ordered() {
TPSGGradientCarrier = TextPlus {
Inputs = {
Type%d = Input { Value = 2 },
ShadingGradient%d = Input {
Value = Gradient {
Colors = { %s }
}
}
}
}
}
}]], i, i, table.concat(rows, ",\n"))
end

local function find_inputs_table(t, seen, depth)
    if type(t)~="table" then return nil end
    seen=seen or {}; depth=depth or 0
    if seen[t] or depth>12 then return nil end
    seen[t]=true
    local inp=rawget(t,"Inputs")
    if type(inp)=="table" then return inp end
    for _,v in pairs(t) do
        if type(v)=="table" then
            local hit=find_inputs_table(v,seen,depth+1)
            if hit then return hit end
        end
    end
    return nil
end

local function parse_native_gradient_input(i, gdata)
    if not (bmd and type(bmd.readfile)=="function") then return nil end
    local text=gradient_setting_text(i,gdata)
    if not text then return nil end
    local tmp=path_join(USER_DATA_DIR,"_tpsg_native_gradient_"..tostring(i)..".setting")
    local f=io.open(tmp,"wb")
    if not f then return nil end
    f:write(text); f:close()
    local ok,t=pcall(function() return bmd.readfile(tmp) end)
    os.remove(tmp)
    if not ok or type(t)~="table" then return nil end
    local inputs=find_inputs_table(t)
    if type(inputs)~="table" then return nil end
    return inputs["ShadingGradient"..tostring(i)]
end

local function apply_gradient_to_element(tool, e, i)
    if type(e.gradient)~="table" then return false end

    -- test8: TypeN is the Solid/Image/Gradient selector.  Earlier builds captured
    -- TypeN only as a generic Text+ value and therefore never replayed it through
    -- the Shading Element path.  Set it explicitly before loading the ramp.
    pcall(function() tool:SetInput("Type"..i, 2) end)

    -- Do not manufacture Gradient userdata with SetInput.  Instead take a fresh
    -- SaveSettings() snapshot of the destination Text+, replace only its native
    -- ShadingGradientN Input node, and let Fusion's own LoadSettings() parser
    -- restore the complete settings table.  Every other destination value in the
    -- snapshot is unchanged, including StyledText and protected layout values.
    local native_node=parse_native_gradient_input(i,e.gradient)
    if native_node then
        local dest=safe_call(function() return tool:SaveSettings() end)
        local inputs=find_inputs_table(dest)
        if type(inputs)=="table" then
            inputs["ShadingGradient"..tostring(i)] = native_node
            local ok,res=pcall(function() return tool:LoadSettings(dest) end)
            if ok and res~=false then
                log_line("apply: Gradient element "..tostring(i).." applied via native SaveSettings/LoadSettings round-trip")
                return true
            end
            log_line("apply: native LoadSettings rejected Gradient element "..tostring(i).." result="..tostring(res))
        else
            log_line("apply: destination Inputs table not found for Gradient element "..tostring(i))
        end
    else
        log_line("apply: native Gradient Input node could not be parsed for element "..tostring(i))
    end
    return false
end


local function append_gradient_thumbnail_diagnostic(tool, element_index, gradient_data)
    local f = io.open(GRADIENT_THUMB_DIAG_LOG, "a")
    if not f then return end
    local function gv(prefix)
        local ok, v = pcall(function() return tool:GetInput(prefix .. tostring(element_index)) end)
        if ok then return v end
        return nil
    end
    f:write("\n=== Gradient Thumbnail Diagnostic ===\n")
    f:write("Version: " .. tostring(VERSION) .. "\n")
    f:write("Element: " .. tostring(element_index) .. "\n")
    local keys = {
        "Type", "ElementShape", "Level", "ShadingMapping", "ShadingMappingLevel",
        "ShadingMappingAngle", "ShadingMappingSize", "ShadingMappingAspect",
        "ShadingMappingOffsetX", "ShadingMappingOffsetY", "OffsetX", "OffsetY",
        "Thickness", "Opacity", "Softness", "OutsideOnly", "PriorityBack"
    }
    for _, k in ipairs(keys) do
        local v = gv(k)
        f:write(k .. tostring(element_index) .. " = " .. tostring(v) .. "\n")
    end
    if gradient_data and type(gradient_data.colors) == "table" then
        f:write("Gradient stops:\n")
        for i, c in ipairs(gradient_data.colors) do
            f:write(string.format("  %d: pos=%s rgba=(%s,%s,%s,%s)\n", i,
                tostring(c.position), tostring(c.r), tostring(c.g), tostring(c.b), tostring(c.a)))
        end
    else
        f:write("Gradient stops: <none>\n")
    end
    f:close()
end

local function capture_shading_elements(tool)
    local elements = {}
    local by_index = {}
    -- One SaveSettings snapshot per Text+ tool.  Gradient userdata itself is not
    -- JSON-safe, but its serialized settings representation contains Colors.
    local saved_settings = safe_call(function() return tool:SaveSettings() end)

    -- First capture the stable/core fields used by v1.0.x.  These remain the
    -- authoritative fields for ordinary fill, outline and shadow rendering.
    for i = 1, 8 do
        local enabled = safe_call(function() return tool:GetInput("Enabled" .. i) end)
        if enabled and tonumber(enabled) ~= 0 then
            local function gi(prefix) return safe_call(function() return tool:GetInput(prefix .. i) end) end
            local e = {
                index=i, name=gi("Name") or "", shape=scalar(gi("ElementShape")),
                red=scalar(gi("Red")), green=scalar(gi("Green")), blue=scalar(gi("Blue")), alpha=scalar(gi("Alpha")),
                thickness=scalar(gi("Thickness")), opacity=scalar(gi("Opacity")), softness=scalar(gi("Softness")),
                softness_x=scalar(gi("SoftnessX")), softness_y=scalar(gi("SoftnessY")), softness_glow=scalar(gi("SoftnessGlow")),
                outside_only=scalar(gi("OutsideOnly")), priority_back=scalar(gi("PriorityBack")), override_color=scalar(gi("OverrideColor")),
                extra_inputs={},
            }
            local offset = gi("Offset")
            if type(offset) == "table" then
                e.offset_x = tonumber(offset[1] or offset["1"] or 0) or 0
                e.offset_y = tonumber(offset[2] or offset["2"] or 0) or 0
            else e.offset_x, e.offset_y = 0, 0 end
            local shading_type = scalar(gi("Type"))
            if tonumber(shading_type) == 2 then
                e.gradient = capture_gradient_table(tool, i, saved_settings)
                append_gradient_thumbnail_diagnostic(tool, i, e.gradient)
            end
            table.insert(elements, e)
            by_index[i] = e
        end
    end

    -- v1.1.0-test1: capture every additional JSON-safe per-element Shading
    -- input.  Resolve exposes Gradient Fill / Border Fill / Border Outline and
    -- related element-local controls through the same numbered input namespace.
    -- Keeping them in a separate map lets old libraries remain compatible while
    -- new libraries can round-trip richer Shading Elements.
    local input_list = safe_call(function() return tool:GetInputList() end) or {}
    local extra_saved, extra_skipped = 0, {}
    for key, inp in pairs(input_list) do
        local attrs = safe_call(function() return inp:GetAttrs() end) or {}
        local iid = tostring(attrs.INPS_ID or key)
        local idx = shading_element_index_from_id(iid)
        local e = idx and by_index[idx] or nil
        if e and is_shading_input_id(iid) and not is_standard_shading_id(iid, idx) and iid ~= ("Enabled"..idx) then
            local raw = safe_call(function() return tool:GetInput(iid) end)
            local converted, ok = json_safe_value(raw)
            if ok and converted ~= nil then
                e.extra_inputs[iid] = converted
                extra_saved = extra_saved + 1
            elseif raw ~= nil then
                extra_skipped[#extra_skipped+1] = iid
            end
        end
    end

    -- Avoid cluttering JSON with empty maps.
    for _, e in ipairs(elements) do
        local has_extra = false
        for _ in pairs(e.extra_inputs or {}) do has_extra = true; break end
        if not has_extra then e.extra_inputs = nil end
    end

    log_line(string.format("capture: shading elements=%d extended inputs saved=%d skipped=%d", #elements, extra_saved, #extra_skipped))
    if #extra_skipped > 0 then
        local s = {} for i=1, math.min(40,#extra_skipped) do s[#s+1]=extra_skipped[i] end
        log_line("capture: extended shading complex values skipped: " .. table.concat(s, ", "))
    end
    return elements
end

local function capture_style_from_playhead()
    local timeline = get_current_timeline(); if not timeline then error("no current timeline") end
    local item = safe_call(function() return timeline:GetCurrentVideoItem() end)
    if not item then error("no video clip at playhead") end
    local tool = nil
    for _, comp in ipairs(get_comp_list(item)) do
        local tools = find_text_tools(comp)
        if #tools > 0 then tool = tools[1]; break end
    end
    if not tool then error("no Text+ tool found at playhead") end
    local name = safe_call(function() return item:GetName() end) or ""
    local params = capture_all_style_inputs(tool)
    local elements = capture_shading_elements(tool)
    if #elements > 0 then params.ShadingElements = elements end
    if params.Outline == nil and (params.Thickness1 ~= nil or params.Red2 ~= nil or params.Green2 ~= nil or params.Blue2 ~= nil) then params.Outline = 1 end
    if params.DropShadow == nil and (params.ShdwDistance ~= nil or params.ShdwSoftness ~= nil or params.ShdwAngle ~= nil or params.ShdwOpacity ~= nil) then params.DropShadow = 1 end
    return params, name
end

local function set_input_safe(tool, iid, value)
    if iid == "StyledText" or iid == "ShadingElements" then return false end
    local ok, result = pcall(function() return tool:SetInput(iid, value) end)
    if not ok then return false end
    return result ~= false
end

local function bootstrap_shading_elements(tool, elements)
    if type(elements) ~= "table" then return false end
    local changed = false

    -- Resolve may not create the detailed inputs for an unused Shading Element
    -- until EnabledN has been switched on once.  This bootstrap must happen
    -- while the comp is NOT locked; otherwise the element may not instantiate
    -- until Unlock(), which would reintroduce the old two-click shadow issue.
    for _, e in ipairs(elements) do
        local i = tonumber(e.index)
        if i and i >= 1 and i <= 8 then
            local shape_before = safe_call(function() return tool:GetInput("ElementShape"..i) end)
            if shape_before == nil then
                log_line("apply: bootstrapping missing Shading Element " .. tostring(i))
                if set_input_safe(tool, "Enabled"..i, 1) then changed = true end
                -- Touch the newly-created control immediately while unlocked.
                safe_call(function() return tool:GetInput("ElementShape"..i) end)
            end
        end
    end

    return changed
end

local function apply_shading_elements(tool, elements, params)
    if type(elements) ~= "table" then return false end
    local changed = false
    local captured = {}

    for _, e in ipairs(elements) do
        local i = tonumber(e.index)
        if i and i >= 1 and i <= 8 then captured[i] = true end
    end

    -- Safety fallback: normally apply_params_to_item() bootstraps while the comp
    -- is unlocked before entering the batched write section.  Keep this call so
    -- direct/future uses of this function retain the one-click behavior.
    if bootstrap_shading_elements(tool, elements) then changed = true end

    -- Disable elements that are not part of the captured style.
    for i = 1, 8 do
        if not captured[i] then
            if set_input_safe(tool, "Enabled"..i, 0) then changed = true end
        end
    end

    -- Configure every captured element while it is instantiated/enabled.
    for _, e in ipairs(elements) do
        local i = tonumber(e.index)
        if i and i >= 1 and i <= 8 then
            if set_input_safe(tool, "Enabled"..i, 1) then changed = true end

            -- test13: always restore the Shading paint mode before replaying
            -- the remaining element controls.  This is especially important
            -- when a destination Text+ was previously switched to Gradient
            -- (TypeN=2) and an older saved solid style only has TypeN=0 in the
            -- legacy top-level parameter map rather than e.extra_inputs.
            -- Priority: explicit captured Gradient -> element-local TypeN ->
            -- legacy/top-level TypeN.  This keeps old libraries compatible and
            -- allows Gradient -> Solid/Image transitions without recapturing.
            local desired_type = nil
            if type(e.gradient)=="table" then
                desired_type = 2
            elseif type(e.extra_inputs)=="table" and e.extra_inputs["Type"..i]~=nil then
                desired_type = e.extra_inputs["Type"..i]
            elseif type(params)=="table" and params["Type"..i]~=nil then
                desired_type = params["Type"..i]
            end
            if desired_type ~= nil then
                if set_input_safe(tool, "Type"..i, desired_type) then changed = true end
                log_line("apply: shading element "..tostring(i).." Type="..tostring(desired_type))
            end

            -- Structural/core values first.  ElementShape is especially
            -- important because it determines whether this element behaves as
            -- Text Fill, Text Outline, Border Fill, Border Outline, etc.
            local ordered = {
                {"Name","name"}, {"ElementShape","shape"},
                {"OutsideOnly","outside_only"}, {"PriorityBack","priority_back"},
                {"OverrideColor","override_color"},
                {"Red","red"}, {"Green","green"}, {"Blue","blue"}, {"Alpha","alpha"},
                {"Thickness","thickness"}, {"Opacity","opacity"},
                {"Softness","softness"}, {"SoftnessX","softness_x"},
                {"SoftnessY","softness_y"}, {"SoftnessGlow","softness_glow"},
            }

            for _, pair in ipairs(ordered) do
                local prefix, key = pair[1], pair[2]
                if e[key] ~= nil and set_input_safe(tool, prefix..i, e[key]) then
                    changed = true
                end
            end

            -- v1.1.0-test1: replay additional numbered Shading controls captured
            -- from Resolve.  This is the extension intended to round-trip
            -- Gradient Fill, Border Fill, Border Outline and their local options.
            -- Writes occur while the Fusion comp is locked by apply_params_to_item,
            -- avoiding expensive/intermediate visual reevaluation.
            if type(e.extra_inputs) == "table" then
                local keys = {}
                for iid, _ in pairs(e.extra_inputs) do keys[#keys+1] = tostring(iid) end
                table.sort(keys)
                local applied, rejected = 0, 0
                for _, iid in ipairs(keys) do
                    -- Never let extended data disable the element or overwrite
                    -- the text itself.  Core fields already have deterministic
                    -- ordering above; duplicates are harmless but unnecessary.
                    if iid ~= ("Enabled"..i) and iid ~= "StyledText" and not is_standard_shading_id(iid, i) then
                        if set_input_safe(tool, iid, e.extra_inputs[iid]) then
                            changed = true
                            applied = applied + 1
                        else
                            rejected = rejected + 1
                            log_line("apply: extended shading SetInput rejected " .. tostring(iid))
                        end
                    end
                end
                log_line(string.format("apply: shading element %d extended applied=%d rejected=%d", i, applied, rejected))
            end

            -- Gradient must be written after ColorBrush / mapping controls so
            -- Resolve does not replace it with a default ramp.
            if apply_gradient_to_element(tool, e, i) then changed = true end

            if e.offset_x ~= nil or e.offset_y ~= nil then
                local pt = {
                    tonumber(e.offset_x) or 0,
                    tonumber(e.offset_y) or 0,
                    0
                }
                if set_input_safe(tool, "Offset"..i, pt) then changed = true end
            end
        end
    end

    return changed
end

local function apply_params_to_item(item, params)
    local changed, found = false, false

    for _, comp in ipairs(get_comp_list(item)) do
        local tool_states = {}

        -- Read all values that must be preserved BEFORE locking the comp.
        -- Bootstrap missing Shading Elements here too, because Resolve may need
        -- an unlocked comp to instantiate their detailed controls immediately.
        for _, tool in ipairs(find_text_tools(comp)) do
            found = true

            local state = {
                tool = tool,
                original_text = safe_call(function() return tool:GetInput("StyledText") end),
                preserved = {},
            }

            local preserve_ids = {"Center", "LayoutType", "LayoutRotation", "LayoutWidth", "LayoutHeight"}
            state.preserve_ids = preserve_ids
            for _, pid in ipairs(preserve_ids) do
                state.preserved[pid] = safe_call(function() return tool:GetInput(pid) end)
            end

            if params.ShadingElements then
                if bootstrap_shading_elements(tool, params.ShadingElements) then changed = true end
            end

            table.insert(tool_states, state)
        end

        if #tool_states > 0 then
            -- Test1 optimization: freeze Fusion evaluation while the many SetInput
            -- calls for this comp are performed.  This does not change which values
            -- are written or their ordering; it only aims to avoid repeated renders /
            -- reevaluations between writes.  Unlock is guaranteed even on an error.
            local locked = false
            local lock_ok, lock_err = pcall(function() comp:Lock() end)
            if lock_ok then
                locked = true
            else
                log_line("apply: comp Lock() unavailable/failed; continuing unlocked: " .. tostring(lock_err))
            end

            local apply_ok, apply_err = pcall(function()
                for _, state in ipairs(tool_states) do
                    local tool = state.tool

                    -- Apply the same conservative typography subset as v1.0.2.
                    local generic_applied, generic_skipped = 0, 0
                    for iid, value in pairs(params) do
                        if iid ~= "ShadingElements" then
                            local safe_ok, safe_result = pcall(is_safe_generic_apply_id, iid)
                            if not safe_ok then
                                log_line("apply: safety predicate ERROR for " .. tostring(iid) .. ": " .. tostring(safe_result))
                                generic_skipped = generic_skipped + 1
                            elseif safe_result and not (params.ShadingElements and SHADING_LEGACY_ALIAS_IDS[iid])
                                   and (APPLY_ALIGNMENT or not ALIGNMENT_IDS[iid]) then
                                if set_input_safe(tool, iid, value) then
                                    changed = true
                                    generic_applied = generic_applied + 1
                                else
                                    log_line("apply: SetInput rejected " .. tostring(iid))
                                end
                            else
                                generic_skipped = generic_skipped + 1
                            end
                        end
                    end
                    log_line(string.format("apply: generic safe applied=%d skipped=%d", generic_applied, generic_skipped))

                    if params.ShadingElements then
                        if apply_shading_elements(tool, params.ShadingElements, params) then changed = true end
                    end

                    -- Preserve v1.0.2 correctness: always restore destination text
                    -- and the protected layout/placement controls before Unlock().
                    if state.original_text ~= nil then
                        local ok = pcall(function() tool:SetInput("StyledText", state.original_text) end)
                        if not ok then log_line("apply: WARNING failed to restore StyledText") end
                    end
                    for _, pid in ipairs(state.preserve_ids) do
                        if state.preserved[pid] ~= nil then
                            pcall(function() tool:SetInput(pid, state.preserved[pid]) end)
                        end
                    end
                end
            end)

            if locked then
                local unlock_ok, unlock_err = pcall(function() comp:Unlock() end)
                if not unlock_ok then
                    log_line("apply: WARNING comp Unlock() failed: " .. tostring(unlock_err))
                end
            end

            if not apply_ok then
                log_line("apply: ERROR during locked batch: " .. tostring(apply_err))
            end
        end
    end

    return changed, found
end

local function get_clip_color(item)
    local v = safe_call(function() return item:GetClipColor() end)
    return tostring(v or "")
end

local function selected_track_index(track_combo)
    local s = tostring(track_combo.CurrentText or "")
    if s:upper() == "ALL" then return nil end
    local n = s:match("^[Vv](%d+)$")
    return n and tonumber(n) or nil
end

local function apply_style_to_selection(style, color_combo, track_combo, status)
    local params = style.textplus_params or {}
    local timeline = get_current_timeline(); if not timeline then status.Text="No current timeline"; return end
    local selected_color = tostring(color_combo.CurrentText or "")
    if selected_color == SELECTED_CLIPS_OPTION then
        -- Clips selected on the timeline (Edit / Cut page).  Only video-track
        -- items are considered; the Video Track filter still applies.
        local sel = safe_call(function() return timeline:GetSelectedClips() end)
        if type(sel) ~= "table" then
            status.Text = "Selected clips unavailable in this Resolve version"
            return
        end
        local track_only = selected_track_index(track_combo)
        local changed_count, textplus_count, considered = 0, 0, 0
        for _, item in pairs(sel) do
            local tinfo = safe_call(function() return item:GetTrackTypeAndIndex() end)
            local ttype = type(tinfo) == "table" and tostring(tinfo[1] or "") or "video"
            local tidx = type(tinfo) == "table" and tonumber(tinfo[2]) or nil
            if ttype == "video" and (not track_only or track_only == tidx) then
                considered = considered + 1
                local changed, found = apply_params_to_item(item, params)
                if found then textplus_count = textplus_count + 1 end
                if changed then changed_count = changed_count + 1 end
            end
        end
        if considered == 0 then
            status.Text = "No clips selected on the timeline"
        elseif textplus_count == 0 then
            status.Text = string.format("No Text+ in %d selected clip(s)", considered)
        else
            status.Text = string.format("Applied to %d of %d selected Text+ clip(s)", changed_count, textplus_count)
        end
        log_line(string.format("apply: selected clips considered=%d textplus=%d changed=%d", considered, textplus_count, changed_count))
        return
    end
    if selected_color == CURRENT_CLIP_OPTION then
        local item = safe_call(function() return timeline:GetCurrentVideoItem() end)
        if not item then status.Text="No clip at playhead"; return end
        local changed, found = apply_params_to_item(item, params)
        status.Text = found and (changed and "Applied to current clip" or "Text+ found, but no inputs changed") or "No Text+ tool found"
        return
    end

    local track_only = selected_track_index(track_combo)
    local track_count = tonumber(safe_call(function() return timeline:GetTrackCount("video") end) or 0) or 0
    local changed_count, matched = 0, 0
    for t = 1, track_count do
        if not track_only or track_only == t then
            local items = safe_call(function() return timeline:GetItemListInTrack("video", t) end) or {}
            for _, item in pairs(items) do
                local color_ok = (selected_color == "" or selected_color:lower() == "any" or get_clip_color(item):lower() == selected_color:lower())
                if color_ok then
                    matched = matched + 1
                    local changed = apply_params_to_item(item, params)
                    if changed then changed_count = changed_count + 1 end
                end
            end
        end
    end
    status.Text = string.format("Applied: %d clip(s) changed / %d matched", changed_count, matched)
end

-- ---------------------------------------------------------------------------
-- Fixed 10x10 style library
-- ---------------------------------------------------------------------------

local function normalize_styles(data)
    local incoming = type(data)=="table" and data.styles or nil
    if type(incoming) ~= "table" then incoming = {} end
    local styles = {}
    for i = 1, SLOT_COUNT do
        local s = type(incoming[i])=="table" and copy_table(incoming[i]) or {}
        s.style_id = string.format("fixed_slot_%02d", i)
        s.display_name = tostring(s.display_name or "")
        if type(s.textplus_params) ~= "table" then s.textplus_params = {} end
        styles[i] = s
    end
    return styles
end

local function save_styles(styles, path)
    path = path or STYLES_FILE
    local ok, err = write_json(path, {version=1, generator="TextPlus Style Gallery Lua "..VERSION, styles=styles})
    if not ok then error("failed to save styles: " .. tostring(err)) end
end

local function load_styles(path)
    local data = read_json(path or STYLES_FILE)
    return normalize_styles(data or {styles={}})
end

local function ensure_styles_file()
    if file_exists(STYLES_FILE) then return end
    local candidates = { path_join(USER_DATA_DIR, PYTHON_STYLES_NAME), path_join(script_dir(), PYTHON_STYLES_NAME), path_join(USER_DATA_DIR, LEGACY_STYLES_NAME), path_join(script_dir(), LEGACY_STYLES_NAME) }
    for _, p in ipairs(candidates) do
        if file_exists(p) then
            local data = read_json(p)
            if data then save_styles(normalize_styles(data), STYLES_FILE); log_line("migrated styles from " .. p); return end
        end
    end
    save_styles(normalize_styles({styles={}}), STYLES_FILE)
end

local function slot_empty(style)
    return type(style) ~= "table" or type(style.textplus_params) ~= "table" or next(style.textplus_params) == nil
end

-- ---------------------------------------------------------------------------
-- SVG thumbnail renderer (native Lua, no Pillow)
-- ---------------------------------------------------------------------------

local function is_shadow_element(e)
    local name = tostring(e.name or ""):lower()

    -- Text+ uses OutsideOnly for true outline/ring elements.  These must stay
    -- centered around the glyph even if the element also exposes softness or
    -- tiny non-zero offsets internally.
    if (tonumber(e.outside_only) or 0) > 0.5 then return false end

    -- v1.2.0: element names are user-editable labels (e.g. a white glow
    -- named "Black Shadow"), so they are NOT used for classification.
    -- An actual shadow needs displacement.  Do NOT use softness alone here:
    -- outline elements can legally carry softness controls too.
    local ox = math.abs(tonumber(e.offset_x) or 0)
    local oy = math.abs(tonumber(e.offset_y) or 0)
    return ox > 0.001 or oy > 0.001
end

local function svg_text_element(x, y, text, family, size, fill, opacity, stroke, stroke_width, weight)
    local attrs = string.format('x="%.2f" y="%.2f" text-anchor="middle" dominant-baseline="middle" font-family="%s" font-size="%d" font-weight="%s" fill="%s" fill-opacity="%.3f"',
        x, y, xml_escape(family), size, xml_escape(weight), fill, opacity)
    if stroke and stroke_width and stroke_width > 0 then
        attrs = attrs .. string.format(' stroke="%s" stroke-opacity="%.3f" stroke-width="%.2f" stroke-linejoin="round" stroke-linecap="round" paint-order="stroke fill"', stroke, opacity, stroke_width)
    end
    return '<text ' .. attrs .. '>' .. xml_escape(text) .. '</text>'
end

-- Match the Python/Pillow stable renderer more closely.  Text+ Thickness is
-- treated as a fraction of the preview font size.  SVG strokes are centred on
-- the glyph edge, so a small compensation factor keeps the visible outside ring
-- close to the Pillow/Text+ result without making thin outlines explode.
local function shading_thickness_to_visible_px(thickness, font_px)
    local t = math.max(0, tonumber(thickness) or 0)
    if t <= 0 then return 0 end
    -- Text+ Thickness behaves much closer to an OUTWARD ring thickness.
    -- This returns the desired visible outward width; the SVG stroke-width
    -- itself is doubled later because SVG strokes are centered on glyph edges.
    -- v1.2.4: calibrated against Resolve's viewer (slot 8 capture):
    -- an OutsideOnly ring is about 0.95 * Thickness * em wide.
    local px = t * font_px * 0.95
    return math.max(0.5, math.min(font_px * 0.42, px))
end

local function visible_px_to_svg_stroke(px, font_px)
    if not px or px <= 0 then return 0 end
    return math.max(1.0, math.min(font_px * 0.90, px * 2.0))
end

local function empty_thumb_path()
    return path_join(THUMB_DIR, "_empty_slot.svg")
end

local function ensure_empty_thumb_svg()
    local path = empty_thumb_path()
    if file_exists(path) then return path end
    local f = io.open(path, "wb")
    if not f then return nil end
    f:write(string.format('<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" viewBox="0 0 %d %d">\n', THUMB_W, THUMB_H, THUMB_W, THUMB_H))
    f:write(string.format('<rect x="0" y="0" width="%d" height="%d" rx="4" fill="#383838"/>\n', THUMB_W, THUMB_H))
    f:write(string.format('<text x="%d" y="%d" text-anchor="middle" dominant-baseline="middle" font-family="Arial" font-size="14" fill="#888888">(empty)</text>\n', THUMB_W/2, THUMB_H/2 + 1))
    f:write('</svg>\n')
    f:close()
    return path
end



-- Shading Mapping Level 4 = Character: the ramp restarts on every glyph, so the
-- preview text is laid out glyph by glyph.
-- v1.2.5: positions and INK widths measured from Text+ in Resolve's viewer
-- (slot 9 capture, character spacing 1).  `c` is the ink centre measured
-- from the left ink edge of "A", `w` the ink width, both in em.  Text+
-- Character-level mapping spans each glyph's ink, not its advance cell.
local PREVIEW_GLYPHS = {
    {text="A", c=0.327, w=0.653}, {text="a", c=0.957, w=0.477},
    {text="あ", c=1.777, w=0.810}, {text="ア", c=2.802, w=0.849},
    {text="1", c=3.589, w=0.372}, {text="2", c=4.301, w=0.503}, {text="3", c=4.958, w=0.496},
}
-- v1.2.7: per-font tables measured the same way (character spacing 1).
-- Keys are lower-case font family names.  Unknown fonts use PREVIEW_GLYPHS.
local PREVIEW_GLYPHS_BY_FONT = {
    ["lightnovelpopv2"] = PREVIEW_GLYPHS,
    ["zen kaku gothic new"] = {
        {text="A", c=0.313, w=0.627}, {text="a", c=0.901, w=0.457},
        {text="あ", c=1.649, w=0.790}, {text="ア", c=2.658, w=0.810},
        {text="1", c=3.275, w=0.294}, {text="2", c=3.755, w=0.392}, {text="3", c=4.202, w=0.411},
    },
}

local function preview_glyph_table(font_name)
    local key = tostring(font_name or ""):lower():gsub("^%s+",""):gsub("%s+$","")
    return PREVIEW_GLYPHS_BY_FONT[key] or PREVIEW_GLYPHS
end

local function shading_mapping_level(e)
    if type(e)~="table" or type(e.extra_inputs)~="table" then return nil end
    local i=tostring(e.index or "")
    return tonumber(e.extra_inputs["ShadingMappingLevel"..i])
end

local function preview_glyph_layout(font_px, font_name, spacing)
    local glyphs=preview_glyph_table(font_name)
    -- Character Spacing scales the distance between glyph centres.
    local sp=tonumber(spacing) or 1
    if sp<0.3 then sp=0.3 elseif sp>3 then sp=3 end
    local first=glyphs[1]
    local function cpos(g) return first.c+(g.c-first.c)*sp end
    local last=glyphs[#glyphs]
    local total_em=cpos(last)+last.w*0.5
    local natural=font_px*total_em
    local scale=1
    if natural>THUMB_W-16 then scale=(THUMB_W-16)/natural end
    local em=font_px*scale
    local left=THUMB_W*0.5-total_em*em*0.5
    local out={}
    for n,g in ipairs(glyphs) do
        local cx=left+cpos(g)*em
        local hw=g.w*em*0.5
        out[n]={text=g.text, x1=cx-hw, x2=cx+hw, cx=cx}
    end
    return out
end



-- Mapping Angle -90 = horizontal (left -> right), 0 = vertical (see
-- GRAD_THUMB_DIR_*_SIGN below).
local function shading_mapping_angle(e)
    if type(e)~="table" or type(e.extra_inputs)~="table" then return 0 end
    local i=tostring(e.index or "")
    return tonumber(e.extra_inputs["ShadingMappingAngle"..i]) or 0
end


-- ---------------------------------------------------------------------------
-- v1.2.0: real gradient thumbnails
-- ---------------------------------------------------------------------------
-- Findings from testing Qt's SVG renderer (the one UIManager icons use):
--   * dominant-baseline is ignored, so <text y> is always the BASELINE.
--   * gradientUnits="objectBoundingBox" on <text> restarts the ramp at every
--     script run (Latin / kana / digits), which produced the misleading
--     previews of test9-test15.
--   * gradientUnits="userSpaceOnUse" on <text> fill and stroke is reliable.
-- So whenever a style contains a gradient, every text layer is drawn one glyph
-- at a time at positions computed by preview_glyph_layout().  The glyph
-- positions are then known exactly, and a userSpaceOnUse gradient can be
-- mapped onto the Text / Line / Word box or onto each Character box just like
-- Text+'s Shading Mapping Level.  The Apply path is untouched.

-- Mapping angle convention (Fusion: angle measured counter-clockwise).
-- Angle -90 runs left -> right, so angle 0 runs bottom -> top.  If a Resolve
-- build ever shows the opposite, flip these two signs.
local GRAD_THUMB_DIR_X_SIGN = -1   -- dx = sign * sin(angle)
local GRAD_THUMB_DIR_Y_SIGN = -1   -- dy = sign * cos(angle)  (SVG y is down)

-- Glyph box of the preview text relative to the baseline (fractions of em).
local GLYPH_TOP_EM, GLYPH_BOTTOM_EM = 0.84, 0.08

local function gradient_is_valid(g)
    return type(g)=="table" and type(g.colors)=="table" and #g.colors>=2
end

local function element_has_gradient(e)
    return type(e)=="table" and gradient_is_valid(e.gradient)
end

local function sorted_gradient_stops(gradient)
    local stops={}
    for _,st in ipairs(gradient.colors) do
        local p=tonumber(st.position)
        if p~=nil then
            stops[#stops+1]={p=math.max(0,math.min(1,p)), r=tonumber(st.r) or 0, g=tonumber(st.g) or 0,
                             b=tonumber(st.b) or 0, a=tonumber(st.a) or 1}
        end
    end
    table.sort(stops,function(a,b) return a.p<b.p end)
    return stops
end

local function shading_mapping_size(e)
    if type(e)~="table" or type(e.extra_inputs)~="table" then return 1 end
    local v=tonumber(e.extra_inputs["ShadingMappingSize"..tostring(e.index or "")]) or 1
    if v<=0.01 then v=0.01 end
    return v
end

-- One <linearGradient> mapped onto the box (x,y,w,h) using the element's
-- Mapping Angle and Mapping Size.  All captured stops are used unmodified.
local function element_extra(e, key)
    if type(e)~="table" or type(e.extra_inputs)~="table" then return nil end
    return tonumber(e.extra_inputs[key..tostring(e.index or "")])
end

local function svg_gradient_for_box(id, e, x, y, w, h, space_div)
    local sd=tonumber(space_div) or 1
    if sd<=0 then sd=1 end
    local stops=sorted_gradient_stops(e.gradient)
    if #stops<2 then return nil end
    local rad=shading_mapping_angle(e)*math.pi/180
    local dx=GRAD_THUMB_DIR_X_SIGN*math.sin(rad)
    local dy=GRAD_THUMB_DIR_Y_SIGN*math.cos(rad)
    -- Mapping Aspect stretches the horizontal axis of the mapping (verified:
    -- Aspect 2 doubles the length of a horizontal ramp).
    local aspect=element_extra(e,"ShadingMappingAspect") or 1
    if aspect<=0.01 then aspect=0.01 end
    local half=0.5*(math.abs(dx)*w*aspect+math.abs(dy)*h)*shading_mapping_size(e)
    if half<0.5 then half=0.5 end
    local cx=x+w*0.5; local cy=y+h*0.5
    local a={string.format('<linearGradient id="%s" gradientUnits="userSpaceOnUse" x1="%.3f" y1="%.3f" x2="%.3f" y2="%.3f">',
        id, (cx-dx*half)/sd, (cy-dy*half)/sd, (cx+dx*half)/sd, (cy+dy*half)/sd)}
    for _,s in ipairs(stops) do
        -- Fusion colours are PREMULTIPLIED: RGB is not scaled by alpha when
        -- composited, so e.g. (1,0,0,A=0) is an additive red that still shows
        -- as bright red, not a transparent one.  Convert to the straight
        -- colour + opacity that SVG expects:  opacity = max(A, R, G, B),
        -- colour = RGB / opacity.
        local r=math.max(0,s.r); local g=math.max(0,s.g); local b=math.max(0,s.b)
        local op=clamp01(math.max(s.a, r, g, b))
        local cr,cg,cb=r,g,b
        if op>0.0001 then cr,cg,cb=r/op,g/op,b/op end
        a[#a+1]=string.format('<stop offset="%.3f%%" stop-color="%s" stop-opacity="%.3f"/>',
            s.p*100, rgb_hex(clamp01(cr),clamp01(cg),clamp01(cb)), op)
    end
    a[#a+1]='</linearGradient>'
    return table.concat(a,'')
end

-- Build a paint function for one shading element.
--   ctx: {defs=table, layout=glyph layout, cy=baseline, font_px=..., seq=counter}
--   ox, oy: layer offset (shadows); pad: extra extent of the layer (outlines)
-- Returns function(glyph_index_or_nil) -> SVG paint string.
-- v1.2.7: Fusion colours are premultiplied for solid colours too (verified:
-- a fill of R=1 G=0 B=0 A=0 renders as bright red).  Straight colour for SVG:
-- opacity = max(A, R, G, B), colour = RGB / opacity.
local function premult_to_straight(r, g, b, a)
    r=math.max(0,tonumber(r) or 0); g=math.max(0,tonumber(g) or 0); b=math.max(0,tonumber(b) or 0)
    a=tonumber(a); if a==nil then a=1 end
    local op=clamp01(math.max(a, r, g, b))
    if op>0.0001 then r,g,b=r/op,g/op,b/op end
    return rgb_hex(clamp01(r),clamp01(g),clamp01(b)), op
end

-- Effective layer opacity of an element (Opacity x premultiplied alpha).
local function element_opacity(e, fallback_alpha)
    if type(e)~="table" then return clamp01(tonumber(fallback_alpha) or 1) end
    local a=tonumber(e.alpha)
    if a==nil then a=tonumber(fallback_alpha) or 1 end
    local op=a
    if not element_has_gradient(e) then
        local _, o=premult_to_straight(e.red, e.green, e.blue, a)
        op=o
    end
    return clamp01(op*(tonumber(e.opacity) or 1))
end

-- Verified in Resolve: Offset moves an element by Offset x 2 x font size
-- (positive Y = up).  Applies to every element, not just shadows.
local function element_offset_px(e, font_px)
    if type(e)~="table" then return 0, 0 end
    return (tonumber(e.offset_x) or 0)*font_px*2, -(tonumber(e.offset_y) or 0)*font_px*2
end

local function make_element_paint(ctx, e, ox, oy, pad, fallback_hex, for_text)
    if not element_has_gradient(e) then
        local hex=fallback_hex or (premult_to_straight(e.red or 0, e.green or 0, e.blue or 0, tonumber(e.alpha) or 1))
        return function() return hex end
    end
    ox=ox or 0; oy=oy or 0; pad=pad or 0
    -- Text layers live in a scaled coordinate system (see emit_text_layer),
    -- so their gradients must be expressed in that system too.
    local sd=(for_text and ctx.text_scale) or 1
    ctx.seq=ctx.seq+1
    local base="tpsgG"..tostring(ctx.seq).."_"
    local top=ctx.cy-ctx.font_px*GLYPH_TOP_EM+oy-pad
    local h=ctx.font_px*(GLYPH_TOP_EM+GLYPH_BOTTOM_EM)+pad*2
    local lvl=shading_mapping_level(e)
    local layout=ctx.layout
    if lvl==4 then
        -- Character: the ramp restarts on every glyph.
        local made={}
        return function(n)
            n=n or 1
            local id=base..tostring(n)
            if not made[n] then
                local g=layout[n] or layout[1]
                local def=svg_gradient_for_box(id,e,g.x1+ox-pad,top,math.max(1,(g.x2-g.x1)+pad*2),h,sd)
                if def then ctx.defs[#ctx.defs+1]=def end
                made[n]=true
            end
            return "url(#"..id..")"
        end
    end
    local x, w
    if lvl==0 then
        -- Frame: the ramp spans the whole frame; the card stands in for it.
        x, w = 0, THUMB_W
        top, h = 0, THUMB_H
    else
        -- Text / Line / Word: the preview is one word on one line.
        x=layout[1].x1+ox-pad
        w=math.max(1,(layout[#layout].x2-layout[1].x1)+pad*2)
    end
    local id=base.."box"
    local def=svg_gradient_for_box(id,e,x,top,w,h,sd)
    if def then ctx.defs[#ctx.defs+1]=def end
    return function() return "url(#"..id..")" end
end

-- Emit one text layer either as a single <text> or glyph by glyph.
local function emit_text_layer(parts, ctx, paint_fn, dx, dy, opacity, stroke_width, stroke_only)
    dx=dx or 0; dy=dy or 0
    local sw=tonumber(stroke_width) or 0
    if stroke_only and sw>0 then
        -- Outline without its glyph interior (shifted OutsideOnly rings,
        -- whose interior is not hidden by the main fill).  Qt5 ignores
        -- fill="none" on <text> and applies fill-opacity to the stroke too,
        -- so draw the ring filled, then punch the interior with the card
        -- background colour.
        emit_text_layer(parts, ctx, paint_fn, dx, dy, opacity, sw, false)
        emit_text_layer(parts, ctx, function() return CARD_BG end, dx, dy, 1, 0, false)
        return
    end
    if ctx.per_glyph and ctx.text_scale then
        -- Qt5's SVG renderer (used by Resolve's UIManager) draws <text> by
        -- forcing a 100 px font and scaling the painter by size/100.  That
        -- scale is also applied to a userSpaceOnUse gradient, squeezing it
        -- toward the left edge.  Drawing the text at font-size 100 under an
        -- explicit transform="scale(k)" makes Qt5's internal scale 1, and
        -- gives identical, spec-correct results in Qt5 and Qt6.
        local k=ctx.text_scale
        for n,g in ipairs(ctx.layout) do
            local paint=paint_fn(n)
            local t=svg_text_element((g.cx+dx)/k, (ctx.cy+dy)/k, g.text, ctx.font, 100, paint, opacity,
                sw>0 and paint or nil, sw/k, ctx.weight)
            parts[#parts+1]=t:gsub("^<text ", string.format('<text transform="scale(%.5f)" ', k), 1)
        end
    elseif ctx.per_glyph then
        for n,g in ipairs(ctx.layout) do
            local paint=paint_fn(n)
            parts[#parts+1]=svg_text_element(g.cx+dx, ctx.cy+dy, g.text, ctx.font, ctx.font_px, paint, opacity,
                sw>0 and paint or nil, sw, ctx.weight)
        end
    elseif ctx.text_scale then
        -- Same Qt5 workaround as above: without it Qt5 shrinks the stroke
        -- width of <text> by font_size/100, making outlines far too thin.
        local k=ctx.text_scale
        local paint=paint_fn(nil)
        local t=svg_text_element((THUMB_W/2+dx)/k, (ctx.cy+dy)/k, PREVIEW_TEXT, ctx.font, 100, paint, opacity,
            sw>0 and paint or nil, sw/k, ctx.weight)
        parts[#parts+1]=t:gsub("^<text ", string.format('<text transform="scale(%.5f)" ', k), 1)
    else
        local paint=paint_fn(nil)
        parts[#parts+1]=svg_text_element(THUMB_W/2+dx, ctx.cy+dy, PREVIEW_TEXT, ctx.font, ctx.font_px, paint, opacity,
            sw>0 and paint or nil, sw, ctx.weight)
    end
end

-- Qt's SVG Tiny renderer has no blur filter.  Softness X/Y is approximated by
-- stacking widening, faint strokes (widest first) so the layer fades out like
-- Text+'s soft outline / glow.  Returns the blur radius in preview pixels.
local function element_blur_px(e, font_px)
    local sx=math.abs(tonumber(e.softness_x) or 0)
    local sy=math.abs(tonumber(e.softness_y) or 0)
    local s=math.max(sx,sy)
    if s<=0.001 then return 0 end
    return math.min(font_px*0.30, font_px*0.028*s)
end

local function emit_soft_text_layer(parts, ctx, paint_fn, dx, dy, opacity, core_sw, blur_px, stroke_only)
    if not blur_px or blur_px<=0.25 then
        emit_text_layer(parts, ctx, paint_fn, dx, dy, opacity, core_sw, stroke_only)
        return
    end
    local n=10
    local inner=math.max(1.0,(tonumber(core_sw) or 0)*0.5)
    local outer=(tonumber(core_sw) or 0)*0.8+blur_px*2
    local layer_op=clamp01(opacity*0.16)
    for k=n,1,-1 do
        local sw=inner+(outer-inner)*(k-1)/(n-1)
        emit_text_layer(parts, ctx, paint_fn, dx, dy, layer_op, sw, stroke_only)
    end
end

-- Map the Text+ Style name to an SVG font-weight so Qt picks the right face.
local function style_to_svg_weight(style_name)
    local s=tostring(style_name or ""):lower():gsub("[%s%-_]","")
    local map={
        {"extrablack",950},{"ultrablack",950},{"black",900},{"heavy",900},
        {"extrabold",800},{"ultrabold",800},{"semibold",600},{"demibold",600},
        {"bold",700},{"medium",500},{"extralight",200},{"ultralight",200},
        {"thin",100},{"hairline",100},{"light",300},
    }
    for _,m in ipairs(map) do
        if s:find(m[1],1,true) then return tostring(m[2]) end
    end
    return "400"
end


local function border_level(e)
    if type(e)~="table" or type(e.extra_inputs)~="table" then return nil end
    local i=tostring(e.index or "")
    return tonumber(e.extra_inputs["Level"..i])
end

local function render_thumbnail_svg(style, path)
    local p = style.textplus_params or {}
    local font = tostring(p.Font or "Arial")
    local font_style = tostring(p.Style or "Regular")
    local weight = style_to_svg_weight(font_style)
    local size_norm = tonumber(p.Size) or 0.08
    local font_px = math.max(27, math.min(64, math.floor(size_norm * 380 + 0.5)))
    local cx = THUMB_W / 2
    -- Resolve's Qt SVG renderer places mixed Latin/Japanese glyphs above
    -- the optical middle even with dominant-baseline="middle". Apply a
    -- font-size-aware optical correction for the thumbnail preview.
    local optical_y_offset = math.max(11.0, math.min(13.0, font_px * 0.32))
    local cy = THUMB_H / 2 + optical_y_offset
    local parts = {
        string.format('<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" viewBox="0 0 %d %d">', THUMB_W, THUMB_H, THUMB_W, THUMB_H),
        string.format('<rect x="0" y="0" width="%d" height="%d" rx="4" fill="%s"/>', THUMB_W, THUMB_H, CARD_BG),
        '<!-- '..THUMB_RENDERER_STAMP..' -->'
    }
    local elements = p.ShadingElements
    if type(elements) == "table" and #elements > 0 then
        -- v1.2.0: gradient definitions are collected in ctx.defs (see below)
        -- and inserted as one <defs> block right after the card background.
        local fill_el, borders, shadows, box_elements = nil, {}, {}, {}

        -- Resolve's Shading stack is not reliably classifiable from
        -- ElementShape alone.  In particular, later enabled elements may still
        -- report ElementShape == 0 while behaving as an outline/ring.  Treat
        -- the FIRST enabled shape-0 element as the glyph fill; classify every
        -- later enabled element by its actual appearance controls.
        for _, e in ipairs(elements) do
            local shape = math.floor((tonumber(e.shape) or 0)+0.5)
            local thick = math.abs(tonumber(e.thickness) or 0)
            local outside = (tonumber(e.outside_only) or 0) > 0.5
            local name = tostring(e.name or ""):lower()
            local has_border_hint = outside or thick > 0.0005 or name:find("outline",1,true) or name:find("border",1,true)

            if not fill_el and shape == 0 and not is_shadow_element(e) then
                fill_el = e
            elseif is_shadow_element(e) then
                table.insert(shadows, e)
            elseif shape == 2 or shape == 3 then
                table.insert(box_elements, e)
            elseif shape ~= 0 or has_border_hint then
                table.insert(borders, e)
            else
                -- Do not silently drop an enabled later shading element.  A
                -- zero-thickness element can still contribute a colored layer
                -- in Resolve, so keep it as a border-like layer for preview.
                table.insert(borders, e)
            end
        end

        -- v1.2.6: verified in Resolve's viewer (probe on a green 0.1165 ring
        -- over a cyan 0.1795 ring): every outline's Thickness is measured
        -- from the GLYPH EDGE, independently of other elements; elements are
        -- then stacked by Priority Back (higher value = in front).  The old
        -- cumulative (rings stacked outward by element number) model was
        -- wrong.  OutsideOnly elements never cover the glyph interior.
        for _, e in ipairs(borders) do
            local vis = shading_thickness_to_visible_px(e.thickness, font_px)
            if vis <= 0 then vis = 0.75 end
            local outside = (tonumber(e.outside_only) or 0) > 0.5
            e._preview_visible_outer_px = outside and vis or vis*0.5
            -- OutsideOnly: ring of width vis outside the edge -> centred SVG
            -- stroke of 2*vis.  Otherwise the outline is centred on the edge.
            e._preview_svg_stroke_px = outside and visible_px_to_svg_stroke(vis, font_px) or math.max(1.0, vis)
        end

        -- Diagnostic trace: useful when a Resolve version exposes unusual
        -- Shading defaults.  This also makes future preview mismatches easy to
        -- diagnose without changing the actual Apply behaviour.
        for _, e in ipairs(elements) do
            local shape = math.floor((tonumber(e.shape) or 0)+0.5)
            local kind = (shape == 0) and "fill" or (is_shadow_element(e) and "shadow" or "border")
            log_line(string.format(
                "thumbnail: shading idx=%s kind=%s name=%s shape=%s thick=%.4f outside=%s priority=%s offset=(%.4f,%.4f) rgb=(%.3f,%.3f,%.3f)",
                tostring(e.index or "?"), kind, tostring(e.name or ""), tostring(e.shape or ""),
                tonumber(e.thickness) or 0, tostring(e.outside_only or ""), tostring(e.priority_back or ""),
                tonumber(e.offset_x) or 0, tonumber(e.offset_y) or 0,
                tonumber(e.red) or 0, tonumber(e.green) or 0, tonumber(e.blue) or 0))
        end

        -- v1.2.0: gradients are painted for real.  When any element carries a
        -- gradient, every text layer is drawn glyph by glyph so the gradient
        -- box matches the glyph positions exactly (see emit_text_layer).
        local any_gradient=false
        for _,e in ipairs(elements) do if element_has_gradient(e) then any_gradient=true; break end end
        local ctx={defs={}, seq=0, layout=preview_glyph_layout(font_px, font, p.CharacterSpacing), cy=cy, font=font,
                   font_px=font_px, weight=weight, per_glyph=any_gradient,
                   text_scale=font_px/100}

        -- Each layer: {pri=PriorityBack, order=tie-break, outside=bool,
        --              is_fill=bool, draw=function()}
        local layers = {}
        local function add_layer(e, order, is_fill, draw)
            layers[#layers+1] = {
                pri = tonumber(e and e.priority_back) or (is_fill and 1e9 or 0),
                order = order*100 + (tonumber(e and e.index) or 0),
                outside = (not is_fill) and (tonumber(e and e.outside_only) or 0) > 0.5,
                is_fill = is_fill, draw = draw,
            }
        end

        -- Border Fill / Border Outline boxes (ElementShape 2 / 3).
        for _,e in ipairs(box_elements) do
            local shape=math.floor((tonumber(e.shape) or 0)+0.5)
            if shape==2 or shape==3 then
                add_layer(e, 1, false, function()
                local op=element_opacity(e)
                local pad=math.max(4,shading_thickness_to_visible_px(e.thickness,font_px)*1.5)
                -- v1.2.0: box built around the actual preview glyph bounds,
                -- widened by Extend Horizontal / Vertical, corners from Round.
                local ext_h=math.max(0,element_extra(e,"ExtendHorizontal") or 0)
                local ext_v=math.max(0,element_extra(e,"ExtendVertical") or 0)
                local pad_x=font_px*(0.18+ext_h*3.0)
                local pad_y=font_px*(0.14+ext_v*5.0)
                local gx1=ctx.layout[1].x1; local gx2=ctx.layout[#ctx.layout].x2
                local gtop=cy-font_px*GLYPH_TOP_EM; local gbot=cy+font_px*GLYPH_BOTTOM_EM
                local x=math.max(2,gx1-pad_x); local w=math.min(THUMB_W-2,gx2+pad_x)-x
                local y=math.max(2,gtop-pad_y); local h=math.min(THUMB_H-2,gbot+pad_y)-y
                local round=clamp01(element_extra(e,"Round") or 0)
                local box_rx=round*math.min(w,h)*0.5
                local lvl=border_level(e)
                local odx, ody = element_offset_px(e, font_px)
                local paint_fn=make_element_paint(ctx,e,odx,ody,pad*0.5)
                local function rect(rx_,ry_,rw_,rh_,rr_,paint)
                    rx_=rx_+odx; ry_=ry_+ody
                    if shape==2 then
                        return string.format('<rect x="%.2f" y="%.2f" width="%.2f" height="%.2f" rx="%.2f" fill="%s" fill-opacity="%.3f"/>',rx_,ry_,rw_,rh_,rr_,paint,op)
                    end
                    local sw=math.max(1.5,visible_px_to_svg_stroke(shading_thickness_to_visible_px(e.thickness,font_px),font_px)/2)
                    return string.format('<rect x="%.2f" y="%.2f" width="%.2f" height="%.2f" rx="%.2f" fill="none" stroke="%s" stroke-opacity="%.3f" stroke-width="%.2f"/>',rx_,ry_,rw_,rh_,rr_,paint,op,sw)
                end
                if lvl==3 then
                    -- Border Fill / Border Outline at Character level: one
                    -- rounded cell per glyph.
                    local cell_top=cy-font_px*0.72-pad*0.45
                    local cell_h=math.min(THUMB_H-8,font_px*0.96+pad*0.9)
                    local rr=math.min(5,math.max(1.5,pad*0.45))
                    for n,g in ipairs(ctx.layout) do
                        table.insert(parts,rect(g.x1-pad*0.50,cell_top,(g.x2-g.x1)+pad,cell_h,rr,paint_fn(n)))
                    end
                else
                    table.insert(parts,rect(x,y,w,h,box_rx,paint_fn(nil)))
                end
                end)
            end
        end

        for _, e in ipairs(shadows) do
            add_layer(e, 2, false, function()
                local opacity = element_opacity(e)
                local dx, dy = element_offset_px(e, font_px)
                local vis = shading_thickness_to_visible_px(e.thickness, font_px)
                local sw = (vis > 0) and visible_px_to_svg_stroke(vis, font_px) or 0
                local blur = element_blur_px(e, font_px)
                local paint_fn = make_element_paint(ctx, e, dx, dy, sw*0.5+blur, nil, true)
                emit_soft_text_layer(parts, ctx, paint_fn, dx, dy, opacity, sw, blur)
            end)
        end

        for _, e in ipairs(borders) do
            add_layer(e, 3, false, function()
                local opacity = element_opacity(e)
                local sw = tonumber(e._preview_svg_stroke_px) or 0
                local blur = element_blur_px(e, font_px)
                local dx, dy = element_offset_px(e, font_px)
                local paint_fn = make_element_paint(ctx, e, dx, dy, (tonumber(e._preview_visible_outer_px) or 0)+blur, nil, true)
                local shifted = math.abs(dx) > 0.25 or math.abs(dy) > 0.25
                local outside = (tonumber(e.outside_only) or 0) > 0.5
                emit_soft_text_layer(parts, ctx, paint_fn, dx, dy, opacity, sw, blur, outside and shifted)
                log_line(string.format(
                    "thumbnail: border idx=%s priority=%s visible_outer=%.2f svg_stroke=%.2f gradient=%s",
                    tostring(e.index or "?"), tostring(e.priority_back or ""),
                    tonumber(e._preview_visible_outer_px) or 0, sw, tostring(element_has_gradient(e))))
            end)
        end

        local f = fill_el or {}
        local fill_hex = premult_to_straight(f.red or p.Red1 or 1, f.green or p.Green1 or 1, f.blue or p.Blue1 or 1,
                                             tonumber(f.alpha) or tonumber(p.Alpha1) or 1)
        local alpha = fill_el and element_opacity(f) or
            select(2, premult_to_straight(p.Red1 or 1, p.Green1 or 1, p.Blue1 or 1, tonumber(p.Alpha1) or 1))
        local fdx, fdy = element_offset_px(fill_el, font_px)
        local fill_paint = make_element_paint(ctx, f, fdx, fdy, 0, (not element_has_gradient(f)) and fill_hex or nil, true)
        -- Verified: Softness X/Y on the fill element blurs the fill itself.
        local fill_blur = fill_el and element_blur_px(f, font_px) or 0
        add_layer(fill_el, 4, true, function()
            if fill_blur > 0.25 then
                emit_soft_text_layer(parts, ctx, fill_paint, fdx, fdy, alpha, 0, fill_blur)
            else
                emit_text_layer(parts, ctx, fill_paint, fdx, fdy, alpha, 0)
            end
        end)
        if element_has_gradient(f) then
            log_line(string.format("thumbnail: gradient fill idx=%s level=%s angle=%s size=%s stops=%d",
                tostring(f.index or "?"), tostring(shading_mapping_level(f)), tostring(shading_mapping_angle(f)),
                tostring(shading_mapping_size(f)), #f.gradient.colors))
        end

        -- Back to front by Priority Back; ties keep box < shadow < outline < fill.
        table.sort(layers, function(a,b)
            if a.pri ~= b.pri then return a.pri < b.pri end
            return a.order < b.order
        end)
        local fill_pos = nil
        for i, L in ipairs(layers) do
            L.draw()
            if L.is_fill then fill_pos = i end
        end
        -- An OutsideOnly element placed in front of the fill must not hide the
        -- glyph (SVG strokes are centred on the outline, Text+ rings are not):
        -- redraw the fill, and anything non-OutsideOnly that was in front of
        -- it, on top again.
        if fill_pos then
            local covered = false
            for i = fill_pos+1, #layers do if layers[i].outside then covered = true; break end end
            if covered then
                layers[fill_pos].draw()
                for i = fill_pos+1, #layers do
                    if not layers[i].outside then layers[i].draw() end
                end
            end
        end

        if #ctx.defs > 0 then
            table.insert(parts, 2, '<defs>'..table.concat(ctx.defs,'')..'</defs>')
        end
    else
        local lctx = {layout=preview_glyph_layout(font_px, font, p.CharacterSpacing), cy=cy, font=font, font_px=font_px,
                      weight=weight, per_glyph=false, text_scale=font_px/100}
        local fill = rgb_hex(p.Red1 or 1, p.Green1 or 1, p.Blue1 or 1)
        local outline = tonumber(p.Outline) and tonumber(p.Outline) ~= 0
        local stroke = rgb_hex(p.Red2 or 0, p.Green2 or 0, p.Blue2 or 0)
        local sw = outline and visible_px_to_svg_stroke(shading_thickness_to_visible_px(tonumber(p.Thickness1) or 0.04, font_px), font_px) or 0
        if tonumber(p.DropShadow) and tonumber(p.DropShadow) ~= 0 then
            local dist = (tonumber(p.ShdwDistance) or 0.03) * THUMB_H
            local angle = math.rad(tonumber(p.ShdwAngle) or 315)
            local dx, dy = math.cos(angle)*dist, -math.sin(angle)*dist
            emit_text_layer(parts, lctx, function() return "#000000" end, dx, dy, clamp01(p.ShdwOpacity or 0.4), 0)
        end
        -- v1.2.6: outline and fill as separate layers through the Qt5-safe
        -- transform path (Qt5 ignores paint-order and shrinks <text> strokes).
        if sw > 0 then emit_text_layer(parts, lctx, function() return stroke end, 0, 0, clamp01(p.Alpha1 or 1), sw) end
        emit_text_layer(parts, lctx, function() return fill end, 0, 0, clamp01(p.Alpha1 or 1), 0)
    end
    table.insert(parts, "</svg>")
    local f = io.open(path, "wb")
    if not f then return false end
    f:write(table.concat(parts, "\n")); f:close(); return true
end

local function thumb_path(style_id) return path_join(THUMB_DIR, tostring(style_id) .. ".svg") end

local function fallback_css(style)
    local p = style.textplus_params or {}
    local fill = rgb_hex(p.Red1 or 1, p.Green1 or 1, p.Blue1 or 1)
    local stroke = "#000000"
    local elements = p.ShadingElements
    if type(elements)=="table" then
        for _,e in ipairs(elements) do if tonumber(e.shape or 0) ~= 0 and not is_shadow_element(e) then stroke=rgb_hex(e.red or 0,e.green or 0,e.blue or 0); break end end
    elseif p.Red2 ~= nil then stroke=rgb_hex(p.Red2,p.Green2,p.Blue2) end
    return string.format("background-color:%s; color:%s; border:2px solid %s; border-radius:4px; font-weight:bold;", CARD_BG, fill, stroke)
end

local function set_thumb(ui, item, style)
    if slot_empty(style) then
        -- UIManager/Qt may keep the previous QIcon even after the backing SVG
        -- has been deleted.  Replace it with a real empty-slot icon instead of
        -- only changing Text/StyleSheet; this prevents the deleted thumbnail
        -- from remaining visible beside the "(empty)" state.
        local empty_path = ensure_empty_thumb_svg()
        if empty_path then
            local ok = pcall(function()
                item.Icon = ui:Icon{File=empty_path}
                item.IconSize = {THUMB_W-8, THUMB_H-8}
                item.Text = ""
                item.StyleSheet = "background-color:#383838; border-radius:4px;"
            end)
            if ok then return end
        end
        pcall(function() item.Icon = nil end)
        item.Text = "(empty)"
        item.StyleSheet = "background-color:#383838; color:#888888; border-radius:4px;"
        return
    end
    local path = thumb_path(style.style_id)
    if render_thumbnail_svg(style, path) then
        local ok = pcall(function()
            item.Icon = ui:Icon{File=path}
            item.IconSize = {THUMB_W-8, THUMB_H-8}
            item.Text = ""
            item.StyleSheet = "background-color:"..CARD_BG.."; border-radius:4px;"
        end)
        if ok then return end
    end
    pcall(function() item.Icon = nil end)
    item.Text = PREVIEW_TEXT
    item.StyleSheet = fallback_css(style)
end

-- ---------------------------------------------------------------------------
-- UI
-- ---------------------------------------------------------------------------

local function resolve_file_path(name)
    name = tostring(name or "")
    if name == "" then name = FIXED_STYLES_NAME end
    if not name:match("^%a:[/\\]") and name:sub(1,1) ~= "/" and name:sub(1,2) ~= "\\\\" then name = path_join(USER_DATA_DIR, name) end
    return name
end

local function run_gallery()
    ensure_styles_file()
    local fu = get_fusion(); if not fu then error("Fusion handle unavailable") end
    local ui = fu.UIManager
    local disp = bmd.UIDispatcher(ui)
    -- v1.3.1: narrow side-panel layout (was 640 px wide).
    local geometry = {100,100,430,894}
    local current_page = 0

    -- Build the window only once so Prev/Next can update the existing rows
    -- without hiding the gallery or unnecessarily reloading thumbnail icons.
    local rows = {}
    rows[#rows+1] = ui:Label{ID="title", Text="Text+ Style Gallery  v"..VERSION, Weight=0}
    rows[#rows+1] = ui:HGroup{Weight=0, Spacing=6,
        ui:Label{Text="Apply To:",Weight=0}, ui:ComboBox{ID="clipColor",Weight=1,MinimumSize={120,0}},
        ui:Label{Text="Track:",Weight=0}, ui:ComboBox{ID="trackSelect",Weight=0,MinimumSize={64,0},MaximumSize={72,16777215}}
    }
    -- v1.3.3: opt-in for Anchor / Justify (off = destination alignment is kept).
    rows[#rows+1] = ui:CheckBox{ID="applyAlignment",Text="Apply alignment (Anchor / Justify)",Checked=APPLY_ALIGNMENT,Weight=0}
    rows[#rows+1] = ui:Label{Text="Thumbnail: apply to the Apply To clips (text is kept)\nCapture: read the Text+ at the playhead",Weight=0}
    -- v1.3.2: the style file name gets a full-width row so it is readable.
    rows[#rows+1] = ui:HGroup{Weight=0,Spacing=6,
        ui:Label{Text="File:",Weight=0},
        ui:LineEdit{ID="fileName",Text=FIXED_STYLES_NAME,Weight=1,MinimumSize={120,0}},
        ui:Button{ID="browseBtn",Text="...",Weight=0,MinimumSize={30,0},MaximumSize={34,16777215}}
    }
    rows[#rows+1] = ui:HGroup{Weight=0,Spacing=6,
        ui:Button{ID="exportBtn",Text="Export",Weight=0,MinimumSize={58,0},MaximumSize={68,16777215}},
        ui:Button{ID="importBtn",Text="Import",Weight=0,MinimumSize={58,0},MaximumSize={68,16777215}},
        ui:Label{Text="",Weight=1}
    }
    rows[#rows+1] = ui:HGroup{Weight=0,Spacing=6,
        ui:Button{ID="prevPageBtn",Text="< Prev",Weight=0,MinimumSize={58,0},MaximumSize={68,16777215}},
        ui:Label{ID="pageLabel",Text="1 / "..PAGE_COUNT,Weight=0,MinimumSize={56,0},MaximumSize={56,16777215},Alignment={AlignHCenter=true,AlignVCenter=true}},
        ui:Button{ID="nextPageBtn",Text="Next >",Weight=0,MinimumSize={58,0},MaximumSize={68,16777215}},
        ui:Label{Text="",Weight=1}
    }
    for ri=1,PAGE_SIZE do
        -- v1.3.1: Capture / Delete stacked vertically beside the thumbnail
        -- to keep the window narrow.
        rows[#rows+1] = ui:HGroup{Weight=0,Spacing=4,
            ui:Label{ID="seq_"..ri,Text=tostring(ri),Weight=0,MinimumSize={16,0},MaximumSize={18,16777215}},
            ui:Button{ID="thumb_"..ri,Text="(empty)",Weight=0,MinimumSize={THUMB_W,THUMB_H},MaximumSize={THUMB_W,THUMB_H}},
            ui:LineEdit{ID="name_"..ri,Text="",Weight=1,MinimumSize={56,0},MaximumSize={92,16777215}},
            ui:VGroup{Weight=0,Spacing=2,
                ui:Button{ID="capture_"..ri,Text="Capture",Weight=0,MinimumSize={76,24},MaximumSize={84,26}},
                ui:Button{ID="delete_"..ri,Text="Delete",Weight=0,MinimumSize={76,24},MaximumSize={84,26}}
            }
        }
    end
    -- Any spare height goes here, so Close always sits at the bottom edge.
    rows[#rows+1] = ui:Label{Text="",Weight=1}
    rows[#rows+1] = ui:Label{ID="status",Text="Ready",Weight=0,WordWrap=true}
    rows[#rows+1] = ui:HGroup{Weight=0,Spacing=0,ui:Label{Text="",Weight=1},ui:Button{ID="closeBtn",Text="Close",Weight=0,MinimumSize={110,28},MaximumSize={110,30}},ui:Label{Text="",Weight=1}}
    -- The native frame shows a few pixels less than the layout height, so keep
    -- a small bottom pad that is hidden by that difference.
    rows[#rows+1] = ui:Label{Text="",Weight=0,MinimumSize={0,10},MaximumSize={16777215,10}}


    local win = disp:AddWindow({ID="TPSGallerySide",WindowTitle="Text+ Style Gallery",Geometry=geometry}, ui:VGroup{ID="root",Spacing=3,Margin=8,unpack(rows)})
    -- UIManager remembers the last size of a window ID, so set the intended
    -- (narrow) size explicitly after creating it.
    local rs_ok, rs_err = pcall(function() win:Resize({geometry[3], geometry[4]}) end)
    log_line("ui: window resize ok="..tostring(rs_ok).." "..tostring(rs_err or ""))
    local items=win:GetItems(); local status=items.status; local cc=items.clipColor; local tc=items.trackSelect
    for _,c in ipairs(COLOR_OPTIONS) do cc:AddItem(c) end; cc.CurrentIndex=0
    tc:AddItem("All")
    local tl=get_current_timeline(); local track_count=tl and tonumber(safe_call(function() return tl:GetTrackCount("video") end) or 0) or 0
    for t=1,track_count do tc:AddItem("V"..t) end; tc.CurrentIndex=0

    -- Prevent TextChanged handlers from writing names back while a page is
    -- being populated programmatically.
    local updating_page = false

    local function set_thumb_fast(item, style, force_render)
        if slot_empty(style) then
            return set_thumb(ui, item, style)
        end
        local path = thumb_path(style.style_id)
        local cached_current = false
        if (not force_render) and file_exists(path) then
            local fh = io.open(path, "rb")
            if fh then
                local head = fh:read(4096) or ""
                fh:close()
                cached_current = head:find(THUMB_RENDERER_STAMP, 1, true) ~= nil
            end
        end
        if cached_current then
            local ok = pcall(function()
                item.Icon = ui:Icon{File=path}
                item.IconSize = {THUMB_W-8, THUMB_H-8}
                item.Text = ""
                item.StyleSheet = "background-color:"..CARD_BG.."; border-radius:4px;"
            end)
            if ok then return end
        end
        set_thumb(ui, item, style)
    end

    local function update_page(new_page, force_render)
        current_page = math.max(0, math.min(PAGE_COUNT-1, tonumber(new_page) or current_page))
        local styles = load_styles(STYLES_FILE)
        updating_page = true
        items.pageLabel.Text = string.format("%d / %d", current_page+1, PAGE_COUNT)
        for ri=1,PAGE_SIZE do
            local index=current_page*PAGE_SIZE+ri
            local s=styles[index]
            items["seq_"..ri].Text=tostring(index)
            items["name_"..ri].Text=tostring((s and s.display_name) or "")
            set_thumb_fast(items["thumb_"..ri], s or {style_id="fixed_slot_"..index,textplus_params={}}, force_render)
        end
        updating_page = false
        status.Text = string.format("Page %d / %d", current_page+1, PAGE_COUNT)
    end

    win.On.TPSGallerySide.Close=function() disp:ExitLoop() end
    win.On.closeBtn.Clicked=function() disp:ExitLoop() end
    win.On.applyAlignment.Clicked=function()
        APPLY_ALIGNMENT = items.applyAlignment.Checked and true or false
        SETTINGS.apply_alignment = APPLY_ALIGNMENT and "1" or "0"
        save_settings(SETTINGS)
        status.Text = APPLY_ALIGNMENT and "Alignment (Anchor / Justify) will be applied"
                                      or "Alignment (Anchor / Justify) of the target is kept"
    end
    win.On.prevPageBtn.Clicked=function() update_page(current_page-1, false) end
    win.On.nextPageBtn.Clicked=function() update_page(current_page+1, false) end
    win.On.browseBtn.Clicked=function()
        local selected=safe_call(function() return fu:RequestFile(STYLES_FILE) end)
        if selected then items.fileName.Text=tostring(selected); status.Text="Selected: "..tostring(selected) end
    end
    win.On.exportBtn.Clicked=function()
        local target=resolve_file_path(items.fileName.Text)
        local ok,err=pcall(function() save_styles(load_styles(STYLES_FILE),target) end)
        status.Text=ok and ("Exported: "..target) or ("Export failed: "..tostring(err))
    end
    win.On.importBtn.Clicked=function()
        local source=resolve_file_path(items.fileName.Text)
        local data=read_json(source)
        if not data then status.Text="Import failed: file unreadable" else
            local ok,err=pcall(function() save_styles(normalize_styles(data),STYLES_FILE) end)
            if ok then status.Text="Imported: "..source; update_page(current_page, true) else status.Text="Import failed: "..tostring(err) end
        end
    end

    -- Event handlers are attached once.  The target slot is resolved from the
    -- current page at click time, so no window rebuild is needed when paging.
    for ri=1,PAGE_SIZE do
        win.On["thumb_"..ri].Clicked=function()
            local index=current_page*PAGE_SIZE+ri
            local current=load_styles(STYLES_FILE); local s=current[index]
            if slot_empty(s) then status.Text="Empty slot" else apply_style_to_selection(s,cc,tc,status) end
        end
        win.On["capture_"..ri].Clicked=function()
            local index=current_page*PAGE_SIZE+ri
            local ok,params,clip_name=pcall(capture_style_from_playhead)
            if not ok then status.Text="Capture failed: "..tostring(params); return end
            local current=load_styles(STYLES_FILE); local target=current[index]; target.textplus_params=params
            if target.display_name=="" then target.display_name="NewStyle"..index end
            local saved,err=pcall(function() save_styles(current,STYLES_FILE) end)
            if not saved then status.Text="Capture save failed: "..tostring(err); return end
            updating_page = true
            items["name_"..ri].Text=target.display_name
            updating_page = false
            set_thumb_fast(items["thumb_"..ri],target,true)
            status.Text="Captured: "..target.display_name
            log_line("capture: updated slot in-place "..tostring(target.style_id))
        end
        win.On["delete_"..ri].Clicked=function()
            local index=current_page*PAGE_SIZE+ri
            local current=load_styles(STYLES_FILE)
            current[index].display_name=""
            current[index].description=""
            current[index].textplus_params={}
            save_styles(current,STYLES_FILE)
            pcall(function() os.remove(thumb_path(current[index].style_id)) end)
            updating_page = true
            items["name_"..ri].Text=""
            updating_page = false
            set_thumb_fast(items["thumb_"..ri],current[index],true)
            status.Text="Deleted slot "..index
        end
        win.On["name_"..ri].TextChanged=function()
            if updating_page then return end
            local index=current_page*PAGE_SIZE+ri
            local current=load_styles(STYLES_FILE)
            current[index].display_name=tostring(items["name_"..ri].Text or "")
            save_styles(current,STYLES_FILE)
        end
    end

    update_page(0, false)
    win:Show()
    -- Resize again once shown: a size set before Show() is not always
    -- applied to the native window frame.
    local rs2_ok, rs2_err = pcall(function() win:Resize({geometry[3], geometry[4]}) end)
    local g = safe_call(function() return win:GetGeometry() end)
    log_line("ui: resize after show ok="..tostring(rs2_ok).." "..tostring(rs2_err or "").." geometry="..
        (type(g)=="table" and (tostring(g[1])..","..tostring(g[2])..","..tostring(g[3])..","..tostring(g[4])) or tostring(g)))
    disp:RunLoop()
    win:Hide()
end

log_line("START TextPlus Style Gallery Lua v"..VERSION.." user_data_dir="..USER_DATA_DIR)
local ok,err=pcall(run_gallery)
if not ok then
    log_line("FATAL: "..tostring(err))
    print("TextPlus Style Gallery Lua error: "..tostring(err))
end
