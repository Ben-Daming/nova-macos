-- nova_raw_preedit -- 候选的 preedit 换回用户打的字母（nova-windows#9）。
--
-- 全拼、小鹤、微软、搜狗在 nova_quanpin.lua 里都换成了自然码内部编码（全拼 xing 是 xy），
-- 候选的 preedit 默认就是这段内部编码。Rime 用各候选的 preedit 拼出 composition 的 preedit，
-- 面板的普通列表（按 = 或 ↓ 打开时）和应用里的内嵌显示读的都是它，不换就会显示 xy。
--
-- nova_quanpin 每按一个键都发布 nova_qp_raw（打的字母）和 nova_qp_map（内部编码每个位置
-- 0..#输入 对应的打的字母位置，逗号分隔）。这里不认具体方案，只按这两个属性换：
-- 自然码不换算，两个属性为空，不换字，只截掉超出候选的部分；以后加的双拼方案只要走 nova_quanpin 就自动覆盖。
--
-- 没有候选时这里不会运行：显示由 nova-ui model.cc 处理，上屏由 nova_raw_keys、nova_tree_keys 处理。
-- 排在过滤器链最后，前面的过滤器看到的仍是内部编码。

local function parse_map(s)
    local m = {}
    for v in (s or ""):gmatch("[^,]+") do m[#m + 1] = tonumber(v) end
    return m
end

-- pre 是从 start 开始的内部编码，音节间可能夹着分隔符（空格、'），逐段换成打的字母。
-- 只换到 stop（候选的止）为止：整句候选的 preedit 会被套到较短的候选上（全拼 laid 的首选「来」
-- 只到 ll，preedit 却是 ll d），后面没盖住的输入 Rime 会自己补上，留着就显示成 lai dd。
-- 对不上（编码比映射长）时返回 nil，保留原样。
-- 没有 map（自然码）时只截断、不换字：自然码 lld 的「来」同样会显示成 ll dd。
local function rewrite(pre, start, stop, raw, map)
    local out, pos = {}, start
    for sep, code in pre:gmatch("([ ']*)([^ ']+)") do
        if pos >= stop then break end
        if map then
            local a, b = map[pos + 1], map[pos + #code + 1]
            if not a or not b then return nil end
            out[#out + 1] = sep .. raw:sub(a + 1, b)
        else
            out[#out + 1] = sep .. code
        end
        pos = pos + #code
    end
    return table.concat(out)
end

local function filter(input, env)
    local ctx = env.engine.context
    local raw = ctx:get_property("nova_qp_raw") or ""
    local map = parse_map(ctx:get_property("nova_qp_map"))
    local usable = raw ~= "" and #map == #ctx.input + 1
    for cand in input:iter() do
        local pre = cand.preedit or ""
        if usable then
            -- preedit 为空时 Rime 用这段输入代替，同样要换。
            if pre == "" then pre = ctx.input:sub(cand._start + 1, cand._end) end
            local p = rewrite(pre, cand._start, cand._end, raw, map)
            if p then cand.preedit = p end
            -- 原样回显输入的候选（没打完的音节：全拼 zho 是 v、be 是 b），文字也是内部编码，
            -- 空格会上屏 v。换成打的字母。
            local a, b = map[cand._start + 1], map[cand._end + 1]
            if a and b and cand.text == ctx.input:sub(cand._start + 1, cand._end) then
                local typed = raw:sub(a + 1, b)
                if typed ~= cand.text then
                    local c = ShadowCandidate(cand, cand.type, typed, cand.comment)
                    c.preedit = cand.preedit
                    cand = c
                end
            end
        elseif raw == "" and pre ~= "" then
            local p = rewrite(pre, cand._start, cand._end, nil, nil)
            if p and p ~= pre then cand.preedit = p end
        end
        yield(cand)
    end
end

return filter
