# Changelog / Cambios

## 1.2.4

### Added / Añadido
- **Challenge Mode support:** modeled `chips_cap` (*Rich get Richer*, clamping chips to current dollars in the Rust engine) and `discard_cost` (*Golden Needle*, subtracting discard cost from economy discard net gain). / **Soporte para Desafíos:** modelados `chips_cap` (*El rico se hace más rico*, limitando fichas al dinero actual en el motor Rust) y `discard_cost` (*Aguja dorada*, descontando el costo por descarte en consejos de economía).
- **Community deck compatibility:** detects base deck (`base_key`, `original_key`, `base_back`) and custom `effect.config` traits (`plasma`, `extra_hand_bonus`, `hands`, `hand_size`, `spectral_rate`, `v_telescope`) plus dynamic 2-suit / no-face deck composition. / **Compatibilidad con mazos de la comunidad:** detecta el mazo base y sus rasgos en `effect.config` además de inferir dinámicamente mazos de 2 palos o sin figuras.
- **Talisman / Cryptid compatibility:** unwraps Talisman `Big`/`OmegaNum` tables safely in `snapshot.lua` and `verify.lua`, models core Cryptid editions (`e_cry_mosaic`, `e_cry_jolly`, `e_cry_fragile`, `e_cry_golden`, `e_cry_astral`, `e_cry_noisy`) in the Rust engine, and protects Cryptid editions in discard recommendations. / **Compatibilidad con Talisman / Cryptid:** desempaqueta de forma segura tablas `Big`/`OmegaNum` en `snapshot.lua` y `verify.lua`, modela ediciones principales de Cryptid en el motor Rust y las protege en los descartes.

### Fixed / Corregido
- **Calc Only (`Solo Calc`) HUD preview:** walks the HUD tree recursively to find the `chip_UI_count` column and adds a standalone `UIBox` fallback so the estimated score always renders below "Round score" even if `create_UIBox_HUD` already ran or was wrapped by another mod. / **Vista previa en modo `Solo Calc`:** busca recursivamente la columna de `chip_UI_count` y añade un `UIBox` de respaldo para que el cálculo estimado aparezca siempre debajo de "Puntuación de ronda", incluso si `create_UIBox_HUD` ya se ejecutó o fue envuelto por otro mod.

## 1.2.3

### Fixed / Corregido
- **Calc Only (`Solo Calc`) mode:** hides the floating calculator panel and card/joker badges, and anchors the `Balatro-Preview`-style score row directly below the "Round score" (`chip_UI_count`) row in `G.HUD` without getting covered by the blind box. / **Modo `Solo Calc`:** oculta el panel flotante y las insignias sobre cartas/jokers, y ubica la fila de cálculo estimado estilo `Balatro-Preview` directamente debajo de "Puntuación de ronda" (`chip_UI_count`) en `G.HUD` sin quedar tapada por la caja de la ciega.

## 1.2.2

### Added / Añadido
- **Calc Only HUD preview (`Balatro-Preview` style):** displays the estimated score (and min-max range) of the selected cards directly under "Round score" in `G.HUD`, turning green only when an exact floor beats the remaining blind. / **Vista previa en HUD en modo Solo Calc (estilo `Balatro-Preview`):** muestra la puntuación estimada (y rango mín-máx) de las cartas seleccionadas debajo de "Puntuación de ronda", en verde solo cuando el mínimo exacto vence la ciega restante.
- **Additional card & joker synergies:** Straight Flush and Flush Five discard draws, `DNA` best-card protection on first hand, `Sixth Sense` (`6` protection), `Superposition` (Ace priority), `Vagabond` (`<= $4` cap), and `The Hermit` / `Temperance` simulation with `Bull` / `Bootstraps`. / **Más sinergias de cartas y jokers:** robos de Escalera Color y Quintilla Color en descartes, protección de mejor carta para `DNA`, protección de `6` para `Sexto Sentido`, prioridad de Ases para `Superposición`, tope de `$4` para `Vagabundo`, y simulación de `El Ermitaño` / `La Templanza` con `Bull` / `Bootstraps`.

### Fixed / Corregido
- **Blackboard** now treats debuffed Wild cards held in hand as matching Clubs/Spades, matching Balatro's `bypass_debuff` behavior. / **Pizarra** ahora cuenta cartas Versátiles debilitadas en mano como Tréboles/Picas, igual que en Balatro.
- **UI stability & polish:** prevented panel flickering while calculating, kept the Calc Only HUD row stable during hand plays, unified the single `Select Play` button color to blue, showed blind percentage in Money mode, and constrained row width (`maxw`) to avoid panel widening. / **Estabilidad y pulido visual:** eliminado el parpadeo del panel mientras calcula, fila del HUD estable al jugar manos, botón único `Elegir Jugada` en azul, porcentaje de ciega visible en modo Dinero y ancho máximo (`maxw`) para textos largos.

## 1.2.1

### Added / Añadido
- Discard advisor now accounts for hand-type jokers (`Duo`, `Trio`, `Family`, `Order`, `Tribe`, `Card Sharp`, `Obelisk`, `Runner`, `Spare Trousers`), `Observatory`, `Mime` held-card scaling, `Banner`, `Mystic Summit`, and `Yorick`. / El asesor de descartes ahora considera jokers de tipo de mano (`Duo`, `Trio`, `Family`, `Order`, `Tribe`, `Card Sharp`, `Obelisk`, `Runner`, `Spare Trousers`), `Observatory`, escalado en mano con `Mime`, `Banner`, `Mystic Summit` y `Yorick`.
- Economy/synergy discards for `Mail-In Rebate`, `Trading Card` (first discard of a weak card), and `Burnt Joker` (first discard of a low-cost Pair). / Descartes de economía/sinergia para `Mail-In Rebate`, `Trading Card` (primer descarte de una carta débil) y `Burnt Joker` (primer descarte de una pareja de bajo costo).
- Tarot simulator: `The Lovers` (Wild Card) now checks Flush completion across all 4 suits, and `Strength` checks Straight completion and Full House pairs. / Simulador de Tarots: `Los Enamorados` ahora comprueba si completar Color en los 4 palos, y `La Fuerza` comprueba Escaleras y parejas para Full.

### Fixed / Corregido
- `Gluttonous Joker` key typo (`j_gluttenous_joker`) in discard synergy checks. / Error tipográfico en la clave de `Gluttonous Joker` (`j_gluttenous_joker`) en el asesor de descartes.
- `Ancient Joker` and `Castle` active suits now read from `round.ancient_suit` and `round.castle_suit` (`snapshot.lua` exports `mail_rank`, `castle_suit`, and `discards_used`). / Los palos activos de `Ancient Joker` y `Castle` ahora se leen desde `round.ancient_suit` y `round.castle_suit`.
- `Death` targeting Steel / held-value donors (`m_steel`, `Baron` Kings, `Shoot the Moon` Queens) now keeps both recipient and donor in hand during simulation instead of playing them. / `La Muerte` sobre donantes de retención en mano (`m_steel`, Reyes con `Barón`, Reinas con `Shoot the Moon`) ahora mantiene receptor y donante en mano al simular.

## 1.2.0 (first MortemQOLPlus release / primera versión de MortemQOLPlus)

### Added / Añadido
- Language selector: Auto (follows the game), Español, English. All text lives in `src/i18n.lua`. / Selector de idioma: Auto (sigue al juego), Español, English. Todo el texto está en `src/i18n.lua`.
- Blind planner, discard advice with odds from the remaining deck, Tarot simulator, "Anti-Defeat Safety" in Money mode. / Planificador de ciegas, consejos de descarte con probabilidades sobre el mazo restante, simulador de Tarots, "Seguro Anti-Derrota" en modo Dinero.
- Informational notes for more boss blinds (Flint, Manacle, Wall, Wheel, House, Mark, Fish, Violet Vessel, Cerulean Bell, Crimson Heart, Amber Acorn). / Avisos informativos para más jefes.
- In multiplayer lobbies only the calculator runs. / En lobbies multijugador solo funciona la calculadora.
- Tests in `tests/lua/` (`test_i18n`, `test_panel_text`, `test_tactics`). / Pruebas en `tests/lua/`.

### Fixed / Corregido
- The Mouth: after the first hand, the planner also forbade the only allowed hand type and discard advice stopped. / La Boca: tras la primera mano, el planificador prohibía también el único tipo permitido y los descartes dejaban de sugerirse.
- Death simulation: the left card is the one that changes, so the receiver is now always to the left of the donor; a donor with no enhancement, edition or seal strips them from the receiver. / Simulación de la Muerte: cambia la carta de la izquierda; el receptor queda siempre a la izquierda del donante y, si el donante no tiene mejora, edición o sello, el receptor los pierde.
- Planner read a `has_chance` flag the engine's search never returns; it is now derived from floor and ceiling. / El planificador leía un `has_chance` que la búsqueda no devuelve; ahora se deduce del mínimo y el máximo.
- Discard advice counted a hand's level twice. / El asesor de descartes contaba el nivel de la mano dos veces.
- Verdant Leaf's key is `bl_final_leaf`. / La clave de Hoja Verde es `bl_final_leaf`.
- A failure in the advice (planner, discards, Tarots) no longer takes the calculator down: the result stays and only the advice is dropped. / Un fallo en los consejos (planificador, descartes, Tarots) ya no tumba la calculadora: el resultado se conserva y solo se descartan los consejos.
- Card suits are written with letters, in case the game font lacks the symbols. / Los palos se escriben con letras, por si la fuente del juego no tiene los símbolos.
- `verify.jsonl` stops growing at 5 MB. / `verify.jsonl` deja de crecer a los 5 MB.

### Changed / Cambiado
- The project's Lua tests were updated for the new modes (`win`, `money`, `classic`), the language setting and the new modules, and `tests/ingame/autoplay.lua` uses the new folder name. / Los tests de Lua del proyecto se actualizaron para los modos nuevos, el ajuste de idioma y los módulos nuevos; `tests/ingame/autoplay.lua` usa el nuevo nombre de carpeta.
- Renamed to MortemQOLPlus (id `MortemQOLPlus`, save folder `MortemQOLPlus`); the config starts fresh. / Renombrado a MortemQOLPlus; la configuración empieza de cero.

## 1.1.1
Original version by MrMortem. / Versión original de MrMortem.
