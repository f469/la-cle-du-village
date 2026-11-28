-- world.lua : carte en tuiles, collisions et dessin du décor
local World = {}

local T = 32
World.TILE = T

-- Légende :
--  #  mur        T  arbre       ~  eau        D  porte verrouillée
--  .  herbe
--  @  départ du joueur   N  l'Ancien (PNJ)   K  clé
--  S  slime      h  coeur     C  coffre au trésor
local LEVEL = {
  "#########################",
  "#.T.....T.......T.#...C.#",
  "#.......N.........#.....#",
  "#..T.......@....T.#.....#",
  "#.........T.......###D###",
  "#...S...........~~~.....#",
  "#...............~~~..T..#",
  "#.....K.........~~~.....#",
  "#..TT...................#",
  "#.......h...........S...#",
  "#...T...................#",
  "#.......~~~.............#",
  "#.......~~~......TT.....#",
  "#..T....................#",
  "#.............T.........#",
  "#...S...................#",
  "#.......................#",
  "#########################",
}

local SOLID = { ["#"] = true, T = true, ["~"] = true, D = true }
local ENTITY = { ["@"] = true, N = true, K = true, S = true, h = true, C = true }

function World.load()
  local w = { tiles = {}, spawns = {}, rows = #LEVEL, cols = #LEVEL[1] }
  for r, line in ipairs(LEVEL) do
    assert(#line == w.cols, "carte : la ligne " .. r .. " n'a pas la bonne longueur")
    w.tiles[r] = {}
    for c = 1, #line do
      local ch = line:sub(c, c)
      if ENTITY[ch] then
        w.spawns[#w.spawns + 1] = { kind = ch, x = (c - 1) * T, y = (r - 1) * T }
        ch = "."
      end
      w.tiles[r][c] = ch
    end
  end
  return w
end

function World.tileAt(w, c, r)
  if r < 1 or r > w.rows or c < 1 or c > w.cols then return "#" end
  return w.tiles[r][c]
end

function World.setTile(w, c, r, ch)
  if r >= 1 and r <= w.rows and c >= 1 and c <= w.cols then
    w.tiles[r][c] = ch
  end
end

-- Une boîte (x, y, largeur, hauteur) touche-t-elle une tuile solide ?
function World.blocked(w, x, y, bw, bh)
  local c0 = math.floor(x / T) + 1
  local c1 = math.floor((x + bw - 0.001) / T) + 1
  local r0 = math.floor(y / T) + 1
  local r1 = math.floor((y + bh - 0.001) / T) + 1
  for r = r0, r1 do
    for c = c0, c1 do
      if SOLID[World.tileAt(w, c, r)] then return true end
    end
  end
  return false
end

-- Liste des tuiles de type `ch` qui touchent la boîte
function World.tilesOverlapping(w, box, ch)
  local found = {}
  local c0 = math.floor(box.x / T) + 1
  local c1 = math.floor((box.x + box.w - 0.001) / T) + 1
  local r0 = math.floor(box.y / T) + 1
  local r1 = math.floor((box.y + box.h - 0.001) / T) + 1
  for r = r0, r1 do
    for c = c0, c1 do
      if World.tileAt(w, c, r) == ch then
        found[#found + 1] = { c = c, r = r }
      end
    end
  end
  return found
end

function World.draw(w, time)
  local g = love.graphics
  for r = 1, w.rows do
    for c = 1, w.cols do
      local x, y = (c - 1) * T, (r - 1) * T
      local ch = w.tiles[r][c]

      -- herbe de fond (damier très discret)
      if (c + r) % 2 == 0 then g.setColor(0.36, 0.62, 0.30) else g.setColor(0.34, 0.59, 0.28) end
      g.rectangle("fill", x, y, T, T)

      if ch == "#" then
        g.setColor(0.42, 0.42, 0.47)
        g.rectangle("fill", x, y, T, T)
        g.setColor(0.28, 0.28, 0.33)
        g.rectangle("line", x + 0.5, y + 0.5, T - 1, T - 1)
        g.line(x, y + T / 2, x + T, y + T / 2)
        g.line(x + T / 2, y, x + T / 2, y + T / 2)
      elseif ch == "T" then
        g.setColor(0.4, 0.26, 0.12)
        g.rectangle("fill", x + 13, y + 18, 6, 12)
        g.setColor(0.13, 0.40, 0.18)
        g.circle("fill", x + 16, y + 14, 13)
        g.setColor(0.2, 0.5, 0.25)
        g.circle("fill", x + 12, y + 10, 6)
      elseif ch == "~" then
        g.setColor(0.2, 0.45, 0.8)
        g.rectangle("fill", x, y, T, T)
        g.setColor(0.45, 0.7, 0.95)
        local off = math.sin(time * 2 + c + r) * 3
        g.line(x + 6, y + 12 + off, x + 26, y + 12 + off)
        g.line(x + 4, y + 22 - off, x + 22, y + 22 - off)
      elseif ch == "D" then
        g.setColor(0.45, 0.28, 0.12)
        g.rectangle("fill", x, y, T, T)
        g.setColor(0.3, 0.18, 0.08)
        g.rectangle("line", x + 1, y + 1, T - 2, T - 2)
        g.setColor(0.95, 0.8, 0.2)
        g.circle("fill", x + T / 2, y + T / 2, 5)
      end
    end
  end
end

return World
