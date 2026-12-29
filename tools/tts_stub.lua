-- Minimal TTS API stubs so Global.lua can load under Lua 5.2.
local M = {}

local function noop() end
local function empty() return {} end

local uiState = {}

UI = {
    setXml = function(xml) M.lastXml = xml end,
    setAttribute = function(id, attr, value)
        uiState[id] = uiState[id] or {}
        uiState[id][attr] = value
    end,
    setValue = function(id, value)
        uiState[id] = uiState[id] or {}
        uiState[id].value = value
        uiState[id].text = value
    end,
    getAttribute = function(id, attr)
        local row = uiState[id]
        if not row then return '' end
        return row[attr] or ''
    end,
    getValue = function(id)
        local row = uiState[id]
        return row and (row.value or row.text) or ''
    end,
    show = noop, hide = noop,
}

Wait = {
    time = function(fn, t, rep) return 0 end,
    frames = function(fn, n) return 0 end,
    condition = function(fn, cond, timeout, timeout_fn) end,
    stop = noop,
    stopAll = noop,
}

Timer = { create = noop, destroy = noop }

Player = setmetatable({}, {
    __index = function(_, color)
        return {
            color = color,
            seated = false,
            host = false,
            steam_name = color,
            getHandObjects = function() return {} end,
            getHandCount = function() return 0 end,
            removeHandObject = noop,
        }
    end,
})

function getAllObjects() return {} end
function getObjectFromGUID(guid) return nil end
function getSeatedPlayers() return {} end
function printToAll(msg, color) end
function printToColor(msg, color, rgb) end
function broadcastToAll(msg, color) end
function broadcastToColor(msg, color, rgb) end
function log(msg) end
function copy(t)
    if type(t) ~= 'table' then return t end
    local n = {}
    for k, v in pairs(t) do n[k] = v end
    return n
end

JSON = {
    encode = function(v) return tostring(v) end,
    decode = function(s) return {} end,
}

Notes = { setNotes = noop, getNotes = function() return '' end }
MusicPlayer = { stop = noop, setCurrentAudioclip = noop }
Physics = { cast = function() return {} end }
Turns = { enable = false, type = 0, order = {}, reverse_order = false, skip_empty_hands = false, disable_interactions = false, pass_turns = true }
Global = { setVar = noop, getVar = function() return nil end }
Lighting = { setAmbientIntensity = noop }
Clock = { paused = true }
RPGFigurine = nil
DynWrapper = nil
WebRequest = { get = noop, post = noop }
startLuaCoroutine = function(_, fn) if fn then fn() end return 1 end
os.time = os.time

M.uiState = uiState
return M
