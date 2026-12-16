-- Tarot simulator: evaluates official Tarot cards in consumable slots via pruned
-- synchronous calls to MQOL.bridge.score() when current play cannot safely win.

local M = {}

local MAX_SIMULATIONS = 14

local RANK_NAMES = {
	[2] = "2", [3] = "3", [4] = "4", [5] = "5", [6] = "6",
	[7] = "7", [8] = "8", [9] = "9", [10] = "10",
	[11] = "J", [12] = "Q", [13] = "K", [14] = "A",
}

local function T(key, ...)
	return MQOL.i18n.t(key, ...)
end

local OFFICIAL_TAROTS = {
	c_justice    = { kind = "enhance_play", enh = "m_glass", max = 1, name_key = "tarot.c_justice" },
	c_empress    = { kind = "enhance_play", enh = "m_mult",  max = 2, name_key = "tarot.c_empress" },
	c_heirophant = { kind = "enhance_play", enh = "m_bonus", max = 2, name_key = "tarot.c_heirophant" },
	c_magician   = { kind = "enhance_play", enh = "m_lucky", max = 2, name_key = "tarot.c_magician" },
	c_lovers     = { kind = "enhance_play", enh = "m_wild",  max = 1, name_key = "tarot.c_lovers" },
	c_chariot    = { kind = "enhance_held", enh = "m_steel", max = 1, name_key = "tarot.c_chariot" },
	c_tower      = { kind = "stone_fill",   enh = "m_stone", max = 1, name_key = "tarot.c_tower" },
	c_star       = { kind = "suit", suit = "Diamonds", max = 3, name_key = "tarot.c_star" },
	c_moon       = { kind = "suit", suit = "Clubs",    max = 3, name_key = "tarot.c_moon" },
	c_sun        = { kind = "suit", suit = "Hearts",   max = 3, name_key = "tarot.c_sun" },
	c_world      = { kind = "suit", suit = "Spades",   max = 3, name_key = "tarot.c_world" },
	c_strength   = { kind = "strength", max = 2, name_key = "tarot.c_strength" },
	c_death      = { kind = "death",    max = 2, name_key = "tarot.c_death" },
	c_hermit     = { kind = "economy",  name_key = "tarot.c_hermit" },
	c_temperance = { kind = "economy",  name_key = "tarot.c_temperance" },
}

local function card_label(card)
	if not card or card.hidden then return "?" end
	if card.enh == "m_stone" then return T("card.stone") end
	local r = RANK_NAMES[card.rank] or tostring(card.rank or "?")
	local suit_key = "suit.short." .. tostring(card.suit)
	if not MQOL.i18n.has(suit_key) then return r end
	return T("card.label", r, T(suit_key))
end

local function clone_card(card)
	local copy = {}
	for k, v in pairs(card) do
		copy[k] = v
	end
	if type(card.perma) == "table" then
		copy.perma = {
			bonus = card.perma.bonus or 0,
			mult = card.perma.mult or 0,
			x_mult = card.perma.x_mult or 1,
		}
	end
	return copy
end

-- Creates a lightweight snapshot copy with mutated hand cards by id.
local function snapshot_with_mutations(snapshot, mutations_by_id)
	local new_hand = {}
	for i, card in ipairs(snapshot.hand or {}) do
		local mut = mutations_by_id[card.id]
		if mut then
			local c = clone_card(card)
			for k, v in pairs(mut) do
				if k ~= "__clear" then c[k] = v end
			end
			-- pairs() skips nil, so fields a mutation must remove are listed in __clear.
			for _, field in ipairs(mut.__clear or {}) do
				c[field] = nil
			end
			new_hand[i] = c
		else
			new_hand[i] = card
		end
	end

	return {
		schema = snapshot.schema,
		hand = new_hand,
		jokers = snapshot.jokers,
		levels = snapshot.levels,
		blind = snapshot.blind,
		round = snapshot.round,
		deck = snapshot.deck,
		vouchers = snapshot.vouchers,
		consumables = snapshot.consumables,
		lobby = snapshot.lobby,
		options = { objective = "score", discards = false, seeded = false },
	}
end

local function has_joker(jokers, key)
	for _, j in ipairs(jokers or {}) do
		if not j.hidden and not j.debuff and j.key == key then
			return true
		end
	end
	return false
end

-- Heuristic value of a card when scored in play (for picking best enhancement targets).
local function play_target_priority(card, jokers)
	if not card or card.hidden or card.debuff then return -100 end
	local p = (card.rank or 0) * 0.2
	if card.seal == "Red" then p = p + 6.0 end
	if card.ed == "e_polychrome" then p = p + 5.0
	elseif card.ed == "e_holo" then p = p + 3.0
	elseif card.ed == "e_foil" then p = p + 2.0 end

	-- Avoid overwriting already strong enhancements.
	if card.enh == "m_glass" then p = p - 8.0
	elseif card.enh == "m_steel" then p = p - 4.0
	elseif card.enh ~= nil then p = p - 1.5 end

	local is_face = (card.rank == 11 or card.rank == 12 or card.rank == 13)
	if is_face and (has_joker(jokers, "j_sock_and_buskin") or has_joker(jokers, "j_triboulet") or has_joker(jokers, "j_photograph")) then
		p = p + 3.5
	end
	if card.rank and card.rank >= 2 and card.rank <= 5 and has_joker(jokers, "j_hack") then
		p = p + 3.5
	end
	return p
end

-- Heuristic value of a card kept in hand (for Chariot / Steel).
local function held_target_priority(card, jokers)
	if not card or card.hidden or card.debuff then return -100 end
	if card.enh == "m_steel" then return -50 end
	local p = 1.0
	if card.seal == "Red" then p = p + 6.0 end
	if card.seal == "Blue" then p = p + 1.5 end
	if card.rank == 13 and has_joker(jokers, "j_baron") then p = p + 5.0 end
	if card.rank == 12 and has_joker(jokers, "j_shoot_the_moon") then p = p + 2.0 end
	if card.enh ~= nil then p = p - 2.0 end
	return p
end

-- Build simulation candidate for Hermit / Temperance when Bull or Bootstraps is active.
local function build_economy_sim(spec, snapshot, best_play)
	if not best_play or #best_play == 0 then return nil end
	if not has_joker(snapshot.jokers, "j_bull") and not has_joker(snapshot.jokers, "j_bootstraps") then
		return nil
	end
	local round = snapshot.round or {}
	local cur_dollars = round.dollars or 0
	local gain = 0
	if spec.key == "c_hermit" then
		gain = math.min(20, math.max(0, math.floor(cur_dollars)))
	elseif spec.key == "c_temperance" then
		local total_sell = 0
		for _, j in ipairs(snapshot.jokers or {}) do
			total_sell = total_sell + (j.sell or 0)
		end
		gain = math.min(50, math.max(0, total_sell))
	end
	if gain <= 0 then return nil end

	local new_round = {}
	for k, v in pairs(round) do new_round[k] = v end
	new_round.dollars = cur_dollars + gain

	return {
		key = spec.key,
		name = T(spec.name_key),
		targets = {},
		target_labels = "",
		summary_override = T("tarot.use_now", T(spec.name_key), gain),
		play = best_play,
		snapshot = {
			schema = snapshot.schema,
			hand = snapshot.hand,
			jokers = snapshot.jokers,
			levels = snapshot.levels,
			blind = snapshot.blind,
			round = new_round,
			deck = snapshot.deck,
			vouchers = snapshot.vouchers,
			consumables = snapshot.consumables,
			lobby = snapshot.lobby,
			options = { objective = "score", discards = false, seeded = false },
		},
	}
end

-- Build simulation candidate for Play Enhancement Tarots.
local function build_enhance_play_sim(spec, snapshot, best_play)
	if not best_play or #best_play == 0 then return nil end

	local by_id = {}
	for _, c in ipairs(snapshot.hand or {}) do by_id[c.id] = c end

	local scored_cards = {}
	for _, id in ipairs(best_play) do
		local c = by_id[id]
		if c and not c.hidden and not c.debuff then
			scored_cards[#scored_cards + 1] = {
				card = c,
				prio = play_target_priority(c, snapshot.jokers),
			}
		end
	end

	table.sort(scored_cards, function(a, b) return a.prio > b.prio end)

	local count = math.min(spec.max, #scored_cards)
	if count <= 0 or scored_cards[1].prio <= -20 then return nil end

	local mutations = {}
	local targets = {}
	local labels = {}
	for i = 1, count do
		local c = scored_cards[i].card
		mutations[c.id] = { enh = spec.enh }
		targets[#targets + 1] = c.id
		labels[#labels + 1] = card_label(c)
	end

	return {
		key = spec.key,
		name = T(spec.name_key),
		targets = targets,
		target_labels = table.concat(labels, ", "),
		play = best_play,
		snapshot = snapshot_with_mutations(snapshot, mutations),
	}
end

-- Build simulation candidate for Chariot (Steel on best held card outside best_play).
local function build_enhance_held_sim(spec, snapshot, best_play)
	if not best_play or #best_play == 0 then return nil end
	local in_play = {}
	for _, id in ipairs(best_play) do in_play[id] = true end

	local held = {}
	for _, c in ipairs(snapshot.hand or {}) do
		if not in_play[c.id] and not c.hidden and not c.debuff then
			held[#held + 1] = {
				card = c,
				prio = held_target_priority(c, snapshot.jokers),
			}
		end
	end

	if #held == 0 then return nil end
	table.sort(held, function(a, b) return a.prio > b.prio end)
	if held[1].prio <= -20 then return nil end

	local target = held[1].card
	local mutations = { [target.id] = { enh = spec.enh } }
	return {
		key = spec.key,
		name = T(spec.name_key),
		targets = { target.id },
		target_labels = card_label(target),
		play = best_play,
		snapshot = snapshot_with_mutations(snapshot, mutations),
	}
end

-- Build simulation candidate for Tower (Stone filler card when best_play < 5 cards).
local function build_stone_fill_sim(spec, snapshot, best_play)
	if not best_play or #best_play == 0 or #best_play >= 5 then return nil end
	local in_play = {}
	for _, id in ipairs(best_play) do in_play[id] = true end

	local filler = nil
	for _, c in ipairs(snapshot.hand or {}) do
		if not in_play[c.id] and not c.hidden and not c.debuff and not c.enh then
			if not filler or (c.rank or 0) < (filler.rank or 0) then
				filler = c
			end
		end
	end

	if not filler then return nil end
	local new_play = {}
	for i, id in ipairs(best_play) do new_play[i] = id end
	new_play[#new_play + 1] = filler.id

	local mutations = { [filler.id] = { enh = "m_stone" } }
	return {
		key = spec.key,
		name = T(spec.name_key),
		targets = { filler.id },
		target_labels = card_label(filler),
		play = new_play,
		snapshot = snapshot_with_mutations(snapshot, mutations),
	}
end

-- Build simulation candidate for Suit-changing Tarots (Star, Moon, Sun, World) or Lovers (Wild).
local function build_suit_sim(spec, snapshot, target_suit_override)
	local target_suit = target_suit_override or spec.suit
	local req = has_joker(snapshot.jokers, "j_four_fingers") and 4 or 5
	local smeared = has_joker(snapshot.jokers, "j_smeared")

	local function matches_target(c)
		if c.enh == "m_wild" then return true end
		if c.suit == target_suit then return true end
		if smeared then
			if (target_suit == "Hearts" or target_suit == "Diamonds") and (c.suit == "Hearts" or c.suit == "Diamonds") then
				return true
			end
			if (target_suit == "Spades" or target_suit == "Clubs") and (c.suit == "Spades" or c.suit == "Clubs") then
				return true
			end
		end
		return false
	end

	local on_suit = {}
	local off_suit = {}
	for _, c in ipairs(snapshot.hand or {}) do
		if not c.hidden and c.enh ~= "m_stone" then
			if matches_target(c) then
				on_suit[#on_suit + 1] = c
			elseif not c.debuff then
				off_suit[#off_suit + 1] = c
			end
		end
	end

	local needed = req - #on_suit
	if needed < 1 or needed > spec.max or #off_suit < needed then
		return nil
	end

	table.sort(on_suit, function(a, b) return play_target_priority(a, snapshot.jokers) > play_target_priority(b, snapshot.jokers) end)
	table.sort(off_suit, function(a, b) return play_target_priority(a, snapshot.jokers) > play_target_priority(b, snapshot.jokers) end)

	local mutations = {}
	local targets = {}
	local labels = {}
	local play_cards = {}

	for i = 1, math.min(#on_suit, 5 - needed) do
		play_cards[#play_cards + 1] = on_suit[i]
	end
	for i = 1, needed do
		local c = off_suit[i]
		mutations[c.id] = spec.enh and { enh = spec.enh } or { suit = target_suit }
		targets[#targets + 1] = c.id
		labels[#labels + 1] = card_label(c)
		play_cards[#play_cards + 1] = c
	end

	-- Respect hand order for scoring consistency.
	local play_set = {}
	for _, c in ipairs(play_cards) do play_set[c.id] = true end
	local play_ids = {}
	for _, c in ipairs(snapshot.hand or {}) do
		if play_set[c.id] and #play_ids < 5 then
			play_ids[#play_ids + 1] = c.id
		end
	end

	if #play_ids < req then return nil end

	return {
		key = spec.key,
		name = T(spec.name_key),
		targets = targets,
		target_labels = table.concat(labels, ", "),
		play = play_ids,
		snapshot = snapshot_with_mutations(snapshot, mutations),
	}
end

-- Build simulation candidate for Strength (+1 rank on up to 2 cards).
local function build_strength_sim(spec, snapshot, boss)
	local by_rank = {}
	local valid_cards = {}
	for _, c in ipairs(snapshot.hand or {}) do
		if not c.hidden and c.enh ~= "m_stone" and c.rank >= 2 and c.rank <= 14 then
			by_rank[c.rank] = by_rank[c.rank] or {}
			by_rank[c.rank][#by_rank[c.rank] + 1] = c
			valid_cards[#valid_cards + 1] = c
		end
	end

	-- Find target rank R where boosting 1 or 2 cards from (R-1) creates highest set (Quads, Five, Trips, Pair).
	local best_choice = nil
	local best_group_size = 1

	for _, c in ipairs(valid_cards) do
		local next_r = (c.rank == 14) and 2 or (c.rank + 1)
		local existing = by_rank[next_r] or {}
		local feeders = by_rank[c.rank] or {}
		local use_feeders = math.min(2, #feeders)
		local total_size = #existing + use_feeders

		if total_size > best_group_size or (total_size == best_group_size and best_choice and next_r > best_choice.target_rank) then
			best_group_size = total_size
			best_choice = {
				target_rank = next_r,
				existing = existing,
				feeders = feeders,
				use_count = use_feeders,
			}
		end
	end

	if not best_choice or best_group_size < 2 then return nil end

	local mutations = {}
	local targets = {}
	local labels = {}
	local chosen_set = {}

	for _, c in ipairs(best_choice.existing) do
		chosen_set[c.id] = true
	end
	for i = 1, best_choice.use_count do
		local c = best_choice.feeders[i]
		mutations[c.id] = { rank = best_choice.target_rank }
		targets[#targets + 1] = c.id
		labels[#labels + 1] = card_label(c)
		chosen_set[c.id] = true
	end

	-- Include a second Pair if it forms a Full House with a Trips/Pair target.
	local extra_pair_rank = nil
	if best_group_size == 3 or best_group_size == 2 then
		for r = 14, 2, -1 do
			if r ~= best_choice.target_rank and by_rank[r] and #by_rank[r] >= 2 then
				local avail = 0
				for _, c in ipairs(by_rank[r]) do
					if not chosen_set[c.id] then avail = avail + 1 end
				end
				if avail >= 2 then
					extra_pair_rank = r
					break
				end
			end
		end
	end

	-- Fill up to 5 cards if Psychic requires 5 cards.
	local play_ids = {}
	for _, c in ipairs(snapshot.hand or {}) do
		if chosen_set[c.id] and #play_ids < 5 then
			play_ids[#play_ids + 1] = c.id
		end
	end
	if extra_pair_rank then
		local added = 0
		for _, c in ipairs(by_rank[extra_pair_rank]) do
			if not chosen_set[c.id] and added < 2 and #play_ids < 5 then
				play_ids[#play_ids + 1] = c.id
				chosen_set[c.id] = true
				added = added + 1
			end
		end
	end
	if boss and boss.must_five and #play_ids < 5 then
		for _, c in ipairs(snapshot.hand or {}) do
			if not chosen_set[c.id] and not c.hidden and #play_ids < 5 then
				play_ids[#play_ids + 1] = c.id
			end
		end
	end

	if #play_ids == 0 then return nil end

	return {
		key = spec.key,
		name = T(spec.name_key),
		targets = targets,
		target_labels = table.concat(labels, ", "),
		play = play_ids,
		snapshot = snapshot_with_mutations(snapshot, mutations),
	}
end

-- Build Straight-completion candidate for Strength (+1 rank on 1 or 2 cards).
local function build_strength_straight_sim(spec, snapshot)
	local req = has_joker(snapshot.jokers, "j_four_fingers") and 4 or 5
	local shortcut = has_joker(snapshot.jokers, "j_shortcut")
	local step_max = shortcut and 2 or 1

	local by_rank = {}
	for _, c in ipairs(snapshot.hand or {}) do
		if not c.hidden and c.enh ~= "m_stone" and c.rank >= 2 and c.rank <= 14 then
			by_rank[c.rank] = by_rank[c.rank] or {}
			by_rank[c.rank][#by_rank[c.rank] + 1] = c
		end
	end

	local windows = {}
	local function build_win(current, last_r)
		if #current == req then
			windows[#windows + 1] = current
			return
		end
		for step = 1, step_max do
			local nxt = last_r + step
			if nxt <= 14 then
				local copy = { unpack(current) }
				copy[#copy + 1] = nxt
				build_win(copy, nxt)
			end
		end
	end
	build_win({ 14 }, 1)
	for start = 2, 14 - (req - 1) do build_win({ start }, start) end

	local best_sim = nil
	local best_rank_sum = -1
	for _, win in ipairs(windows) do
		local used_ids = {}
		local missing = {}
		local rank_sum = 0
		for _, r in ipairs(win) do
			rank_sum = rank_sum + r
			if by_rank[r] and by_rank[r][1] then
				used_ids[by_rank[r][1].id] = true
			else
				missing[#missing + 1] = r
			end
		end
		if #missing >= 1 and #missing <= spec.max and rank_sum > best_rank_sum then
			local mutations, targets, labels = {}, {}, {}
			local ok = true
			for _, m in ipairs(missing) do
				local prev_r = (m == 2) and 14 or (m - 1)
				local feeder = nil
				for _, c in ipairs(by_rank[prev_r] or {}) do
					if not used_ids[c.id] and not mutations[c.id] then
						feeder = c
						break
					end
				end
				if not feeder then ok = false; break end
				mutations[feeder.id] = { rank = m }
				targets[#targets + 1] = feeder.id
				labels[#labels + 1] = card_label(feeder)
				used_ids[feeder.id] = true
			end
			if ok then
				local play_ids = {}
				for _, c in ipairs(snapshot.hand or {}) do
					if used_ids[c.id] and #play_ids < 5 then
						play_ids[#play_ids + 1] = c.id
					end
				end
				if #play_ids >= req then
					best_rank_sum = rank_sum
					best_sim = {
						key = spec.key,
						name = T(spec.name_key),
						targets = targets,
						target_labels = table.concat(labels, ", "),
						play = play_ids,
						snapshot = snapshot_with_mutations(snapshot, mutations),
					}
				end
			end
		end
	end
	return best_sim
end

-- Build simulation candidate for Death. In the game the LEFT selected card becomes a copy of the
-- RIGHT one, so the recipient has to sit to the left of the donor in hand.
local function is_held_donor(card, jokers)
	if card.enh == "m_steel" then return true end
	if card.rank == 13 and has_joker(jokers, "j_baron") then return true end
	if card.rank == 12 and has_joker(jokers, "j_shoot_the_moon") then return true end
	return false
end

local function build_death_sim(spec, snapshot, boss, best_play)
	local candidates = {}
	for idx, c in ipairs(snapshot.hand or {}) do
		if not c.hidden and not c.debuff then
			local held_bonus = is_held_donor(c, snapshot.jokers) and 6 or 0
			candidates[#candidates + 1] = {
				card = c,
				idx = idx,
				prio = play_target_priority(c, snapshot.jokers) + (c.enh == "m_glass" and 8 or 0) + held_bonus,
			}
		end
	end

	if #candidates < 2 then return nil end
	table.sort(candidates, function(a, b)
		if a.prio ~= b.prio then return a.prio > b.prio end
		return a.idx < b.idx
	end)

	-- Best donor that has a lower-value, different card somewhere to its left.
	local donor, recipient = nil, nil
	for d = 1, math.min(3, #candidates) do
		local top = candidates[d]
		for i = #candidates, 1, -1 do
			local other = candidates[i]
			local c = other.card
			if other.idx < top.idx and c.id ~= top.card.id
				and (c.rank ~= top.card.rank or c.suit ~= top.card.suit or c.enh ~= top.card.enh) then
				donor, recipient = top.card, c
				break
			end
		end
		if donor then break end
	end

	if not recipient then return nil end

	local mutations = {
		[recipient.id] = {
			rank = donor.rank,
			suit = donor.suit,
			enh = donor.enh,
			ed = donor.ed,
			seal = donor.seal,
			perma = donor.perma and {
				bonus = donor.perma.bonus or 0,
				mult = donor.perma.mult or 0,
				x_mult = donor.perma.x_mult or 1,
			} or nil,
		}
	}

	-- Death copies everything: a donor without enhancement, edition or seal strips them from the recipient.
	local clear = {}
	for _, field in ipairs({ "enh", "ed", "seal" }) do
		if donor[field] == nil then clear[#clear + 1] = field end
	end
	mutations[recipient.id].__clear = clear

	-- Choose the simulated play: held-in-hand donors (e.g. Steel, Baron Kings) should stay in hand,
	-- while played donors (e.g. Glass, Stone, regular ranks) are played together.
	local play_ids = {}
	if is_held_donor(donor, snapshot.jokers) then
		for _, id in ipairs(best_play or {}) do
			if id ~= recipient.id and id ~= donor.id and #play_ids < 5 then
				play_ids[#play_ids + 1] = id
			end
		end
		if #play_ids == 0 then
			local best_other = nil
			for _, c in ipairs(snapshot.hand or {}) do
				if c.id ~= recipient.id and c.id ~= donor.id and not c.hidden and not c.debuff then
					if not best_other or (c.rank or 0) > (best_other.rank or 0) then
						best_other = c
					end
				end
			end
			if best_other then play_ids[1] = best_other.id end
		end
	elseif donor.enh == "m_stone" then
		for _, c in ipairs(snapshot.hand or {}) do
			if (c.id == recipient.id or (not c.hidden and c.enh == "m_stone")) and #play_ids < 5 then
				play_ids[#play_ids + 1] = c.id
			end
		end
	else
		for _, c in ipairs(snapshot.hand or {}) do
			if (c.id == recipient.id or (not c.hidden and c.rank == donor.rank and c.enh ~= "m_stone")) and #play_ids < 5 then
				play_ids[#play_ids + 1] = c.id
			end
		end
	end
	if boss and boss.must_five and #play_ids < 5 then
		for _, c in ipairs(snapshot.hand or {}) do
			local already = false
			for _, pid in ipairs(play_ids) do if pid == c.id then already = true end end
			local skip_held = is_held_donor(donor, snapshot.jokers) and (c.id == recipient.id or c.id == donor.id)
			if not already and not skip_held and not c.hidden and #play_ids < 5 then
				play_ids[#play_ids + 1] = c.id
			end
		end
	end

	if #play_ids == 0 then return nil end

	return {
		key = spec.key,
		name = T(spec.name_key),
		targets = { recipient.id, donor.id },
		target_labels = T("tarot.death_pair", card_label(recipient), card_label(donor)),
		play = play_ids,
		snapshot = snapshot_with_mutations(snapshot, mutations),
	}
end

function M.evaluate(snapshot, result, plan)
	if not MQOL.settings.consumables_enabled() then return nil end
	if not MQOL.bridge.available() then return nil end
	if not snapshot or not plan or plan.wins_guaranteed then return nil end

	local consumables = snapshot.consumables or {}
	if #consumables == 0 then return nil end

	local best = result and result.best
	local best_play = best and best.play
	local base_expected = best and MQOL.planner.to_number(best.expected, 0) or 0
	local remaining = plan.remaining or 0

	-- Deduplicate official Tarots currently held in consumable slots.
	local unique_specs = {}
	local seen_keys = {}
	for _, item in ipairs(consumables) do
		local key = item and item.key or ""
		local spec = OFFICIAL_TAROTS[key]
		if spec and not seen_keys[key] then
			seen_keys[key] = true
			local copy = { key = key }
			for k, v in pairs(spec) do copy[k] = v end
			unique_specs[#unique_specs + 1] = copy
		end
	end

	if #unique_specs == 0 then return nil end

	local candidates = {}
	for _, spec in ipairs(unique_specs) do
		if spec.kind == "enhance_play" then
			local sim = build_enhance_play_sim(spec, snapshot, best_play)
			if sim then candidates[#candidates + 1] = sim end
			if spec.key == "c_lovers" then
				for _, suit in ipairs({ "Spades", "Hearts", "Clubs", "Diamonds" }) do
					local flush_sim = build_suit_sim(spec, snapshot, suit)
					if flush_sim then candidates[#candidates + 1] = flush_sim end
				end
			end
		elseif spec.kind == "enhance_held" then
			local sim = build_enhance_held_sim(spec, snapshot, best_play)
			if sim then candidates[#candidates + 1] = sim end
		elseif spec.kind == "stone_fill" then
			local sim = build_stone_fill_sim(spec, snapshot, best_play)
			if sim then candidates[#candidates + 1] = sim end
		elseif spec.kind == "suit" then
			local sim = build_suit_sim(spec, snapshot)
			if sim then candidates[#candidates + 1] = sim end
		elseif spec.kind == "strength" then
			local sim = build_strength_sim(spec, snapshot, plan.boss)
			if sim then candidates[#candidates + 1] = sim end
			local straight_sim = build_strength_straight_sim(spec, snapshot)
			if straight_sim then candidates[#candidates + 1] = straight_sim end
		elseif spec.kind == "death" then
			local sim = build_death_sim(spec, snapshot, plan.boss, best_play)
			if sim then candidates[#candidates + 1] = sim end
		elseif spec.kind == "economy" then
			local sim = build_economy_sim(spec, snapshot, best_play)
			if sim then candidates[#candidates + 1] = sim end
		end
	end

	if #candidates == 0 then return nil end

	local best_eval = nil
	local sim_count = 0

	for _, cand in ipairs(candidates) do
		if sim_count >= MAX_SIMULATIONS then break end
		sim_count = sim_count + 1

		local req_json = MQOL.json.encode({ snapshot = cand.snapshot, play = cand.play })
		local status, res_json = MQOL.bridge.score(req_json)
		if status == 1 and res_json then
			local ok, pred = pcall(MQOL.json.decode, res_json)
			if ok and type(pred) == "table" and pred.legal ~= false then
				local exp = MQOL.planner.to_number(pred.expected, 0)
				local flr = MQOL.planner.to_number(pred.floor, exp)
				local wins_blind = (flr >= remaining) or (exp >= remaining and not pred.has_chance)
				local meaningful_gain = exp > (base_expected * 1.12)
				local needed_now = wins_blind
					or (plan.effective_hands <= 1 and exp > base_expected * 1.25)
					or (not plan.on_pace and exp >= plan.required_per_hand)

				if meaningful_gain and needed_now then
					local better = false
					if not best_eval then
						better = true
					elseif wins_blind ~= best_eval.wins_blind then
						better = wins_blind
					elseif exp > best_eval.expected then
						better = true
					end

					if better then
						best_eval = {
							key = cand.key,
							name = cand.name,
							targets = cand.targets,
							target_labels = cand.target_labels,
							play = cand.play,
							expected = exp,
							floor = flr,
							wins_blind = wins_blind,
							summary = cand.summary_override or T("tarot.use", cand.name, cand.target_labels),
						}
					end
				end
			end
		end
	end

	return best_eval
end

return M