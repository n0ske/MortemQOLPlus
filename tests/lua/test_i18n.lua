-- Usage: luajit tests/lua/test_i18n.lua   (from the mod's root folder)
local pref = "auto"
MQOL = { settings = { language = function() return pref end } }
local i18n = dofile("src/i18n.lua")
MQOL.i18n = i18n

local failed = 0
local function check(cond, label)
  if not cond then failed = failed + 1; print("FAIL " .. label) end
end

-- Both languages must have exactly the same keys.
local en, es = i18n._strings.en, i18n._strings.es
local count = 0
for key in pairs(en) do
  count = count + 1
  check(es[key] ~= nil, "falta en español: " .. key)
end
for key in pairs(es) do check(en[key] ~= nil, "falta en inglés: " .. key) end

-- And the same placeholders, in the same order, so one call fits both.
local function placeholders(text)
  local out = {}
  for spec in text:gmatch("%%[%%sd]") do out[#out + 1] = spec end
  return table.concat(out, " ")
end
for key, text in pairs(en) do
  if es[key] then
    check(placeholders(text) == placeholders(es[key]), "marcadores distintos: " .. key)
  end
end

-- Choosing the language.
G = nil
pref = "en"; check(i18n.language() == "en", "preferencia en")
pref = "es"; check(i18n.language() == "es", "preferencia es")
pref = "auto"; check(i18n.language() == "en", "auto sin juego -> en")
G = { SETTINGS = { language = "es_419" } }; check(i18n.language() == "es", "auto con es_419 -> es")
G = { SETTINGS = { language = "es_ES" } }; check(i18n.language() == "es", "auto con es_ES -> es")
G = { SETTINGS = { language = "en-us" } }; check(i18n.language() == "en", "auto con en-us -> en")
G = { SETTINGS = { language = "ja" } }; check(i18n.language() == "en", "auto con otro idioma -> en")
pref = "en"; G = { SETTINGS = { language = "es_419" } }; check(i18n.language() == "en", "la preferencia manda sobre el juego")
pref = "bogus"; G = nil; check(i18n.language() == "en", "preferencia invalida -> auto")

-- Looking text up.
pref = "en"
check(i18n.t("panel.range", "1 - 2") == "Range 1 - 2", "t con argumento (en)")
check(i18n.t("panel.calculating") == "Calculating...", "t sin argumento (en)")
check(i18n.t("no.such.key") == "no.such.key", "clave inexistente devuelve la clave")
check(i18n.has("panel.range") and not i18n.has("no.such.key"), "has")
pref = "es"
check(i18n.t("panel.range", "1 - 2") == "Rango 1 - 2", "t con argumento (es)")
check(i18n.t("discard.seek", "Color", 40, 9) == "Busca Color (40%, 9 outs)", "porcentaje literal (es)")
pref = "en"
check(i18n.t("discard.seek", "Flush", 40, 9) == "Draw to Flush (40%, 9 outs)", "porcentaje literal (en)")
check(i18n.t("plan.margin") == "Safe margin (%d hands): farm gold", "sin argumentos no se formatea")

assert(failed == 0, failed .. " failed")
print("test_i18n: ok (" .. count .. " claves)")
