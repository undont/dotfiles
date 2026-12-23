-- matching a search the way fzf's --exact does: every word has to appear, in any
-- order. !word excludes, ^word and word$ match at the start and the end, and case
-- only counts for a word with a capital

local M = {}

---@class search.Term
---@field text string
---@field excluded boolean
---@field at_start boolean
---@field at_end boolean
---@field any_case boolean

---@param word string
---@return search.Term? nil for an operator with nothing after it yet
local function parse_word(word)
    local excluded, at_start, text, at_end = word:match("^(!?)(%^?)(.-)(%$?)$")
    if text == "" then
        return nil
    end
    return {
        text = text,
        excluded = excluded ~= "",
        at_start = at_start ~= "",
        at_end = at_end ~= "",
        any_case = not text:find("%u"),
    }
end

---@param query string
---@return search.Term[]
function M.parse(query)
    local terms = {}
    for word in query:gmatch("%S+") do
        table.insert(terms, parse_word(word))
    end
    return terms
end

-- the query as one term, spaces and all
---@param query string
---@return search.Term[]
function M.literal(query)
    return { { text = query:lower(), excluded = false, at_start = false, at_end = false, any_case = true } }
end

---@param term search.Term
---@param text string
---@return boolean
local function is_in(term, text)
    if term.any_case then
        text = text:lower()
    end
    if term.at_start and term.at_end then
        return text == term.text
    elseif term.at_start then
        return text:sub(1, #term.text) == term.text
    elseif term.at_end then
        return text:sub(-#term.text) == term.text
    end
    return text:find(term.text, 1, true) ~= nil
end

---@param terms search.Term[]
---@param text string
---@param host? string a row's, which any word can match too
---@return boolean
function M.matches(terms, text, host)
    for _, term in ipairs(terms) do
        local found = is_in(term, text) or host ~= nil and is_in(term, host)
        if found == term.excluded then
            return false
        end
    end
    return true
end

---@param term search.Term
---@param text string
---@return boolean
local function starts_a_word(term, text)
    if term.any_case then
        text = text:lower()
    end
    local from = text:find(term.text, 1, true)
    while from do
        if not text:sub(from - 1, from - 1):find("%w") or from == 1 then
            return true
        end
        from = text:find(term.text, from + 1, true)
    end
    return false
end

-- how well a match fits, lower first: each word at the start of the name, at the
-- start of any word, or inside one
---@param terms search.Term[]
---@param name string
---@param text string
---@return integer
local function rank(terms, name, text)
    local total = 0
    for _, term in ipairs(terms) do
        local lowered = term.any_case and name:lower() or name
        if term.excluded or lowered:sub(1, #term.text) == term.text then
            total = total + 1
        elseif starts_a_word(term, text) then
            total = total + 2
        else
            total = total + 3
        end
    end
    return total
end

-- the best matches first, and equal ones in the order they came in
---@generic T: { text: string, name?: string }
---@param terms search.Term[]
---@param items T[]
---@return T[]
function M.ranked(terms, items)
    local entries = {}
    for i, item in ipairs(items) do
        entries[i] = { item = item, index = i, rank = rank(terms, item.name or item.text, item.text) }
    end
    table.sort(entries, function(a, b)
        if a.rank ~= b.rank then
            return a.rank < b.rank
        end
        return a.index < b.index
    end)
    local sorted = {}
    for i, entry in ipairs(entries) do
        sorted[i] = entry.item
    end
    return sorted
end

return M
