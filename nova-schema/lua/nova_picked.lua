-- nova_picked -- 用户改过、由 nova_tree_keys 写进用户词库的词（nova-macos#19）。
-- librime 的用户词库每次上屏都会记，普通上屏的「是」「那」也在里面，分不出哪些是用户特意选的。
-- 这里只记 nova_tree_keys 的 write_word 写进去的词（选过、并过、整段换过备选的，2 个字起），
-- 每行一个词，在用户目录下的 nova_picked.txt。nova_sentences 给文字在这里的块打 w 标记，
-- nova_lm_filter 不改它。Shift+Delete 删词时从这里删掉，见 nova_tree_keys 的 delete_word。
-- 文件读写照 nova_words：隔几秒重读，先写临时文件再改名。
local M = {}

local FILE = "nova_picked.txt"
local CHECK_SECONDS = 3
local MAX_ENTRIES = 5000  -- 超过时丢掉最早记的

local list, set = {}, {}  -- list 按记的先后，每记一次移到末尾
local content, checked

local function valid(text)
    local count = utf8.len(text)
    return count and count >= 2 and not text:find("[%c]")
end

local function path()
    return rime_api.get_user_data_dir() .. "/" .. FILE
end

local function load(force)
    local now = os.time()
    if not force and checked and now - checked < CHECK_SECONDS then return end
    checked = now
    local file = io.open(path(), "r")
    local data = file and file:read("a") or ""
    if file then file:close() end
    if data == content then return end
    content = data
    list, set = {}, {}
    for line in data:gmatch("[^\r\n]+") do
        if valid(line) and not set[line] then
            list[#list + 1] = line
            set[line] = true
        end
    end
end

local function save()
    while #list > MAX_ENTRIES do set[table.remove(list, 1)] = nil end
    local data = #list > 0 and table.concat(list, "\n") .. "\n" or ""
    -- 先写到旁边再改名，别的会话不会读到写了一半的文件。
    local temp = path() .. ".tmp"
    local file = io.open(temp, "w")
    if not file then return end
    file:write(data)
    file:close()
    if not os.rename(temp, path()) then os.remove(temp) return end
    content = data
end

local function drop(text)
    for i, word in ipairs(list) do
        if word == text then
            table.remove(list, i)
            return true
        end
    end
    return false
end

-- 记一个词，移到末尾。
function M.put(text)
    if not valid(text) then return end
    load(true)
    drop(text)
    list[#list + 1] = text
    set[text] = true
    save()
end

function M.has(text)
    load(false)
    return set[text] == true
end

-- 删掉这个词；没有就什么也不做。
function M.remove(text)
    load(true)
    if drop(text) then
        set[text] = nil
        save()
    end
end

return M
