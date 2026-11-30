-- nova_pairs_filter -- 把单字组词（nova_pairs）学到的词排到第 2 位。
-- 整段输入正好是这个词的两个完整音节时才给（全拼 xingyu、双拼 xyyu）；首选已经是它时什么也不做。
-- 树（nova_tree）里放在第一个块的备选的第一位（数字 1），从输入开头到末尾，选它就是整段上屏，
-- 由 nova_tree_keys 的 commit_alternative 写进用户词库、记进 nova_picked。
-- 普通候选列表（翻页打开的列表、树没开时）里插在第 2 位。
-- 要在 nova_lm_filter 之后：它会重写树里的备选，不是橙、紫的块的备选都去掉。
local pairs_store = require("nova_pairs")

local MAX_LABELS = 9  -- 和 nova_sentences、nova_lm 一样，没有焦点时最多 9 个编号

local function split(s, sep)
    local parts = {}
    for part in (s .. sep):gmatch("(.-)" .. sep) do parts[#parts + 1] = part end
    return parts
end

-- 标记里 a（块的年龄）之前的部分。
local function head_of(flags)
    local at = flags:find("a", 1, true)
    return at and flags:sub(1, at - 1) or flags, at and flags:sub(at) or ""
end

-- 把 text 放进树：第一个块的第一个备选，范围是整段输入 [0, len)。
-- 返回新树；不用改（首选已是它、它已是第一个备选）或不该改（用户选过、移了焦点、打了辅助码、有改错行）时返回 nil。
local function inject(tree, len, text)
    if tree == "" or tree == "\n" then return nil end
    local lines = split(tree, "\n")
    local blocks, top = {}, {}
    for _, line in ipairs(lines) do
        local fields = split(line, "\t")
        if #fields < 5 then return nil end
        local head = head_of(fields[1])
        if head:sub(1, 1) == "1" or head:find("[ftx]") then return nil end
        top[#top + 1] = fields[5]:match("^[^\31]*")
        blocks[#blocks + 1] = fields
    end
    if table.concat(top) == text then return nil end
    local first = blocks[1]
    if first[6] and first[6]:match("^[^\31]*") == text then return nil end
    -- 别处已有的同一个词去掉，免得出现两次。
    for _, fields in ipairs(blocks) do
        for k = #fields, 6, -1 do
            if fields[k]:match("^[^\31]*") == text then table.remove(fields, k) end
        end
    end
    table.insert(first, 6, table.concat({ text, "", tostring(len), "0" }, "\31"))
    -- 编号超过 9 个时从后面的块去掉多出来的备选。
    local labels = 0
    for _, fields in ipairs(blocks) do
        if head_of(fields[1]):find("o", 1, true) or fields == first then labels = labels + #fields - 5 end
    end
    for i = #blocks, 1, -1 do
        local fields = blocks[i]
        while labels > MAX_LABELS and #fields > (i == 1 and 6 or 5) do
            table.remove(fields)
            labels = labels - 1
        end
    end
    for _, fields in ipairs(blocks) do
        local head, tail = head_of(fields[1])
        if #fields > 5 and not head:find("o", 1, true) then
            fields[1] = head .. "o" .. tail
        elseif #fields == 5 and head:find("o", 1, true) then
            fields[1] = (head:gsub("o", "")) .. tail
        end
    end
    local out = {}
    for i, fields in ipairs(blocks) do out[i] = table.concat(fields, "\t") end
    return table.concat(out, "\n")
end

local function func(input, env)
    local ctx = env.engine.context
    local seg = not ctx.composition:empty() and ctx.composition:back() or nil
    local text
    if seg and seg._start == 0 and seg._end == #ctx.input and seg:has_tag("abc") then
        text = pairs_store.lookup(ctx.input)
    end
    if not text then
        for cand in input:iter() do yield(cand) end
        return
    end
    local index = 0
    for cand in input:iter() do
        index = index + 1
        if index == 1 then
            yield(cand)
            if cand.text ~= text then
                local ok, tree = pcall(inject, ctx:get_property("nova_tree") or "", #ctx.input, text)
                if ok and tree then
                    ctx:set_property("nova_tree", tree)
                elseif not ok then
                    log.error("nova_pairs_filter: " .. tostring(tree))
                end
                local pair = Candidate("nova_pair", seg._start, seg._end, text, "")
                pair.preedit = cand.preedit
                yield(pair)
            end
        elseif cand.text ~= text then
            yield(cand)
        end
    end
end

return { func = func, _inject = inject }
