-- Reads what the player can see into plain tables. Writes nothing to the game, never reads
-- deck order, and masks anything face down.
local M = {}

local SCHEMA = 1
local MAX_DEPTH = 5

-- Converts Talisman Big / OmegaNum tables and non-finite numbers into JSON-safe values.
local function unwrap_number(value)
  local kind = type(value)
  if kind == "number" then
    if value ~= value or value == math.huge or value == -math.huge then return "naneinf" end
    return value
  end
  if kind == "table" then
    local is_big = type(value.to_number) == "function"
      or (type(to_number) == "function" and (value.array ~= nil or (value.m ~= nil and value.e ~= nil)))
    if is_big then
      local ok, num = pcall(function()
        if type(value.to_number) == "function" then return value:to_number() end
        return to_number(value)
      end)
      if ok and type(num) == "number" then
        if num ~= num or num == math.huge or num == -math.huge then return "naneinf" end
        return num
      end
      return "naneinf"
    end
  end
  return nil
end

-- Copies ability values, dropping functions, userdata and cycles.
local function sanitize(value, seen, depth)
  local num = unwrap_number(value)
  if num ~= nil then return num end
  local kind = type(value)
  if kind == "string" or kind == "boolean" then return value end
  if kind ~= "table" or seen[value] or depth > MAX_DEPTH then return nil end
  seen[value] = true
  local out = {}
  for k, v in pairs(value) do
    if type(k) == "string" or type(k) == "number" then
      local clean = sanitize(v, seen, depth + 1)
      if clean ~= nil then out[k] = clean end
    end
  end
  seen[value] = nil
  return out
end

-- Other mods (including Talisman / Cryptid) can put BigNum tables or anything in these fields.
local function number_or(value, default)
  local num = unwrap_number(value)
  if num == "naneinf" then return "naneinf" end
  if type(num) == "number" then return num end
  return default
end

local function edition_key(card)
  return card.edition and card.edition.key or nil
end

local function hand_card(card)
  if card.facing == "back" then
    return { id = card.sort_id, hidden = true }
  end
  local center = card.config and card.config.center
  local ability = card.ability or {}
  local perma_x = number_or(ability.perma_x_mult, 0)
  local perma_x_out = (perma_x == "naneinf" or (type(perma_x) == "number" and perma_x > 0)) and perma_x or 1
  return {
    id = card.sort_id,
    rank = number_or(card.base and card.base.id, 0),
    suit = card.base and card.base.suit or "",
    enh = center and center.set == "Enhanced" and center.key or nil,
    ed = edition_key(card),
    seal = card.seal,
    perma = {
      bonus = number_or(ability.perma_bonus, 0),
      mult = number_or(ability.perma_mult, 0),
      x_mult = perma_x_out,
    },
    debuff = card.debuff and true or false,
    forced = ability.forced_selection and true or false,
    hidden = false,
  }
end

local function joker_card(card)
  if card.facing == "back" then
    return { id = card.sort_id, hidden = true }
  end
  local center = card.config and card.config.center or {}
  return {
    id = card.sort_id,
    key = center.key,
    rarity = center.rarity,
    ed = edition_key(card),
    debuff = card.debuff and true or false,
    hidden = false,
    sell = number_or(card.sell_cost, 0),
    ab = sanitize(card.ability or {}, {}, 1),
  }
end

local function map(cards, fn)
  local out = {}
  for i, card in ipairs(cards or {}) do out[i] = fn(card) end
  return out
end

local function levels()
  local out = {}
  for name, h in pairs(G.GAME.hands or {}) do
    out[name] = {
      level = number_or(h.level, 1),
      chips = number_or(h.chips, 0),
      mult = number_or(h.mult, 1),
      l_chips = number_or(h.l_chips, 0),
      l_mult = number_or(h.l_mult, 0),
      played = number_or(h.played, 0),
      played_round = number_or(h.played_this_round, 0),
      visible = h.visible and true or false,
    }
  end
  return out
end

local function vouchers()
  local out = {}
  for key, used in pairs(G.GAME.used_vouchers or {}) do
    if used then out[#out + 1] = key end
  end
  table.sort(out)
  return out
end

local function sort_text(value)
  return value or ""
end

-- Counts the remaining deck into groups, which is what the game's deck view shows. Grouping and
-- sorting mean no order survives. Nothing else may read individual deck cards.
local function deck_contents()
  local groups, by_key = {}, {}
  for _, card in ipairs(G.deck and G.deck.cards or {}) do
    local center = card.config and card.config.center
    local rank = number_or(card.base and card.base.id, 0)
    local suit = card.base and card.base.suit or ""
    local enh = center and center.set == "Enhanced" and center.key or nil
    local ed = edition_key(card)
    local seal = card.seal
    local key = table.concat({ rank, suit, sort_text(enh), sort_text(ed), sort_text(seal) }, "|")
    local group = by_key[key]
    if not group then
      group = { rank = rank, suit = suit, enh = enh, ed = ed, seal = seal, count = 0 }
      by_key[key] = group
      groups[#groups + 1] = group
    end
    group.count = group.count + 1
  end
  table.sort(groups, function(a, b)
    if a.rank ~= b.rank then return a.rank < b.rank end
    if a.suit ~= b.suit then return a.suit < b.suit end
    if sort_text(a.enh) ~= sort_text(b.enh) then return sort_text(a.enh) < sort_text(b.enh) end
    if sort_text(a.ed) ~= sort_text(b.ed) then return sort_text(a.ed) < sort_text(b.ed) end
    return sort_text(a.seal) < sort_text(b.seal)
  end)
  return groups
end

local function in_lobby()
  return (PVP and PVP.LOBBY and PVP.LOBBY.code ~= nil) and true or false
end

function M.build()
  local game = G.GAME
  local round = game.current_round or {}
  local idol = round.idol_card or {}
  local ancient = round.ancient_card or {}
  local castle = round.castle_card or {}
  local mail = round.mail_card or {}
  local usage = game.consumeable_usage_total or {}
  local blind = game.blind or {}
  local blind_config = blind.config and blind.config.blind or {}
  local modifiers = game.modifiers or {}
  local back_effect = game.selected_back and game.selected_back.effect or {}
  local back = back_effect.center or {}
  local back_cfg = back_effect.config or back.config or {}
  local base_key = back.base_key or back.original_key or back_cfg.base_back or back.key or ""
  local is_plasma = (base_key == "b_plasma") or (back_cfg.plasma == true) or (back.name == "Plasma Deck")
  local back_traits = {
    plasma = is_plasma,
    green_eco = (base_key == "b_green") or (type(back_cfg.extra_hand_bonus) == "number" and back_cfg.extra_hand_bonus > 0) or (modifiers.no_interest == true),
    tight_hands = (base_key == "b_black") or (type(back_cfg.hands) == "number" and back_cfg.hands < 0),
    big_hand = (base_key == "b_painted") or (type(back_cfg.hand_size) == "number" and back_cfg.hand_size > 0),
    telescope = (base_key == "b_nebula") or (game.used_vouchers and game.used_vouchers.v_telescope == true) or false,
    ghost = (base_key == "b_ghost") or (type(back_cfg.spectral_rate) == "number" and back_cfg.spectral_rate > 0),
    base_key = base_key,
  }
  return {
    schema = SCHEMA,
    hand = map(G.hand and G.hand.cards, hand_card),
    jokers = map(G.jokers and G.jokers.cards, joker_card),
    levels = levels(),
    blind = {
      key = blind_config.key or "",
      disabled = blind.disabled and true or false,
      target = number_or(blind.chips, 0),
    },
    round = {
      hands_left = number_or(round.hands_left, 0),
      discards_left = number_or(round.discards_left, 0),
      dollars = number_or(game.dollars, 0),
      chips = number_or(game.chips, 0),
      idol = { rank = number_or(idol.id, 0), suit = idol.suit or "" },
      ancient_suit = ancient.suit or "",
      castle_suit = castle.suit or "",
      mail_rank = number_or(mail.id, 0),
      discards_used = number_or(round.discards_used, 0),
      discard_cost = number_or(modifiers.discard_cost, 0),
      chips_cap = modifiers.chips_cap and true or false,
      hands_played = number_or(game.hands_played, 0),
      round_hands = number_or(round.hands_played, 0),
      tarot_used = number_or(usage.tarot, 0),
      most_played = round.most_played_poker_hand or "",
    },
    deck = {
      back = is_plasma and "b_plasma" or (back.key or ""),
      back_traits = back_traits,
      -- Lengths only. These counts are visible to the player, and no card is read.
      remaining = G.deck and #G.deck.cards or 0,
      total = G.playing_cards and #G.playing_cards or 0,
      starting = game.starting_deck_size or 0,
      contents = deck_contents(),
    },
    vouchers = vouchers(),
    consumables = map(G.consumeables and G.consumeables.cards, function(card)
      return { key = card.config and card.config.center and card.config.center.key or "" }
    end),
    lobby = in_lobby(),
    options = MQOL.settings.options(),
  }
end

-- Highlighted card ids, in the order they sit in hand, which is the order they would play.
function M.selected_ids()
  local chosen = {}
  for _, card in ipairs(G.hand and G.hand.highlighted or {}) do chosen[card] = true end
  local ids = {}
  for _, card in ipairs(G.hand and G.hand.cards or {}) do
    if chosen[card] then ids[#ids + 1] = card.sort_id end
  end
  return ids
end

return M
