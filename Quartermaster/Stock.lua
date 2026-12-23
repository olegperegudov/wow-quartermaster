-- Quartermaster/Stock.lua — what to keep and what is short (player report 26.11.2026: "I want 20 iron ore, I have 11, the button
-- offers to buy 9, exactly enough to make it 20"). No frames here: the panel and the tests read these.
local ADDON, NS = ...
local Stock = {}

-- items: { { id = 12345, keep = 10 }, ... }; count(id) -> how many the character has.
-- Returns one row per item, in the player's order: id, keep, have, buy (0 when there are enough), and how many are short.
function Stock.Rows(items, count)
    local rows, short = {}, 0
    for _, it in ipairs(items) do
        local have = count(it.id)
        local buy = math.max(0, it.keep - have)
        if buy > 0 then short = short + 1 end
        rows[#rows + 1] = { id = it.id, keep = it.keep, have = have, buy = buy }
    end
    return rows, short
end

-- the Auctionator list: exact names with the count to buy, short items only
function Stock.Terms(rows, name)
    local terms = {}
    for _, r in ipairs(rows) do
        local n = r.buy > 0 and name(r.id)
        if n then terms[#terms + 1] = { n, r.buy } end
    end
    return terms
end

-- Balance at the bank (player report 27.11.2026: "the extra goes to the bank, what is missing comes out of it, if there is any").
-- slots: every bag and bank slot, { bag, slot, bank = true|nil, id = itemID|nil, count, locked, max = stack size }.
-- Returns the next single move { from = slot, to = slot, n }, "wait" while a slot involved is locked, "full" when
-- there is no room, or nil when every listed item sits at its keep in the bags. One move at a time: the game moves
-- items through the cursor and locks both slots until the server answers (Baganator FromBagsToBags does the same).
function Stock.Move(items, slots)
    local function Room(id, inBank, n)
        local empty
        for _, s in ipairs(slots) do
            if (s.bank or false) == inBank then
                if s.id == id and s.count + n <= s.max then return s end
                if not s.id and not empty then empty = s end
            end
        end
        return empty
    end
    for _, it in ipairs(items) do
        local bags, bank = 0, 0
        for _, s in ipairs(slots) do
            if s.id == it.id then if s.bank then bank = bank + s.count else bags = bags + s.count end end
        end
        local fromBank = bags < it.keep and bank > 0
        local want = fromBank and math.min(it.keep - bags, bank) or math.max(0, bags - it.keep)
        if want > 0 then
            for _, s in ipairs(slots) do
                if s.id == it.id and (s.bank or false) == fromBank then
                    if s.locked then return "wait" end
                    local n = math.min(want, s.count)
                    local to = Room(it.id, not fromBank, n)
                    if not to then return "full" end
                    if to.locked then return "wait" end
                    return { from = s, to = to, n = n }
                end
            end
        end
    end
end

NS.Stock = Stock
