-- nova_hotkeys -- 输入中改错用的按键，在设置面板里换。
-- 四个动作，每个从一小组预设里选一种：
--   letter   光标逐个字母移动        plain（←/→，默认）、alt（Option/Alt+←/→）、ctrl（Ctrl+←/→）、shift（Shift+←/→）
--   syllable 光标按音节跳            plain、alt、ctrl、shift；默认 alt 和 ctrl 都认（Mac 用 Option，Windows 用 Ctrl）
--   focus    换焦点词块（往后/往前） tab（Tab/Shift+Tab，默认）、shift、alt、ctrl、plain
--   resize   伸缩焦点块（让出/并进） brackets（[ ]，默认）、comma（, .）、shift
-- 前端（Mac NovaSettings.swift、Windows NovaOptions.h）把选中的预设设成 Rime 选项 kb_<动作>_<预设>，
-- 同一动作的其余预设设成假；一个都没设时用默认。两个动作不会选到同一组键，前端负责；万一撞了，按上面的顺序先到先得。
-- nova_quanpin（全拼、别家双拼的拼音光标）和 nova_tree_keys 都用这里判断按的是哪个动作。

local LEFT, RIGHT = 0xff51, 0xff53
local TAB, ISO_LEFT_TAB = 0xff09, 0xfe20
local COMMA, PERIOD, BRACKET_LEFT, BRACKET_RIGHT = 0x2c, 0x2e, 0x5b, 0x5d

local ORDER = { "letter", "syllable", "focus", "resize" }
local PRESETS = {
    letter = { "plain", "alt", "ctrl", "shift" },
    syllable = { "plain", "alt", "ctrl", "shift" },
    focus = { "tab", "shift", "alt", "ctrl", "plain" },
    resize = { "brackets", "comma", "shift" },
}
local DEFAULT = {
    letter = { plain = true },
    syllable = { alt = true, ctrl = true },
    focus = { tab = true },
    resize = { brackets = true },
}

-- 按键属于哪组键（plain shift alt ctrl tab brackets comma），以及方向：往左/往前/让出是 -1。
local function key_class(key)
    local code = key.keycode
    local shift, alt, ctrl = key:shift(), key:alt(), key:ctrl()
    if code == LEFT or code == RIGHT then
        local step = code == LEFT and -1 or 1
        local count = (shift and 1 or 0) + (alt and 1 or 0) + (ctrl and 1 or 0)
        if count == 0 then return "plain", step end
        if count > 1 then return nil end
        return shift and "shift" or alt and "alt" or "ctrl", step
    end
    if code == TAB or code == ISO_LEFT_TAB then
        if alt or ctrl then return nil end
        return "tab", (shift or code == ISO_LEFT_TAB) and -1 or 1
    end
    if shift or alt or ctrl then return nil end
    if code == BRACKET_LEFT or code == BRACKET_RIGHT then return "brackets", code == BRACKET_LEFT and -1 or 1 end
    if code == COMMA or code == PERIOD then return "comma", code == COMMA and -1 or 1 end
    return nil
end

local function assigned(ctx, action, class)
    local any = false
    for _, preset in ipairs(PRESETS[action]) do
        if ctx:get_option("kb_" .. action .. "_" .. preset) then
            if preset == class then return true end
            any = true
        end
    end
    return not any and DEFAULT[action][class] == true
end

-- 返回 动作, 方向, 键组。键组是上面几组之一、但没分给任何动作时，动作为 nil。
local function action(key, ctx)
    local class, step = key_class(key)
    if not class then return nil end
    for _, name in ipairs(ORDER) do
        if assigned(ctx, name, class) then return name, step, class end
    end
    return nil, step, class
end

return { action = action }
