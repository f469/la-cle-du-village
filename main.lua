-- La Clé du Village : mini jeu d'aventure en LÖVE 11.x
local World = require("world")

local T = World.TILE
local MAP_H = 18 * T -- hauteur de la carte (576), la barre d'état occupe le reste

local state = "title" -- title | play | dead | win
local world, player, npc, key, chest
local slimes, hearts = {}, {}
local dialogue = nil
local doorOpen = false
local time, shake = 0, 0
local sfx, fonts = {}, {}

---------------------------------------------------------------------------
-- Utilitaires
---------------------------------------------------------------------------

local function overlap(a, b)
  return a.x < b.x + b.w and b.x < a.x + a.w
     and a.y < b.y + b.h and b.y < a.y + a.h
end

local function centerOf(e)
  return e.x + e.w / 2, e.y + e.h / 2
end

local function normalize(dx, dy)
  local len = math.sqrt(dx * dx + dy * dy)
  if len < 0.0001 then return 0, 1 end
  return dx / len, dy / len
end

-- Déplace e en testant chaque axe séparément (permet de glisser le long des murs)
local function move(e, dx, dy, extraBlock)
  e.x = e.x + dx
  if World.blocked(world, e.x, e.y, e.w, e.h) or (extraBlock and extraBlock(e)) then
    e.x = e.x - dx
  end
  e.y = e.y + dy
  if World.blocked(world, e.x, e.y, e.w, e.h) or (extraBlock and extraBlock(e)) then
    e.y = e.y - dy
  end
end

local function npcBlock(e)
  return npc ~= nil and overlap(e, npc)
end

---------------------------------------------------------------------------
-- Sons générés par le code (aucun fichier audio nécessaire)
---------------------------------------------------------------------------

local function makeSound(freq, dur, vol, slideTo)
  local rate = 44100
  local n = math.floor(rate * dur)
  local data = love.sound.newSoundData(n, rate, 16, 1)
  local phase = 0
  for i = 0, n - 1 do
    local f = freq + ((slideTo or freq) - freq) * (i / n)
    phase = phase + 2 * math.pi * f / rate
    local wave = math.sin(phase) > 0 and 1 or -1
    data:setSample(i, wave * vol * (1 - i / n))
  end
  return love.audio.newSource(data, "static")
end

local function play(name)
  local s = sfx[name]
  if s then
    s:stop()
    s:play()
  end
end

---------------------------------------------------------------------------
-- Création des entités
---------------------------------------------------------------------------

local function newSlime(x, y)
  return { x = x, y = y, w = 22, h = 22, hp = 2, hurt = 0,
           timer = 0, wx = 0, wy = 0, kx = 0, ky = 0 }
end

local function startGame()
  world = World.load()
  slimes, hearts = {}, {}
  npc, key, chest = nil, nil, nil
  doorOpen = false
  dialogue = nil
  shake = 0

  for _, s in ipairs(world.spawns) do
    if s.kind == "@" then
      player = { x = s.x + 6, y = s.y + 6, w = 20, h = 20, speed = 140,
                 hp = 3, maxHp = 3, dir = "down", hasKey = false,
                 invul = 0, attackT = 0, attackCd = 0, hitSet = {},
                 kx = 0, ky = 0 }
    elseif s.kind == "N" then
      npc = { x = s.x + 4, y = s.y + 4, w = 24, h = 24 }
    elseif s.kind == "K" then
      key = { x = s.x + 8, y = s.y + 8, w = 16, h = 16 }
    elseif s.kind == "C" then
      chest = { x = s.x + 2, y = s.y + 4, w = 28, h = 24 }
    elseif s.kind == "S" then
      slimes[#slimes + 1] = newSlime(s.x + 5, s.y + 5)
    elseif s.kind == "h" then
      hearts[#hearts + 1] = { x = s.x + 8, y = s.y + 8, w = 16, h = 16 }
    end
  end
  state = "play"
end

---------------------------------------------------------------------------
-- Actions du joueur
---------------------------------------------------------------------------

local function attackBox()
  local p = player
  local cx, cy = centerOf(p)
  local r = 30
  if p.dir == "right" then return { x = p.x + p.w, y = cy - 14, w = r, h = 28 }
  elseif p.dir == "left" then return { x = p.x - r, y = cy - 14, w = r, h = 28 }
  elseif p.dir == "up" then return { x = cx - 14, y = p.y - r, w = 28, h = r }
  else return { x = cx - 14, y = p.y + p.h, w = 28, h = r } end
end

local function attack()
  if player.attackCd > 0 then return end
  player.attackT = 0.18
  player.attackCd = 0.40
  player.hitSet = {}
  play("swing")
end

local function tryTalk()
  if not npc then return end
  local px, py = centerOf(player)
  local nx, ny = centerOf(npc)
  local dx, dy = px - nx, py - ny
  if dx * dx + dy * dy > 56 * 56 then return end

  local lines
  if doorOpen then
    lines = { "La porte est ouverte ! Le trésor t'attend dans la salle du nord-est." }
  elseif player.hasKey then
    lines = { "Tu as retrouvé la clé ! Bravo !",
              "Vite, direction la porte au nord-est." }
  else
    lines = { "Salut, voyageur ! Je suis l'Ancien du village.",
              "Un trésor dort dans la salle fermée, tout au nord-est.",
              "Mais la porte est verrouillée... j'ai perdu la clé quelque part dans les prairies du sud-ouest.",
              "Méfie-toi des slimes ! Frappe-les avec ESPACE. Les coeurs te soignent." }
  end
  dialogue = { lines = lines, i = 1 }
  play("talk")
end

---------------------------------------------------------------------------
-- Mise à jour
---------------------------------------------------------------------------

local function hurtPlayer(fromX, fromY)
  if player.invul > 0 then return end
  player.hp = player.hp - 1
  player.invul = 1.0
  local px, py = centerOf(player)
  local nx, ny = normalize(px - fromX, py - fromY)
  player.kx, player.ky = nx * 280, ny * 280
  shake = 0.2
  play("hurt")
  if player.hp <= 0 then
    state = "dead"
  end
end

local function updateAttack()
  if player.attackT <= 0 then return end
  local box = attackBox()
  local px, py = centerOf(player)
  for i = #slimes, 1, -1 do
    local s = slimes[i]
    if not player.hitSet[s] and overlap(box, s) then
      player.hitSet[s] = true
      s.hp = s.hp - 1
      s.hurt = 0.25
      local sx, sy = centerOf(s)
      local nx, ny = normalize(sx - px, sy - py)
      s.kx, s.ky = nx * 320, ny * 320
      play("hit")
      if s.hp <= 0 then
        table.remove(slimes, i)
        if math.random() < 0.35 then
          hearts[#hearts + 1] = { x = s.x + 3, y = s.y + 3, w = 16, h = 16 }
        end
      end
    end
  end
end

local function updateSlimes(dt)
  local px, py = centerOf(player)
  for _, s in ipairs(slimes) do
    s.hurt = math.max(0, s.hurt - dt)
    local sx, sy = centerOf(s)
    local dx, dy = px - sx, py - sy
    local dist = math.sqrt(dx * dx + dy * dy)
    local vx, vy

    if dist < 150 and dist > 0.001 then
      -- il t'a repéré : il fonce vers toi
      vx, vy = dx / dist * 60, dy / dist * 60
    else
      -- il se promène au hasard
      s.timer = s.timer - dt
      if s.timer <= 0 then
        s.timer = 1 + math.random() * 1.5
        local a = math.random() * 2 * math.pi
        s.wx, s.wy = math.cos(a), math.sin(a)
        if math.random() < 0.3 then s.wx, s.wy = 0, 0 end
      end
      vx, vy = s.wx * 30, s.wy * 30
    end

    move(s, (vx + s.kx) * dt, (vy + s.ky) * dt)
    local damp = math.max(0, 1 - 10 * dt)
    s.kx, s.ky = s.kx * damp, s.ky * damp

    if overlap(player, s) then
      hurtPlayer(sx, sy)
    end
  end
end

local function updatePlay(dt)
  local sc = love.keyboard.isScancodeDown -- touches physiques : ZQSD sur AZERTY, WASD sur QWERTY
  local rx, ry = 0, 0
  if sc("a") or sc("left") then rx = rx - 1 end
  if sc("d") or sc("right") then rx = rx + 1 end
  if sc("w") or sc("up") then ry = ry - 1 end
  if sc("s") or sc("down") then ry = ry + 1 end

  if rx ~= 0 and ry == 0 then player.dir = rx > 0 and "right" or "left"
  elseif ry ~= 0 and rx == 0 then player.dir = ry > 0 and "down" or "up" end

  local dx, dy = 0, 0
  if rx ~= 0 or ry ~= 0 then
    dx, dy = normalize(rx, ry)
  end

  move(player,
       (dx * player.speed + player.kx) * dt,
       (dy * player.speed + player.ky) * dt,
       npcBlock)
  local damp = math.max(0, 1 - 10 * dt)
  player.kx, player.ky = player.kx * damp, player.ky * damp

  player.invul = math.max(0, player.invul - dt)
  player.attackT = math.max(0, player.attackT - dt)
  player.attackCd = math.max(0, player.attackCd - dt)

  -- porte : s'ouvre quand on la touche avec la clé
  if player.hasKey then
    local probe = { x = player.x - 3, y = player.y - 3, w = player.w + 6, h = player.h + 6 }
    local door = World.tilesOverlapping(world, probe, "D")[1]
    if door then
      World.setTile(world, door.c, door.r, ".")
      player.hasKey = false
      doorOpen = true
      shake = 0.25
      play("door")
    end
  end

  -- ramassages
  if key and overlap(player, key) then
    key = nil
    player.hasKey = true
    play("pickup")
  end
  for i = #hearts, 1, -1 do
    if player.hp < player.maxHp and overlap(player, hearts[i]) then
      table.remove(hearts, i)
      player.hp = player.hp + 1
      play("pickup")
    end
  end

  updateAttack()
  updateSlimes(dt)

  if state == "play" and chest and overlap(player, chest) then
    state = "win"
    play("win")
  end
end

function love.update(dt)
  time = time + dt
  shake = math.max(0, shake - dt)
  if state == "play" and not dialogue then
    updatePlay(dt)
  end
end

---------------------------------------------------------------------------
-- Dessin
---------------------------------------------------------------------------

local function drawHeart(cx, cy, s)
  love.graphics.circle("fill", cx - s / 2, cy - s / 4, s / 2)
  love.graphics.circle("fill", cx + s / 2, cy - s / 4, s / 2)
  love.graphics.polygon("fill", cx - s, cy - s / 6, cx + s, cy - s / 6, cx, cy + s)
end

local function drawEyes(cx, cy, dir)
  love.graphics.setColor(0.1, 0.1, 0.1)
  if dir == "down" then
    love.graphics.circle("fill", cx - 3, cy + 1, 1.5)
    love.graphics.circle("fill", cx + 3, cy + 1, 1.5)
  elseif dir == "left" then
    love.graphics.circle("fill", cx - 4, cy, 1.5)
  elseif dir == "right" then
    love.graphics.circle("fill", cx + 4, cy, 1.5)
  end
end

local function drawEntities()
  local g = love.graphics

  -- coffre
  if chest then
    g.setColor(0.55, 0.33, 0.12)
    g.rectangle("fill", chest.x, chest.y, chest.w, chest.h, 3)
    g.setColor(0.95, 0.8, 0.2)
    g.rectangle("fill", chest.x, chest.y + 8, chest.w, 5)
    g.rectangle("fill", chest.x + chest.w / 2 - 3, chest.y + 6, 6, 9)
  end

  -- clé
  if key then
    local bob = math.sin(time * 4) * 2
    g.setColor(0.98, 0.85, 0.2)
    g.setLineWidth(2)
    g.circle("line", key.x + 5, key.y + 8 + bob, 5)
    g.rectangle("fill", key.x + 10, key.y + 7 + bob, 8, 3)
    g.rectangle("fill", key.x + 15, key.y + 9 + bob, 2, 4)
    g.setLineWidth(1)
  end

  -- coeurs à ramasser
  for _, h in ipairs(hearts) do
    g.setColor(0.9, 0.15, 0.2)
    drawHeart(h.x + 8, h.y + 7 + math.sin(time * 4 + h.x) * 2, 8)
  end

  -- l'Ancien
  if npc then
    g.setColor(0.45, 0.25, 0.6)
    g.rectangle("fill", npc.x + 2, npc.y + 9, 20, 15, 3)
    g.setColor(0.96, 0.8, 0.65)
    g.circle("fill", npc.x + 12, npc.y + 8, 7)
    g.setColor(0.95, 0.95, 0.95)
    g.polygon("fill", npc.x + 6, npc.y + 10, npc.x + 18, npc.y + 10, npc.x + 12, npc.y + 22)
    g.setColor(0.1, 0.1, 0.1)
    g.circle("fill", npc.x + 9, npc.y + 6, 1.3)
    g.circle("fill", npc.x + 15, npc.y + 6, 1.3)

    local px, py = centerOf(player)
    local nx, ny = centerOf(npc)
    if (px - nx) ^ 2 + (py - ny) ^ 2 < 56 * 56 and not dialogue then
      g.setFont(fonts.small)
      g.setColor(1, 1, 1)
      g.printf("[E] parler", npc.x - 30, npc.y - 20, 84, "center")
    end
  end

  -- slimes
  for _, s in ipairs(slimes) do
    local sq = math.sin(time * 6 + s.x) * 1.5
    if s.hurt > 0 then g.setColor(1, 1, 1) else g.setColor(0.35, 0.8, 0.35) end
    g.ellipse("fill", s.x + s.w / 2, s.y + s.h / 2 + 3, s.w / 2 + sq, s.h / 2 - sq * 0.5)
    g.setColor(0.05, 0.2, 0.05)
    g.circle("fill", s.x + 7, s.y + 10, 2)
    g.circle("fill", s.x + 15, s.y + 10, 2)
  end

  -- joueur
  local p = player
  if not (p.invul > 0 and math.floor(time * 20) % 2 == 0) then
    g.setColor(0, 0, 0, 0.25)
    g.ellipse("fill", p.x + 10, p.y + 21, 9, 3)
    g.setColor(0.2, 0.4, 0.85)
    g.rectangle("fill", p.x + 2, p.y + 9, 16, 11, 2)
    g.setColor(0.96, 0.8, 0.65)
    g.circle("fill", p.x + 10, p.y + 7, 7)
    if p.dir == "up" then
      g.setColor(0.35, 0.2, 0.1)
      g.circle("fill", p.x + 10, p.y + 6, 6)
    else
      drawEyes(p.x + 10, p.y + 7, p.dir)
    end
  end

  -- coup d'épée
  if p.attackT > 0 then
    local b = attackBox()
    g.setColor(1, 1, 0.8, 0.55)
    g.rectangle("fill", b.x, b.y, b.w, b.h, 6)
    g.setColor(1, 1, 1, 0.9)
    g.rectangle("line", b.x, b.y, b.w, b.h, 6)
  end
end

local function drawHUD()
  local g = love.graphics
  g.setColor(0.08, 0.08, 0.12)
  g.rectangle("fill", 0, MAP_H, 800, 600 - MAP_H)

  for i = 1, player.maxHp do
    if i <= player.hp then g.setColor(0.9, 0.15, 0.2) else g.setColor(0.3, 0.1, 0.12) end
    drawHeart(18 + (i - 1) * 26, MAP_H + 9, 8)
  end

  g.setFont(fonts.small)
  if player.hasKey then
    g.setColor(1, 0.85, 0.2)
    g.print("Clé : oui", 100, MAP_H + 4)
  else
    g.setColor(0.5, 0.5, 0.5)
    g.print(doorOpen and "Porte ouverte" or "Clé : non", 100, MAP_H + 4)
  end

  g.setColor(0.7, 0.7, 0.75)
  g.printf("Bouger : ZQSD / WASD / flèches    Frapper : Espace    Parler : E", 0, MAP_H + 4, 790, "right")
end

local function drawDialogue()
  local g = love.graphics
  local x, y, w, h = 40, 440, 720, 120
  g.setColor(0, 0, 0, 0.85)
  g.rectangle("fill", x, y, w, h, 8)
  g.setColor(1, 1, 1)
  g.rectangle("line", x, y, w, h, 8)
  g.setFont(fonts.normal)
  g.setColor(1, 0.9, 0.5)
  g.print("L'Ancien", x + 16, y + 10)
  g.setColor(1, 1, 1)
  g.printf(dialogue.lines[dialogue.i], x + 16, y + 38, w - 32)
  g.setFont(fonts.small)
  g.setColor(0.7, 0.7, 0.7)
  g.printf("E / Entrée : continuer", x, y + h - 22, w - 16, "right")
end

local function drawOverlay(title, subtitle, r, gr, b)
  local g = love.graphics
  g.setColor(0, 0, 0, 0.7)
  g.rectangle("fill", 0, 0, 800, 600)
  g.setFont(fonts.big)
  g.setColor(r, gr, b)
  g.printf(title, 0, 220, 800, "center")
  g.setFont(fonts.normal)
  g.setColor(1, 1, 1)
  g.printf(subtitle, 0, 300, 800, "center")
end

local function drawTitle()
  local g = love.graphics
  g.setColor(0.12, 0.25, 0.14)
  g.rectangle("fill", 0, 0, 800, 600)
  g.setFont(fonts.big)
  g.setColor(0.98, 0.85, 0.2)
  g.printf("La Clé du Village", 0, 170, 800, "center")
  g.setFont(fonts.normal)
  g.setColor(1, 1, 1)
  g.printf("Retrouve la clé, ouvre la porte, trouve le trésor.", 0, 250, 800, "center")
  g.setColor(0.8, 0.8, 0.85)
  g.printf("ZQSD / WASD / flèches : bouger     Espace : frapper     E : parler", 0, 330, 800, "center")
  if math.floor(time * 2) % 2 == 0 then
    g.setColor(1, 1, 1)
    g.printf("Appuie sur Entrée pour jouer", 0, 420, 800, "center")
  end
end

function love.draw()
  if state == "title" then
    drawTitle()
    return
  end

  love.graphics.push()
  if shake > 0 then
    love.graphics.translate((math.random() - 0.5) * 6, (math.random() - 0.5) * 6)
  end
  World.draw(world, time)
  drawEntities()
  love.graphics.pop()

  drawHUD()
  if dialogue then drawDialogue() end

  if state == "dead" then
    drawOverlay("Game Over", "Entrée pour recommencer", 0.9, 0.2, 0.2)
  elseif state == "win" then
    drawOverlay("Bravo !", "Tu as trouvé le trésor du village ! Entrée pour rejouer", 0.98, 0.85, 0.2)
  end
end

---------------------------------------------------------------------------
-- Entrées et chargement
---------------------------------------------------------------------------

function love.keypressed(k)
  if k == "escape" then
    love.event.quit()
    return
  end

  if state == "title" then
    if k == "return" or k == "space" then startGame() end
  elseif state == "dead" or state == "win" then
    if k == "return" then startGame() end
  elseif state == "play" then
    if dialogue then
      if k == "e" or k == "return" or k == "space" then
        dialogue.i = dialogue.i + 1
        if dialogue.i > #dialogue.lines then
          dialogue = nil
        else
          play("talk")
        end
      end
    elseif k == "space" or k == "j" then
      attack()
    elseif k == "e" or k == "return" then
      tryTalk()
    end
  end
end

function love.load()
  math.randomseed(os.time())
  fonts.small = love.graphics.newFont(13)
  fonts.normal = love.graphics.newFont(18)
  fonts.big = love.graphics.newFont(44)

  sfx.swing = makeSound(300, 0.10, 0.15, 500)
  sfx.hit = makeSound(220, 0.12, 0.25, 80)
  sfx.hurt = makeSound(160, 0.25, 0.30, 60)
  sfx.pickup = makeSound(600, 0.15, 0.20, 1000)
  sfx.door = makeSound(100, 0.30, 0.30, 220)
  sfx.talk = makeSound(500, 0.05, 0.15)
  sfx.win = makeSound(400, 0.50, 0.25, 900)
end
