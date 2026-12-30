-- Ctrl+t 候选词置顶 / 取消置顶（零外部依赖单文件版）
-- 特性：
--   1. 按 schema_id 严格隔离（微软双拼 / 小鹤双拼 / 白霜全拼互不串台）
--   2. 使用纯文本 TSV 文件（用户目录/pin_word_records.txt）持久化，绝不写入或执行 Lua 代码
--   3. 模块级共享内存表，processor / translator / filter 实时同步，无需重新部署即可生效
--   4. 无置顶词时 filter 零开销直通；有置顶词时保留原生候选并透传剩余全部候选（不截断）
--
-- TSV 行格式：
--   schema_id<Tab>code<Tab>word1<Tab>word2...

local STORE = {}
local LOADED = false

local function get_record_path()
    local user_dir = rime_api.get_user_data_dir() or ""
    if user_dir == "" then
        return nil
    end
    return user_dir .. "/pin_word_records.txt"
end

local function sanitize(str)
    if not str then
        return ""
    end
    return (str:gsub("[\t\r\n]", ""))
end

local function find_index(list, target)
    if not list then
        return nil
    end
    for i = 1, #list do
        if list[i] == target then
            return i
        end
    end
    return nil
end

local function load_store(force)
    if LOADED and not force then
        return
    end
    STORE = {}
    LOADED = true

    local path = get_record_path()
    if not path then
        return
    end

    local f = io.open(path, "r")
    if not f then
        return
    end

    for line in f:lines() do
        line = line:gsub("\r$", "")
        if line ~= "" and line:sub(1, 1) ~= "#" then
            local fields = {}
            for field in (line .. "\t"):gmatch("([^\t]*)\t") do
                table.insert(fields, field)
            end
            local schema_id = fields[1]
            local code = fields[2]
            if schema_id and schema_id ~= "" and code and code ~= "" and #fields >= 3 then
                if not STORE[schema_id] then
                    STORE[schema_id] = {}
                end
                local words = STORE[schema_id][code] or {}
                for i = 3, #fields do
                    local w = fields[i]
                    if w ~= "" and not find_index(words, w) then
                        table.insert(words, w)
                    end
                end
                if #words > 0 then
                    STORE[schema_id][code] = words
                end
            end
        end
    end
    f:close()
end

local function save_store()
    local path = get_record_path()
    if not path then
        return false
    end

    local lines = {
        "# rime-pure Ctrl+t 候选词置顶记录（纯文本 TSV，按 schema_id 隔离，请勿提交到 Git）\n",
        "# 格式：schema_id<Tab>code<Tab>word1<Tab>word2...\n",
    }

    local schemas = {}
    for schema_id in pairs(STORE) do
        table.insert(schemas, schema_id)
    end
    table.sort(schemas)

    for _, schema_id in ipairs(schemas) do
        local schema_map = STORE[schema_id]
        local codes = {}
        for code in pairs(schema_map) do
            table.insert(codes, code)
        end
        table.sort(codes)

        for _, code in ipairs(codes) do
            local words = schema_map[code]
            if words and #words > 0 then
                table.insert(lines, schema_id .. "\t" .. code .. "\t" .. table.concat(words, "\t") .. "\n")
            end
        end
    end

    local content = table.concat(lines)
    local tmp_path = path .. ".tmp"
    local f = io.open(tmp_path, "w")
    if not f then
        return false
    end

    local ok = f:write(content)
    local closed = f:close()
    if not ok or not closed then
        os.remove(tmp_path)
        return false
    end

    -- 先尝试原子替换（POSIX 直接覆盖；Windows 若目标已存在则先删后重命名）
    local renamed = os.rename(tmp_path, path)
    if not renamed then
        os.remove(path)
        renamed = os.rename(tmp_path, path)
        if not renamed then
            os.remove(tmp_path)
            return false
        end
    end

    return true
end

local function get_pinned_list(schema_id, code)
    local schema_map = STORE[schema_id]
    if not schema_map then
        return nil
    end
    return schema_map[code]
end

local function init_env(env)
    load_store(false)
    local config = env.engine.schema.config
    env.schema_id = sanitize(config:get_string("schema/schema_id") or "")
    env.word_quality = config:get_int("pin_word/word_quality") or 999
    local mark = config:get_string("pin_word/comment_mark")
    if mark == nil then
        mark = " ᵀᴼᴾ"
    end
    env.comment_mark = mark
    local limit = config:get_int("pin_word/scan_limit") or 150
    env.scan_limit = limit > 0 and limit or 150
    env.pin_cand_key = config:get_string("key_binder/pin_cand") or "Control+t"
    env.unpin_cand_key = config:get_string("key_binder/unpin_cand") or "Control+t"
    env.aux_trigger = config:get_string("key_binder/search") or "`"
end

local P = {}
local T = {}
local F = {}

function P.init(env)
    init_env(env)
end

function P.func(key, env)
    if key:release() then
        return 2
    end

    local context = env.engine.context
    if not context:has_menu() then
        return 2
    end

    local repr = key:repr()
    local is_pin = (repr == env.pin_cand_key)
    local is_unpin = (repr == env.unpin_cand_key)
    if not is_pin and not is_unpin then
        return 2
    end

    local cand = context:get_selected_candidate()
    if not cand then
        return 2
    end

    local code = sanitize(context.input or ""):gsub("^%s+", ""):gsub("%s+$", "")
    if code == "" then
        return 2
    end
    -- 含墨奇辅助码引导符的临时筛选串不写入置顶表
    if env.aux_trigger ~= "" and code:find(env.aux_trigger, 1, true) then
        return 2
    end

    local word = sanitize(cand.text or "")
    if word == "" then
        return 2
    end

    local schema_id = env.schema_id
    if not schema_id or schema_id == "" or schema_id:sub(1, 1) == "#" then
        return 2
    end
    if not STORE[schema_id] then
        STORE[schema_id] = {}
    end
    local words = STORE[schema_id][code]
    local idx = find_index(words, word)
    local changed = false

    if is_pin and is_unpin then
        -- 同键切换：已置顶则取消，未置顶则追加置顶
        if idx then
            table.remove(words, idx)
            changed = true
        else
            if not words then
                words = {}
                STORE[schema_id][code] = words
            end
            table.insert(words, word)
            changed = true
        end
    elseif is_pin then
        if not idx then
            if not words then
                words = {}
                STORE[schema_id][code] = words
            end
            table.insert(words, word)
            changed = true
        end
    elseif is_unpin then
        if idx then
            table.remove(words, idx)
            changed = true
        end
    end

    if words and #words == 0 then
        STORE[schema_id][code] = nil
    end

    if changed then
        save_store()
        context:refresh_non_confirmed_composition()
    end

    return 1
end

function T.init(env)
    init_env(env)
end

function T.func(input, seg, env)
    if not seg:has_tag("abc") then
        return
    end
    local list = get_pinned_list(env.schema_id, input)
    if not list or #list == 0 then
        return
    end

    for i = 1, #list do
        local cand = Candidate("pin_word", seg.start, seg._end, list[i], env.comment_mark)
        cand.quality = env.word_quality - (i - 1) * 0.001
        yield(cand)
    end
end

function F.init(env)
    init_env(env)
end

local function append_mark(comment, mark)
    if mark == "" then
        return comment or ""
    end
    if not comment or comment == "" then
        return mark
    end
    if comment:sub(-#mark) == mark then
        return comment
    end
    return comment .. mark
end

function F.func(input, env)
    local raw_input = env.engine.context.input or ""
    local list = get_pinned_list(env.schema_id, raw_input)
    if not list or #list == 0 then
        for cand in input:iter() do
            yield(cand)
        end
        return
    end

    local rank_map = {}
    for i = 1, #list do
        rank_map[list[i]] = i
    end

    local pin_map = {}
    local other_cands = {}
    local scanned = 0
    local limit = env.scan_limit
    local mark = env.comment_mark

    for cand in input:iter() do
        scanned = scanned + 1
        local text = cand.text
        if rank_map[text] then
            local existing = pin_map[text]
            -- 优先保留原翻译器候选（兼顾用户词典调频），否则保留 pin_word 补出的候选
            if not existing or (existing.type == "pin_word" and cand.type ~= "pin_word") then
                cand.comment = append_mark(cand.comment, mark)
                pin_map[text] = cand
            end
        else
            table.insert(other_cands, cand)
        end
        if scanned >= limit then
            break
        end
    end

    for i = 1, #list do
        local pinned_cand = pin_map[list[i]]
        if pinned_cand then
            yield(pinned_cand)
        end
    end

    for i = 1, #other_cands do
        yield(other_cands[i])
    end

    -- 继续透传 scan_limit 之后的剩余候选，绝不截断
    for cand in input:iter() do
        yield(cand)
    end
end

return {
    processor = { init = P.init, func = P.func },
    translator = { init = T.init, func = T.func },
    filter = { init = F.init, func = F.func },
}
