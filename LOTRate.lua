-- TNS|LOTRate|TNE
-- LOTRate : Lua Of the Rates
-- One Lua to rules them all
-- Saisis tes rates sur la radio puis ecrase celles du drone
-- (Betaflight + ELRS/Crossfire). A copier dans /SCRIPTS/TOOLS/

local TYPES = { [0] = "BETAFLIGHT", "RACEFLIGHT", "KISS", "ACTUAL", "QUICK" }
-- multiplicateur puis maximum brut, pour chaque colonne
local SPEC = {
  BETAFLIGHT = { { 100, 255 }, { 100, 100 }, { 100, 100 } },
  RACEFLIGHT = { { 0.1, 200 }, { 1, 255 },   { 1, 100 } },
  KISS       = { { 100, 255 }, { 100, 99 },  { 100, 100 } },
  ACTUAL     = { { 0.1, 200 }, { 0.1, 200 }, { 100, 100 } },
  QUICK      = { { 100, 255 }, { 0.1, 200 }, { 100, 100 } },
}
-- valeurs de depart (brutes) : rc rate, rate, expo
local DEFAULTS = { [0] = { 100, 70, 0 }, { 37, 80, 50 }, { 100, 70, 0 }, { 7, 67, 0 }, { 100, 67, 0 } }
local HEADS = { [0] = { "RC", "Super", "Expo" }, { "Rate", "Acro+", "Expo" },
  { "RC", "Rate", "Curve" }, { "Centre", "Max", "Expo" }, { "RC", "Max", "Expo" } }
local FILE = "/SCRIPTS/TOOLS/rates.cfg"

-- position (rc rate, rate, expo) dans la trame MSP_RC_TUNING
local POS = { { 1, 3, 2 }, { 13, 4, 14 }, { 12, 5, 11 } }
local TYPE_POS = 23
local AXES = { "Roll", "Pitch", "Yaw" }

local MSP_RC_TUNING, MSP_SET_RC_TUNING, MSP_EEPROM_WRITE = 111, 204, 250

---------------- MSP sur CRSF ----------------
local tx, txIdx, txCrc, txFrame, seq = {}, 1, 0, 0x7A, 0
local rx, rxSize, rxSeq, rxOn, rxCmd, rxErr = {}, 0, 0, false, 0, false
local lastCmd = 0

local function pump()
  if #tx == 0 or not crossfireTelemetryPush() then return end
  local p = { 0xC8, 0xEA, seq + 0x20 + (txIdx == 1 and 0x10 or 0) }
  seq = (seq + 1) % 16
  while #p < 10 and txIdx <= #tx do
    p[#p + 1] = tx[txIdx]
    txCrc = bit32.bxor(txCrc, tx[txIdx])
    txIdx = txIdx + 1
  end
  local done = #p < 10
  if done then p[#p + 1] = txCrc end
  crossfireTelemetryPush(txFrame, p)
  if done then tx = {} end
end

local function send(cmd, data)
  tx, txIdx, txCrc = { #data, cmd }, 1, 0
  for i = 1, #data do tx[i + 2] = data[i] end
  txFrame = (#data == 0) and 0x7A or 0x7C
  lastCmd = cmd
  rxOn = false
  pump()
end

-- renvoie cmd, donnees, erreur quand une reponse est complete
local function poll()
  while true do
    local frame, d = crossfireTelemetryPop()
    if frame == nil then return nil end
    if frame == 0x7B and d[1] == 0xEA and d[2] == 0xC8 then
      local st, i = d[3], 4
      local s = bit32.band(st, 0x0F)
      if bit32.btest(st, 0x10) then
        rx, rxOn, rxErr = {}, true, bit32.btest(st, 0x80)
        rxSize, i = d[i], i + 1
        if bit32.band(st, 0x60) == 0x20 then rxCmd, i = d[i], i + 1
        else rxCmd = lastCmd end
      elseif rxOn and s ~= (rxSeq + 1) % 16 then
        rxOn = false
      end
      if rxOn then
        rxSeq = s
        while i <= #d and #rx < rxSize do
          rx[#rx + 1] = d[i]
          i = i + 1
        end
        if #rx >= rxSize then
          rxOn = false
          return rxCmd, rx, rxErr
        end
      end
    end
  end
end

---------------- Memoire sur la radio ----------------
local NB = 3             -- nombre de profils sur la radio
local profiles, prof = {}, 1
for p = 1, NB do
  local sets = {}        -- sets[type][axe][colonne], un jeu par type
  for t = 0, 4 do
    sets[t] = {}
    for a = 1, 3 do sets[t][a] = { DEFAULTS[t][1], DEFAULTS[t][2], DEFAULTS[t][3] } end
  end
  profiles[p] = { rtype = 3, sets = sets, name = "Profil " .. p }   -- 3 = ACTUAL
end
local rtype, sets = 3, profiles[1].sets      -- profil affiche

local function select(p)
  profiles[prof].rtype = rtype
  prof = p
  rtype, sets = profiles[p].rtype, profiles[p].sets
end

local NAMELEN = 8
local CHARS = " ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_."
local letters, pos = {}, 1       -- nom en cours de saisie

local function startName()
  local n = profiles[prof].name
  for i = 1, NAMELEN do letters[i] = i <= #n and string.sub(n, i, i) or " " end
  pos = 1
end

local function endName()
  local n = ""
  for i = 1, NAMELEN do n = n .. letters[i] end
  n = string.gsub(n, "%s+$", "")
  profiles[prof].name = n ~= "" and n or ("Profil " .. prof)
end

local function turnLetter(step)
  local i = (string.find(CHARS, letters[pos], 1, true) or 1) - 1
  i = (i + step) % #CHARS + 1
  letters[pos] = string.sub(CHARS, i, i)
end

local function limits(col)
  return (col == 1) and 1 or 0, SPEC[TYPES[rtype]][col][2]
end

local function save()
  profiles[prof].rtype = rtype
  local out = { prof }
  for p = 1, NB do
    out[#out + 1] = profiles[p].rtype
    for t = 0, 4 do
      for a = 1, 3 do
        for c = 1, 3 do out[#out + 1] = profiles[p].sets[t][a][c] end
      end
    end
  end
  local f = io.open(FILE, "w")
  if not f then return false end
  local text = tostring(out[1])
  for i = 2, #out do text = text .. "," .. out[i] end
  text = text .. "\n" .. profiles[1].name
  for p = 2, NB do text = text .. ";" .. profiles[p].name end
  io.write(f, text)
  io.close(f)
  return true
end

local function load()
  local f = io.open(FILE, "r")
  if not f then return end
  local text = io.read(f, 1024)
  io.close(f)
  local numbers, names = string.match(text or "", "^([^\n]*)\n?(.*)$")
  local p = 1
  for name in string.gmatch(names or "", "[^;\n]+") do
    if p <= NB then profiles[p].name = string.sub(name, 1, NAMELEN) end
    p = p + 1
  end
  local n = {}
  for v in string.gmatch(numbers or "", "%d+") do n[#n + 1] = tonumber(v) end
  local count, i, first = NB, 2, n[1]
  if #n == 46 then count, i, first = 1, 1, 1      -- ancien fichier : profil 1
  elseif #n ~= 1 + NB * 46 then return end
  for p = 1, count do
    if n[i] > 4 then return end
    profiles[p].rtype, i = n[i], i + 1
    for t = 0, 4 do
      for a = 1, 3 do
        for c = 1, 3 do
          profiles[p].sets[t][a][c] = math.min(n[i], SPEC[TYPES[t]][c][2])
          i = i + 1
        end
      end
    end
  end
  prof = (first >= 1 and first <= NB) and first or 1
  rtype, sets = profiles[prof].rtype, profiles[prof].sets
end

---------------- Envoi ----------------
local state, message = "edit", ""
local current, wanted = nil, nil
local pending, deadline, tries = nil, 0, 0
local cursor, editing = 1, false   -- 1 = profil, 2 = nom, 3 = type, 4..12 = valeurs, 13 = envoyer, 14 = lire

local function request(cmd, data, nextState)
  pending = { cmd = cmd, data = data }
  state, tries, deadline = nextState, 0, getTime() + 100
  send(cmd, data)
end

local function fail(text)
  state, message, pending, tx = "error", text, nil, {}
end

local function onReply(cmd, data, err)
  if not pending or cmd ~= pending.cmd then return end
  pending = nil
  if err then
    fail(state == "saving" and "Sauvegarde refusee (arme ?)" or "Refuse par le drone")
    return
  end
  if state == "comparing" then
    if #data < TYPE_POS then fail("Betaflight trop ancien") return end
    if not TYPES[data[TYPE_POS]] then fail("Type de rates inconnu") return end
    current, state = data, "compare"
  elseif state == "reading" then
    if #data < TYPE_POS then fail("Betaflight trop ancien") return end
    current, wanted = data, {}
    for i = 1, #current do wanted[i] = current[i] end
    for a = 1, 3 do
      for c = 1, 3 do wanted[POS[a][c]] = sets[rtype][a][c] end
    end
    wanted[TYPE_POS] = rtype
    request(MSP_SET_RC_TUNING, wanted, "writing")
  elseif state == "writing" then
    request(MSP_EEPROM_WRITE, {}, "saving")
  elseif state == "saving" then
    request(MSP_RC_TUNING, {}, "checking")
  elseif state == "checking" then
    for i = 1, #wanted do
      if data[i] ~= wanted[i] then fail("Relecture differente !") return end
    end
    state = "done"
  end
end

---------------- Affichage ----------------
local function fmt(raw, col, t)
  local mult = SPEC[TYPES[t or rtype]][col][1]
  if mult == 100 then return string.format("%.2f", raw / mult) end
  return string.format("%d", math.floor(raw / mult + 0.5))
end

local function draw()
  local h = math.floor(LCD_H / 8)
  local small = LCD_H <= 64 and SMLSIZE or 0
  local function text(x, row, s, item)
    local flags = small
    if item == cursor then flags = flags + INVERS + (editing and BLINK or 0) end
    lcd.drawText(math.floor(x), h * row, s, flags)
  end
  local cols = { LCD_W * 0.28, LCD_W * 0.52, LCD_W * 0.76 }
  lcd.clear()
  if state == "compare" then
    -- R = radio, D = drone ; les differences du drone sont surlignees
    local dt = current[TYPE_POS]
    text(1, 0, "R " .. profiles[prof].name)
    text(LCD_W * 0.52, 0, "D " .. TYPES[dt])
    for c = 1, 3 do text(cols[c], 1, HEADS[rtype][c]) end
    local same = dt == rtype
    for a = 1, 3 do
      text(1, a * 2, AXES[a] .. " R")
      text(1, a * 2 + 1, "     D")
      for c = 1, 3 do
        local mine, theirs = sets[rtype][a][c], current[POS[a][c]]
        text(cols[c], a * 2, fmt(mine, c))
        local differs = dt ~= rtype or mine ~= theirs
        if differs then same = false end
        lcd.drawText(math.floor(cols[c]), h * (a * 2 + 1), fmt(theirs, c, dt),
          small + (differs and INVERS or 0))
      end
    end
    if same then text(LCD_W * 0.28, 0, "= OK") end
    return
  end
  text(1, 0, "P" .. prof .. "/" .. NB, 1)
  if editing and cursor == 2 then
    local w = small ~= 0 and 6 or math.floor(h * 0.6)
    for i = 1, NAMELEN do
      lcd.drawText(math.floor(cols[1]) + (i - 1) * w, 0, letters[i],
        small + (i == pos and INVERS + BLINK or 0))
    end
  else
    text(cols[1], 0, profiles[prof].name, 2)
  end
  text(1, 1, "Type")
  text(cols[1], 1, TYPES[rtype], 3)
  for c = 1, 3 do text(cols[c], 2, HEADS[rtype][c]) end
  for a = 1, 3 do
    text(1, a + 2, AXES[a])
    for c = 1, 3 do
      text(cols[c], a + 2, fmt(sets[rtype][a][c], c), 3 + (a - 1) * 3 + c)
    end
  end
  text(1, 6, "ENVOYER", 13)
  text(cols[2], 6, "LIRE DRONE", 14)
  local status = ({
    edit = "One Lua to rules them all",
    confirm = profiles[prof].name .. " ? ENTER/RTN",
    reading = "Lecture...",
    comparing = "Lecture...",
    writing = "Envoi...",
    saving = "Sauvegarde...",
    checking = "Verification...",
    done = "OK, rates enregistrees",
    error = message,
  })[state]
  text(1, 7, status)
end

---------------- Boutons ----------------
local function onEvent(event)
  if state == "compare" then
    if event == EVT_VIRTUAL_ENTER or event == EVT_VIRTUAL_EXIT then state = "edit" end
    return
  end
  if state == "confirm" then
    if event == EVT_VIRTUAL_ENTER then request(MSP_RC_TUNING, {}, "reading")
    elseif event == EVT_VIRTUAL_EXIT then state = "edit" end
    return
  end
  if pending then return event == EVT_VIRTUAL_EXIT end

  if editing then
    local step = 0
    if event == EVT_VIRTUAL_INC or event == EVT_VIRTUAL_INC_REPT then step = 1
    elseif event == EVT_VIRTUAL_DEC or event == EVT_VIRTUAL_DEC_REPT then step = -1
    elseif event == EVT_VIRTUAL_ENTER and cursor == 2 and pos < NAMELEN then
      pos = pos + 1                      -- lettre suivante
    elseif event == EVT_VIRTUAL_ENTER or event == EVT_VIRTUAL_EXIT then
      if cursor == 2 then endName() end
      editing = false
      if not save() then fail("Erreur carte SD") end
    end
    if step ~= 0 then
      if cursor == 1 then
        select((prof - 1 + step) % NB + 1)
      elseif cursor == 2 then
        turnLetter(step)
      elseif cursor == 3 then
        rtype = (rtype + step) % 5
      else
        local a, c = math.floor((cursor - 4) / 3) + 1, (cursor - 4) % 3 + 1
        local lo, hi = limits(c)
        sets[rtype][a][c] = math.max(lo, math.min(hi, sets[rtype][a][c] + step))
      end
    end
  elseif event == EVT_VIRTUAL_NEXT or event == EVT_VIRTUAL_NEXT_REPT then
    cursor, state = cursor % 14 + 1, "edit"
  elseif event == EVT_VIRTUAL_PREV or event == EVT_VIRTUAL_PREV_REPT then
    cursor, state = (cursor - 2) % 14 + 1, "edit"
  elseif event == EVT_VIRTUAL_ENTER then
    if cursor == 14 then request(MSP_RC_TUNING, {}, "comparing")
    elseif cursor == 13 then state = "confirm"
    else
      editing, state = true, "edit"
      if cursor == 2 then startName() end
    end
  elseif event == EVT_VIRTUAL_EXIT then
    return true
  end
end

local function run(event)
  if event == nil then return 2 end
  if event ~= 0 and onEvent(event) then return 1 end

  pump()
  local cmd, data, err = poll()
  if cmd then onReply(cmd, data, err) end

  if pending and getTime() > deadline then
    tries = tries + 1
    if tries > 3 then fail("Pas de reponse du drone")
    else
      deadline = getTime() + 100
      send(pending.cmd, pending.data)
    end
  end

  draw()
  return 0
end

return { init = load, run = run }
