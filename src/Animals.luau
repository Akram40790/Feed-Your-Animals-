-- Duszki: trzy na kazdy swiat (zwykly, rzadszy i bardzo rzadki). Wyglad, dane, szanse i napisy.
-- Numery od 1 do 8 to pierwsze duszki, kolejne sa w skrypcie NewGhosts.
local Balance = require(script.Parent:WaitForChild("Balance"))
local Mutations = require(script.Parent:WaitForChild("Mutations"))
local Creatures = require(script.Parent:WaitForChild("Creatures"))

local Ghosts = {}

Ghosts.CURRENCY = "Money" -- nazwa waluty widoczna dla graczy
Ghosts.SLOTS = 10 -- ile duszkow miesci baza na poczatku
Ghosts.SLOT_STEP = 2 -- ile miejsc daje jedno ulepszenie
-- Ceny kolejnych ulepszen bazy; kazde tez ja powieksza (BaseGrowth)
Ghosts.SLOT_PRICES = Balance.SLOT_PRICES
Ghosts.MAX_SLOTS = Ghosts.SLOTS + #Ghosts.SLOT_PRICES * Ghosts.SLOT_STEP

-- Cena nastepnego ulepszenia bazy albo nil, gdy jest juz ich najwiecej
function Ghosts.slotPrice(slots: number): number?
	return Ghosts.SLOT_PRICES[(slots - Ghosts.SLOTS) // Ghosts.SLOT_STEP + 1]
end

-- Waga duszka w kg. Od niej zaleza rozmiar i zarobek.
Ghosts.MIN_WEIGHT, Ghosts.MAX_WEIGHT = 100, 100_000_000
Ghosts.MIN_SIZE, Ghosts.MAX_SIZE = 1.5, 37.5 -- ile razy mniejszy i wiekszy od zwyklego
Ghosts.MAX_BONUS = 10 -- ile razy wiecej zarabia najciezszy duszek niz najlzejszy
-- Szansa w procentach na kazdy przedzial: 100-1K, 1K-10K, 10K-100K, 100K-1M, 1M-10M, 10M-100M kg
Ghosts.WEIGHT_CHANCES = { 50, 30, 14, 5, 0.9, 0.1 }

local random = Random.new()

Ghosts.HEAVY_STEP = 4 -- od tego przedzialu (100K kg) duszek jest ciezki

-- "luck" mnozy szanse na kazdy ciezki przedzial; o tyle samo rowno maleja szanse na lekkie.
-- Zwraca wage i prawdziwa szanse (0-1) na jej przedzial.
function Ghosts.rollWeight(luck: number?): (number, number)
	local light, heavy = 0, 0
	for n, chance in Ghosts.WEIGHT_CHANCES do
		if n < Ghosts.HEAVY_STEP then
			light += chance
		else
			heavy += chance
		end
	end
	local more = luck or 1
	local less = (light + heavy - heavy * more) / light
	local roll, step, odds = random:NextNumber(0, light + heavy), #Ghosts.WEIGHT_CHANCES, 0
	for n, chance in Ghosts.WEIGHT_CHANCES do
		chance *= if n < Ghosts.HEAVY_STEP then less else more
		odds = chance / (light + heavy)
		if roll < chance then
			step = n
			break
		end
		roll -= chance
	end
	local share = (step - 1 + random:NextNumber()) / #Ghosts.WEIGHT_CHANCES
	local weight = Ghosts.MIN_WEIGHT * (Ghosts.MAX_WEIGHT / Ghosts.MIN_WEIGHT) ^ share
	return math.clamp(math.round(weight), Ghosts.MIN_WEIGHT, Ghosts.MAX_WEIGHT), odds
end

-- 0 dla najlzejszego, 1 dla najciezszego; kazde 10 razy wiecej kg to taki sam krok
local function weightShare(weight: number): number
	return math.clamp(math.log(weight / Ghosts.MIN_WEIGHT) / math.log(Ghosts.MAX_WEIGHT / Ghosts.MIN_WEIGHT), 0, 1)
end

-- Jedna gladka krzywa: kazde 10 razy wiecej kg to duszek okolo 1.7 raza wiekszy
function Ghosts.sizeOf(weight: number): number
	return Ghosts.MIN_SIZE * (Ghosts.MAX_SIZE / Ghosts.MIN_SIZE) ^ weightShare(weight)
end

-- Najwieksze zwierzeta nie zmiescilyby sie w bazie ani w swiecie. Do KNEE (100K kg) rozmiar jest dokladny,
-- a dalej rosnie wolniej, tak zeby 100M kg mialo "limit". Ciezsze jest zawsze wieksze.
local KNEE = 7.5
local function squeeze(size: number, limit: number): number
	if size <= KNEE or limit >= Ghosts.MAX_SIZE then
		return size
	end
	return KNEE + (size - KNEE) * (limit - KNEE) / (Ghosts.MAX_SIZE - KNEE)
end
local function shapeOf(index: number): (number, number)
	local model = Creatures.find(Ghosts.LIST[index].model)
	local low, high = model and model:GetAttribute("Low"), model and model:GetAttribute("High")
	if not low then
		return 6, 8
	end
	return high.X - low.X, high.Z - low.Z
end
-- Rozmiar w bazie: najciezsze zwierze jest prawie tak duze jak cala baza
function Ghosts.baseSize(index: number, weight: number): number
	local wide, long = shapeOf(index)
	return squeeze(Ghosts.sizeOf(weight), math.min(132 / long, 110 / wide, 22))
end
-- Rozmiar na pokazie po rzucie: najciezsze zwierze miesci sie miedzy scianami swiata
function Ghosts.showSize(index: number, weight: number): number
	local wide, long = shapeOf(index)
	return squeeze(Ghosts.sizeOf(weight), 170 / (wide + 0.36 * long))
end

-- Ile monet na sekunde zarabia ten duszek, z dokladnoscia do 0.1
function Ghosts.incomeOf(index: number, weight: number, mutation: number?): number
	return math.round(Ghosts.LIST[index].income * Ghosts.MAX_BONUS ^ weightShare(weight) * Mutations.bonus(mutation) * 10) / 10
end

-- 1234.5 -> "1,234.5"
function Ghosts.number(n: number): string
	local tenths = math.round(n * 10)
	local whole = tostring(tenths // 10):reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", "")
	return if tenths % 10 == 0 then whole else `{whole}.{tenths % 10}`
end

-- 2540000 -> "2.5M kg"
function Ghosts.weightText(weight: number): string
	for _, unit in { { 1e6, "M" }, { 1e3, "K" } } do
		if weight >= unit[1] then
			return `{Ghosts.number(math.floor(weight / unit[1] * 10) / 10)}{unit[2]} kg`
		end
	end
	return `{weight} kg`
end

Ghosts.SELL_SECONDS = Balance.SELL_SECONDS -- duszek kosztuje tyle, ile zarobilby w bazie przez tyle sekund

function Ghosts.sellPrice(index: number, weight: number, mutation: number?): number
	return math.round(Ghosts.incomeOf(index, weight, mutation) * Ghosts.SELL_SECONDS)
end

-- Przedzial wagi, z ktorego jest duszek: "1M-10M kg"
function Ghosts.weightClass(weight: number): string
	local steps = #Ghosts.WEIGHT_CHANCES
	local step = math.clamp(math.floor(weightShare(weight) * steps + 1e-6), 0, steps - 1)
	local low = Ghosts.MIN_WEIGHT * (Ghosts.MAX_WEIGHT / Ghosts.MIN_WEIGHT) ^ (step / steps)
	return `{(Ghosts.weightText(math.round(low)):gsub(" kg", ""))}-{Ghosts.weightText(math.round(low * 10))}`
end

-- Nazwa razem z mutacja: "Golden King Lion"
function Ghosts.nameOf(index: number, mutation: number?): string
	local info = Mutations.LIST[mutation or 0]
	return if info then `{info.name} {Ghosts.LIST[index].name}` else Ghosts.LIST[index].name
end

-- Kolor ramek i napisow: mutacja jest wazniejsza niz rzadkosc
function Ghosts.colorOf(index: number, mutation: number?): Color3
	local info = Mutations.LIST[mutation or 0]
	return if info then info.color else Ghosts.LIST[index].rarityColor
end

-- Zarobek duszka: "+$8/s"
function Ghosts.incomeText(income: number): string
	return `+${Ghosts.number(income)}/s`
end

-- 274 -> "274", 1234567 -> "1.2M"
function Ghosts.short(n: number): string
	if n >= 1e4 then
		for _, unit in { { 1e15, "Qa" }, { 1e12, "T" }, { 1e9, "B" }, { 1e6, "M" }, { 1e3, "K" } } do
			if n >= unit[1] then
				return Ghosts.number(math.floor(n / unit[1] * 10) / 10) .. unit[2]
			end
		end
	end
	return Ghosts.number(math.floor(n))
end

local rgb = Color3.fromRGB
local v3 = Vector3.new
local WHITE = Color3.new(1, 1, 1)
Ghosts.MONEY_COLOR = rgb(125, 255, 70) -- kolor kwot, taki jak w liczniku pieniedzy
local OUTLINE = rgb(40, 24, 50)

-- Dlugosc kolejnych czesci sceny po ladowaniu cukierka, w sekundach
Ghosts.SCENE = {
	rustle = 0.6, -- chwila ciszy, duszek siedzi jeszcze w kryjowce
	approach = 2.4, -- duszek wychodzi i podlatuje
	eat = 0.9, -- zjada cukierek na jeden gryz
	happy = 0.8, -- cieszy sie i swieci
}

function Ghosts.sceneLength(): number
	local total = 0
	for _, seconds in Ghosts.SCENE do
		total += seconds
	end
	return total
end

-- Klocki duszka. Przod to -Z, srodek glowy jest troche nad punktem 0.
-- egg = jajko (elipsoida), can = pionowy walec, box = klocek.
-- opt: glow = swieci, z / x / y = obrot w stopniach, alpha = przezroczystosc
local function egg(size, pos, color, opt)
	return { kind = "egg", size = size, pos = pos, color = color, opt = opt or {} }
end
local function can(width, height, pos, color, opt)
	return { kind = "can", size = v3(height, width, width), pos = pos, color = color, opt = opt or {} }
end
local function box(size, pos, color, opt)
	return { kind = "box", size = size, pos = pos, color = color, opt = opt or {} }
end
-- Punkt na okregu wokol duszka; kat 0 = przod, dodatni = w prawo duszka
local function around(angle, radius, y)
	local a = math.rad(angle)
	return v3(math.sin(a) * radius, y, -math.cos(a) * radius)
end

Ghosts.WORLDS = { "Meadow", "Desert", "Jungle", "Candy", "Ocean", "Volcano", "Crystal", "Space", "Mushroom", "Storm", "Ruins", "Neon" }

-- Rzadkosci od najczestszej: nazwa, kolor i ile iskierek na sekunde
Ghosts.RARITIES = {
	{ "Common", rgb(150, 220, 130), 0 },
	{ "Uncommon", rgb(70, 205, 235), 0 },
	{ "Rare", rgb(70, 130, 255), 3 },
	{ "Epic", rgb(190, 80, 255), 5 },
	{ "Legendary", rgb(255, 176, 30), 7 },
	{ "Mythic", rgb(255, 60, 60), 10 },
	{ "Divine", rgb(40, 230, 200), 14 },
	{ "Secret", rgb(255, 80, 200), 20 },
	{ "Celestial", rgb(120, 190, 255), 20 },
	{ "Eternal", rgb(140, 90, 255), 22 },
	{ "Godly", rgb(255, 214, 60), 24 },
	{ "Infinite", rgb(60, 255, 180), 26 },
}
-- Rzadkosc zwyklego duszka w kolejnych swiatach; rzadszy ma o jeden stopien wiecej, bardzo rzadki o dwa
local WORLD_RARITY = { 1, 2, 3, 4, 5, 6, 7, 8, 9, 9, 10, 10 }
-- Zarobek na sekunde najlzejszego zwyklego duszka w kolejnych swiatach i mnozniki dla trzech rzadkosci
local WORLD_INCOME = Balance.WORLD_INCOME
local TIER_INCOME = Balance.TIER_INCOME

-- world = numer swiata, tier: 1 = zwykly, 2 = rzadszy, 3 = bardzo rzadki, extra: dodatki danego duszka
Ghosts.LIST = {
	{
		name = "Flower Ghost", world = 1, tier = 1,
		body = rgb(168, 236, 150), dark = rgb(110, 206, 110), glow = rgb(170, 255, 150), eye = rgb(50, 130, 70),
		extra = function(add)
			local function flower(c, s, petal)
				for n = 0, 5 do
					local a = n * 60
					add(egg(v3(0.75, 0.35, 1.05) * s, c + around(a, 0.75 * s, 0), petal, { y = -a }))
				end
				add(egg(v3(0.85, 0.6, 0.85) * s, c + v3(0, 0.1 * s, 0), rgb(255, 210, 50)))
			end
			-- duzy kwiat nad czolem, zwrocony do przodu
			for n = 0, 5 do
				local a = math.rad(n * 60)
				add(egg(v3(1.15, 1.5, 0.45), v3(math.sin(a) * 1.05, 3.1 + math.cos(a) * 1.05, -1), rgb(255, 104, 160), { z = -n * 60 }))
			end
			add(egg(v3(1.3, 1.3, 0.8), v3(0, 3.1, -1.1), rgb(255, 210, 50)))
			flower(v3(1.7, 1.85, -0.5), 0.7, rgb(255, 255, 255))
			flower(v3(-1.7, 1.85, -0.5), 0.7, rgb(190, 130, 255))
			add(egg(v3(1.3, 0.25, 0.7), v3(1.45, 2.35, 0.5), rgb(50, 160, 70), { z = -25 }))
			add(egg(v3(1.3, 0.25, 0.7), v3(-1.45, 2.35, 0.5), rgb(50, 160, 70), { z = 25 }))
		end,
	},
	{
		name = "Sand Ghost", world = 2, tier = 1,
		body = rgb(248, 206, 116), dark = rgb(226, 168, 80), glow = rgb(255, 214, 110), eye = rgb(140, 80, 30),
		extra = function(add)
			-- kapelusz
			add(egg(v3(6.2, 0.5, 5.2), v3(0, 1.95, 0), rgb(150, 88, 48)))
			add(can(3.3, 1.3, v3(0, 2.6, 0), rgb(172, 104, 58)))
			add(egg(v3(3.3, 1.2, 3.3), v3(0, 3.2, 0), rgb(172, 104, 58)))
			add(can(3.42, 0.5, v3(0, 2.3, 0), rgb(226, 62, 56)))
			add(egg(v3(0.8, 0.8, 0.3), v3(0, 2.4, -1.72), rgb(255, 214, 70)))
			-- maly kaktus w dloni
			add(egg(v3(0.95, 2.2, 0.95), v3(2.9, 0.1, -0.7), rgb(70, 170, 84)))
			add(egg(v3(0.5, 1, 0.5), v3(3.5, 0.5, -0.7), rgb(70, 170, 84), { z = -20 }))
			add(egg(v3(0.6, 0.45, 0.6), v3(2.9, 1.25, -0.7), rgb(255, 110, 160)))
		end,
	},
	{
		name = "Leaf Ghost", world = 3, tier = 1,
		body = rgb(86, 196, 104), dark = rgb(48, 152, 78), glow = rgb(120, 255, 150), eye = rgb(20, 90, 50),
		extra = function(add)
			local greens = { rgb(34, 132, 62), rgb(60, 172, 70) }
			for n = 0, 6 do -- czupryna z lisci
				local a = n * 360 / 7 + 25
				add(egg(v3(1.1, 0.3, 2.5), around(a, 1.25, 2.75), greens[n % 2 + 1], { y = -a, x = -18 }))
			end
			add(egg(v3(0.9, 0.3, 2), v3(0.35, 3.5, 0), greens[2], { x = 75, z = 10 }))
			add(egg(v3(0.8, 0.3, 1.7), v3(-0.4, 3.35, 0.2), greens[1], { x = 75, z = -18 }))
			for n, x in { -0.45, 0.3, 0 } do -- jagody
				add(egg(Vector3.one * 0.6, v3(x, if n == 3 then 2.95 else 2.6, -1.35), rgb(255, 120, 40)))
			end
			for n = 0, 9 do -- pnacze
				add(egg(v3(0.9, 0.35, 0.5), around(n * 36, 2.2, -1.35 + (n % 2) * 0.2), greens[n % 2 + 1], { y = -n * 36, z = 20 }))
			end
		end,
	},
	{
		name = "Sugar Ghost", world = 4, tier = 1,
		body = rgb(255, 156, 208), dark = rgb(246, 112, 180), glow = rgb(255, 150, 220), eye = rgb(150, 40, 110),
		extra = function(add)
			local cream = rgb(255, 246, 232)
			for n = 0, 7 do -- bita smietana
				add(egg(v3(1.5, 0.95, 1.3), around(n * 45, 1.45, 2.05), cream, { y = -n * 45 }))
			end
			add(egg(v3(3, 1.3, 3), v3(0, 2.6, 0), cream))
			add(egg(v3(2, 1.1, 2), v3(0.1, 3.3, 0), cream))
			add(egg(v3(1.1, 0.9, 1.1), v3(0.2, 3.9, 0), cream))
			add(egg(Vector3.one * 1.05, v3(0.2, 4.6, 0), rgb(236, 36, 66)))
			local sprinkle = { rgb(80, 210, 255), rgb(255, 220, 70), rgb(140, 100, 255), rgb(110, 230, 120) }
			for n = 0, 7 do
				add(egg(v3(0.5, 0.2, 0.2), around(n * 45 + 20, 1.35, 2.95 - (n % 2) * 0.35), sprinkle[n % 4 + 1], { z = n * 50 }))
			end
			-- lizak w dloni
			add(can(0.25, 2.4, v3(2.9, 0, -0.8), WHITE))
			add(egg(v3(1.9, 1.9, 0.55), v3(2.9, 1.7, -0.8), rgb(255, 70, 120)))
			add(egg(v3(1.25, 1.25, 0.65), v3(2.9, 1.7, -0.8), WHITE))
			add(egg(v3(0.65, 0.65, 0.75), v3(2.9, 1.7, -0.8), rgb(255, 70, 120)))
		end,
	},
	{
		name = "Water Ghost", world = 5, tier = 1,
		body = rgb(86, 188, 250), dark = rgb(44, 142, 226), glow = rgb(120, 225, 255), eye = rgb(20, 70, 160),
		extra = function(add)
			local fin, light = rgb(30, 104, 206), rgb(196, 240, 255)
			add(egg(v3(0.5, 2.6, 2.4), v3(0, 3, 0.5), fin, { x = -25 })) -- pletwa
			add(egg(v3(0.4, 1.7, 1.6), v3(0, 2.7, 1.5), fin, { x = -50 }))
			for _, s in { -1, 1 } do
				add(egg(v3(1.9, 0.35, 1.3), v3(2.4 * s, 0.9, 0.3), fin, { z = 35 * s }))
				add(egg(v3(1.5, 0.3, 1), v3(2.5 * s, 0.35, 0.4), light, { z = 10 * s }))
			end
			-- rozgwiazda i babelki
			for n = 0, 4 do
				local a = math.rad(n * 72)
				add(egg(v3(0.35, 0.8, 0.3), v3(1.2 + math.sin(a) * 0.35, 1.75 + math.cos(a) * 0.35, -1.55), rgb(255, 130, 90), { z = -n * 72 }))
			end
			for _, b in { { 2.6, 2.6, -0.8, 0.9 }, { 3.2, 3.6, -0.3, 0.55 }, { -2.7, 2.9, 0, 0.7 }, { -3.1, -1.6, -0.8, 0.5 } } do
				add(egg(Vector3.one * b[4], v3(b[1], b[2], b[3]), light, { glow = true, alpha = 0.35 }))
			end
		end,
	},
	{
		name = "Fire Ghost", world = 6, tier = 1,
		body = rgb(255, 134, 54), dark = rgb(222, 66, 32), glow = rgb(255, 130, 40), eye = rgb(150, 20, 10),
		extra = function(add)
			local red, orange, yellow = rgb(240, 60, 20), rgb(255, 130, 20), rgb(255, 216, 80)
			for n = 0, 7 do -- korona z plomieni
				local a = n * 45
				local tall = if n % 2 == 0 then 2.4 else 1.7
				add(egg(v3(1.1, tall, 1), around(a, 1.35, 2 + tall / 4), if n % 2 == 0 then red else orange, { glow = true }))
			end
			add(egg(v3(1.7, 3.4, 1.6), v3(0, 3.2, 0), orange, { glow = true }))
			add(egg(v3(1.05, 2.8, 1.05), v3(0.15, 3.9, -0.1), yellow, { glow = true }))
			for _, s in { -1, 1 } do -- rozki i ogien w dloniach
				add(egg(v3(0.6, 1.5, 0.6), v3(1.75 * s, 2, -0.9), rgb(70, 40, 44), { z = -28 * s }))
				add(egg(v3(0.8, 1.3, 0.8), v3(2.9 * s, 0.35, -0.8), orange, { glow = true }))
				add(egg(v3(0.45, 0.8, 0.45), v3(2.9 * s, 0.6, -1.05), yellow, { glow = true }))
			end
		end,
	},
	{
		name = "Crystal Ghost", world = 7, tier = 1,
		body = rgb(178, 138, 250), dark = rgb(132, 92, 226), glow = rgb(200, 160, 255), eye = rgb(80, 30, 170),
		extra = function(add)
			local ice, pink = rgb(110, 236, 255), rgb(255, 120, 226)
			for n = -2, 2 do -- korona z krysztalow
				local tall = 3 - math.abs(n) * 0.65
				add(box(v3(0.8, tall, 0.8), v3(n * 0.8, 2.4 + tall / 2 - math.abs(n) * 0.25, -0.3), if n % 2 == 0 then ice else pink, { glow = true, z = -n * 13, y = 45 }))
			end
			add(can(3.5, 0.45, v3(0, 2, 0), rgb(255, 214, 90)))
			add(box(v3(0.75, 0.75, 0.4), v3(0, 1.75, -1.75), pink, { glow = true, z = 45 }))
			for n, p in { { 3.3, 1.6, -0.4 }, { -3.3, 1.2, -0.2 }, { 3.1, -1.8, -0.6 }, { -3.1, -1.7, -0.7 } } do -- latajace odlamki
				add(box(v3(0.45, 1.1, 0.45), v3(p[1], p[2], p[3]), if n % 2 == 0 then ice else pink, { glow = true, z = n * 25, y = 45 }))
			end
		end,
	},
	{
		name = "Cosmic Ghost", world = 8, tier = 1,
		body = rgb(74, 56, 170), dark = rgb(44, 32, 120), glow = rgb(170, 140, 255), eye = rgb(90, 230, 255),
		extra = function(add)
			local gold, star = rgb(255, 208, 90), rgb(255, 244, 170)
			for n = 0, 23 do -- pierscien planety, lekko przechylony
				local p = around(n * 15, 3.7, 0)
				add(egg(v3(1.15, 0.28, 0.95), v3(p.X, -0.95 + p.X * 0.16, p.Z), if n % 3 == 0 then rgb(255, 140, 210) else gold, { y = -n * 15, glow = true }))
			end
			for _, s in { -1, 1 } do -- czulki z gwiazdkami
				add(can(0.22, 1.6, v3(0.95 * s, 3, 0), rgb(190, 180, 255), { z = -22 * s }))
				add(box(Vector3.one * 0.75, v3(1.3 * s, 3.9, 0), star, { glow = true, z = 45, x = 45 }))
			end
			for _, p in { { 60, 1.4, 0.35 }, { -58, 1.7, 0.28 }, { 20, 1.85, 0.25 }, { -75, 0.2, 0.3 }, { 80, -0.1, 0.25 }, { 140, 0.8, 0.4 }, { 200, 0.2, 0.35 }, { 250, 1, 0.3 } } do
				local r = if p[2] > 0.4 then math.sqrt(math.max(2.2 ^ 2 - (p[2] - 0.4) ^ 2, 0)) else 2.2
				add(egg(Vector3.one * p[3], around(p[1], r, p[2]), WHITE, { glow = true }))
			end
			add(egg(Vector3.one * 1.1, v3(-3.1, 2.6, 0.2), rgb(90, 210, 255)))
			add(egg(v3(1.9, 0.18, 1.9), v3(-3.1, 2.6, 0.2), WHITE, { z = 25 }))
		end,
	},
}

-- Nazwy zwierzat widoczne w grze, po kolei jak numery w LIST. Dawna nazwa zostaje w "model", bo tak nazywaja sie modele w Creatures.
local ANIMALS = {
	"Flower Lizard", "Sand Fennec", "Leaf Snake", "Candy Bunny", "Reef Shark", "Fire Cerberus",
	"Crystal Turtle", "Cosmic Manta", "Honey Bee", "Royal Peacock", "Cactus Armadillo", "Pharaoh Scorpion",
	"Jungle Parrot", "Saber Tiger", "Donut Crab", "Cake Triceratops", "Glow Jellyfish", "Pirate Octopus",
	"Magma Gorilla", "Lava Dragon", "Ice Mammoth", "Star Unicorn", "Astro Bear", "Black Hole Spider",
	"Mushroom Frog", "Swamp Snail", "Fairy Moth", "Cloud Ram", "Thunder Eagle", "Tornado Bull",
	"Stone Gargoyle", "Knight Beetle", "King Lion", "Robot Raptor", "DJ Bat", "Glitch Mantis",
}
for _, info in require(script:WaitForChild("NewGhosts"))(egg, can, box, around) do
	table.insert(Ghosts.LIST, info)
end
local byWorld: { { number } } = {}
for index, info in Ghosts.LIST do
	info.model, info.name = info.name, ANIMALS[index]
	info.rank = WORLD_RARITY[info.world] + info.tier - 1
	info.income = WORLD_INCOME[info.world] * TIER_INCOME[info.tier]
	info.rarity, info.rarityColor, info.sparkles = table.unpack(Ghosts.RARITIES[info.rank])
	byWorld[info.world] = byWorld[info.world] or {}
	byWorld[info.world][info.tier] = index
end

-- Trzy duszki swiata: { zwykly, rzadszy, bardzo rzadki }
function Ghosts.ofWorld(world: number): { number }
	return byWorld[world]
end

-- Szanse w procentach, gdy cukierek spadnie w danym swiecie: { swiat wzgledem niego, { zwykly, rzadszy, bardzo rzadki } }
Ghosts.ODDS = {
	{ 0, { 52, 15, 3 } }, -- ten swiat: 70%
	{ -1, { 12, 3.2, 0.8 } }, -- poprzedni: 16%
	{ -2, { 6, 1.6, 0.4 } }, -- jeszcze blizszy: 8%
	{ 1, { 4.4, 0.55, 0.05 } }, -- nastepny: 5%
	{ 2, { 0.88, 0.11, 0.01 } }, -- jeszcze dalszy: 1%
}

-- Szansa w procentach na kazdego duszka w danym swiecie. Swiaty spoza mapy przechodza na najblizszy istniejacy.
-- "rare" mnozy szanse na rzadszego i bardzo rzadkiego duszka, a calosc nadal daje 100%.
function Ghosts.oddsIn(world: number, rare: number?): { [number]: number }
	local odds, total = {}, 0
	for _, part in Ghosts.ODDS do
		local from = math.clamp(world + part[1], 1, #Ghosts.WORLDS)
		for tier, chance in part[2] do
			local index = byWorld[from][tier]
			chance *= if tier > 1 then rare or 1 else 1
			odds[index] = (odds[index] or 0) + chance
			total += chance
		end
	end
	if rare then
		for index, chance in odds do
			odds[index] = chance * 100 / total
		end
	end
	return odds
end

-- Losuje duszka dla swiata, w ktorym spadl cukierek. Zwraca jego numer i prawdziwa szanse (0-1).
function Ghosts.rollGhost(world: number, rare: number?): (number, number)
	local roll = random:NextNumber(0, 100)
	local last, odds
	for index, chance in Ghosts.oddsIn(world, rare) do
		last, odds = index, chance / 100
		if roll < chance then
			break
		end
		roll -= chance
	end
	return last, odds
end

-- Cialo i buzia, wspolne dla wszystkich
local function basics(info, add)
	local black = rgb(26, 20, 40)
	add({ kind = "ball", size = Vector3.one * 4.4, pos = v3(0, 0.4, 0), color = info.body, opt = {} })
	add(can(4.4, 2, v3(0, -0.6, 0), info.body))
	for n = 0, 7 do -- falbanka na dole
		add(egg(v3(1.75, 2, 1.75), around(n * 45 + 22.5, 1.38, -1.7 - (n % 2) * 0.35), if n % 2 == 0 then info.body else info.dark))
	end
	for _, s in { -1, 1 } do
		add(egg(v3(1.05, 1.7, 0.95), v3(2.35 * s, -0.55, -0.65), info.dark, { z = 38 * s, x = 20 }))
		add(egg(v3(1.2, 1.65, 0.5), around(23 * s, 2.08, 0.35), black, { y = -23 * s }))
		add(egg(v3(0.85, 0.8, 0.3), around(23 * s, 2.25, 0), info.eye, { y = -23 * s, glow = true }))
		add(egg(v3(0.5, 0.6, 0.25), around(23 * s + 5, 2.33, 0.72), WHITE, { y = -23 * s, glow = true }))
		add(egg(v3(0.25, 0.28, 0.2), around(23 * s - 6, 2.35, 0.02), WHITE, { y = -23 * s, glow = true }))
		add(egg(v3(0.8, 0.45, 0.25), around(47 * s, 2.14, -0.5), rgb(255, 120, 150), { y = -47 * s }))
	end
	add(egg(v3(0.8, 0.62, 0.3), v3(0, -0.62, -2.14), black))
	add(egg(v3(0.5, 0.28, 0.3), v3(0, -0.76, -2.2), rgb(255, 110, 130)))
end

-- Jak mocno swieci pojedynczy duszek: rzadszy mocniej
function Ghosts.glowOf(index: number): number
	return 0.5 + Ghosts.LIST[index].rank * 0.12
end

-- Buduje duszka w danej skali. "Handle" to jego glowa.
function Ghosts.make(index: number, scale: number, anchored: boolean, mutation: number?): Model
	local info = Ghosts.LIST[index]
	local form = Mutations.LIST[mutation or 0]
	local model = Instance.new("Model")
	model.Name = info.name
	local handle
	local painted = form ~= nil
	local function add(piece)
		local opt = piece.opt
		local color = if painted then Mutations.paint(mutation, piece) else piece.color
		local p = Instance.new("Part")
		p.Name = if handle then "Piece" else "Handle"
		if piece.kind == "ball" then
			p.Shape = Enum.PartType.Ball
		elseif piece.kind == "can" then
			p.Shape = Enum.PartType.Cylinder
		elseif piece.kind == "egg" then
			local mesh = Instance.new("SpecialMesh")
			mesh.MeshType = Enum.MeshType.Sphere
			mesh.Parent = p
		end
		p.Size = piece.size * scale
		p.CFrame = CFrame.new(piece.pos * scale)
			* CFrame.Angles(0, math.rad(opt.y or 0), 0)
			* CFrame.Angles(math.rad(opt.x or 0), 0, math.rad(opt.z or 0))
			* (if piece.kind == "can" then CFrame.Angles(0, 0, math.pi / 2) else CFrame.identity)
		-- wielkie swiecace czesci olbrzyma sa troche ciemniejsze, bo inaczej ich blask zalewa ekran
		p.Color = if opt.glow then color:Lerp(Color3.new(), 0.15 * math.clamp((scale - 4) / 5, 0, 1)) else color
		p.Material = if opt.glow then Enum.Material.Neon elseif form and form.material then form.material else Enum.Material.SmoothPlastic
		p.Reflectance = if form and not opt.glow then form.shine or 0 else 0
		p.Transparency = opt.alpha or 0
		p.CastShadow = piece.size.Magnitude > 2.5 and not opt.glow
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.Anchored = anchored
		p.CanCollide = false
		p.CanTouch = false
		p.CanQuery = false
		p.Massless = true
		p.Parent = model
		if not handle then
			handle = p
			model.PrimaryPart = p
		elseif not anchored then
			local weld = Instance.new("WeldConstraint")
			weld.Part0 = handle
			weld.Part1 = p
			weld.Parent = p
		end
	end
	local creature = Creatures.find(info.model)
	if creature then
		-- niewidoczna kula w miejscu dawnej glowy: od niej zaleza rozmiar, swiatlo i podnoszenie
		add({ kind = "ball", size = Vector3.one * 4.4, pos = v3(0, 0.4, 0), color = info.body, opt = { alpha = 1 } })
		handle.CastShadow = false
		Creatures.dress(creature, model, handle, scale, anchored, mutation)
	else
		basics(info, add)
		info.extra(add)
	end
	if form and not creature then
		painted = false -- ozdoby mutacji maja wlasne kolory
		Mutations.extra(mutation, add, egg, can, box)
	end

	local light = Instance.new("PointLight")
	light.Color = if form then form.glow else info.glow
	light.Range = math.min(12 * scale, 60)
	light.Brightness = Ghosts.glowOf(index)
	light.Parent = handle
	if info.sparkles > 0 or form then
		local emitter = Instance.new("ParticleEmitter")
		emitter.Name = "Sparkles"
		emitter.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		emitter.Color = if form then ColorSequence.new(WHITE, form.color) else ColorSequence.new(info.glow, info.rarityColor)
		emitter.LightEmission = 0.8
		emitter.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(0.3, 0.55 * scale),
			NumberSequenceKeypoint.new(1, 0),
		})
		emitter.Lifetime = NumberRange.new(1, 1.8)
		emitter.Speed = NumberRange.new(1.5 * scale, 3 * scale)
		emitter.SpreadAngle = Vector2.new(180, 180)
		emitter.Rate = info.sparkles + (if form then 4 + 2 * mutation else 0)
		emitter.Parent = handle
	end
	return model
end

-- Skad i na co patrzy kamera obrazka duszka w skali 1
function Ghosts.view(index: number): (Vector3, Vector3)
	local from, at = Creatures.view(Ghosts.LIST[index].model)
	return from or v3(-5, 2.5, -17), at or v3(0, 0.9, 0)
end

-- Gdzie teraz jest spacerujacy duszek: serwer zapisuje poczatek, cel, start i predkosc odcinka,
-- a kazdy gracz sam plynnie rysuje ruch. Zwraca miejsce i czy duszek idzie.
function Ghosts.walkAt(ghost: Model, now: number): (Vector3, boolean)
	local from, to = ghost:GetAttribute("WalkFrom"), ghost:GetAttribute("WalkTo")
	local way = to - from
	local length = way.Magnitude
	local done = math.max(now - ghost:GetAttribute("WalkStart"), 0) * ghost:GetAttribute("WalkSpeed")
	if length < 0.1 or done >= length then
		return to, false
	end
	return from + way * (done / length), true
end

-- Naturalna predkosc chodu w tej skali (study na sekunde) i jak czesto zwierze leci zamiast isc
function Ghosts.pace(index: number, scale: number): (number?, number?)
	local model = Creatures.find(Ghosts.LIST[index].model)
	local pace = model and model:GetAttribute("Pace")
	return if pace then pace * scale else nil, if model then model:GetAttribute("Flies") else nil
end

-- Zwierzak w plecaku: sam opis, bez modelu. Nie da sie go wziac do reki ani na pasek 1-9.
function Ghosts.makeItem(index: number, weight: number, mutation: number?): Configuration
	local item = Instance.new("Configuration")
	item.Name = Ghosts.nameOf(index, mutation)
	item:SetAttribute("Ghost", index)
	item:SetAttribute("Weight", weight)
	item:SetAttribute("Mutation", mutation)
	return item
end

local function text(parent, name: string, words: string, color: Color3, pos: UDim2, size: UDim2, thick: number)
	local l = Instance.new("TextLabel")
	l.Name = name
	l.BackgroundTransparency = 1
	l.Position = pos
	l.Size = size
	l.Font = Enum.Font.FredokaOne
	l.TextScaled = true
	l.Text = words
	l.TextColor3 = color
	l.ZIndex = 3
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = thick
	stroke.Color = OUTLINE
	stroke.LineJoinMode = Enum.LineJoinMode.Round
	stroke.Parent = l
	l.Parent = parent
	return l
end

local function round(parent, radius: UDim)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = radius
	corner.Parent = parent
end

-- Rysowany plik banknotow, taki jak w liczniku pieniedzy. "size" to wysokosc i szerokosc calego pliku.
function Ghosts.cashIcon(parent: Instance, pos: UDim2, size: UDim2): Frame
	local cash = Instance.new("Frame")
	cash.Name = "Cash"
	cash.AnchorPoint = Vector2.new(0, 0.5)
	cash.Position = pos
	cash.Size = size
	cash.SizeConstraint = Enum.SizeConstraint.RelativeYY
	cash.BackgroundTransparency = 1
	local function piece(owner: Instance, x: number, y: number, w: number, h: number, color: Color3, z: number, radius: number): Frame
		local f = Instance.new("Frame")
		f.AnchorPoint = Vector2.new(0.5, 0.5)
		f.Position = UDim2.fromScale(x, y)
		f.Size = UDim2.fromScale(w, h)
		f.BackgroundColor3 = color
		f.BorderSizePixel = 0
		f.ZIndex = z
		round(f, UDim.new(radius, 0))
		f.Parent = owner
		return f
	end
	local dark = rgb(18, 40, 26)
	-- kazdy banknot to ciemna obwodka i zielony srodek
	for n, bill in { { 0.52, 0.68, 8, rgb(24, 120, 52) }, { 0.5, 0.54, -2, rgb(36, 160, 70) }, { 0.48, 0.4, -12, rgb(72, 214, 98) } } do
		local edge = piece(cash, bill[1], bill[2], 0.96, 0.62, dark, 2 + n * 2, 0.2)
		edge.Rotation = bill[3]
		local face = piece(edge, 0.5, 0.5, 0.88, 0.8, bill[4], 3 + n * 2, 0.16)
		if n == 3 then
			local coin = piece(face, 0.5, 0.5, 0.34, 0.72, rgb(240, 255, 240), 10, 0.5)
			piece(coin, 0.5, 0.64, 0.48, 0.34, dark, 11, 0.5) -- lapka
			for _, toe in { { 0.25, 0.38 }, { 0.5, 0.27 }, { 0.75, 0.38 } } do
				piece(coin, toe[1], toe[2], 0.18, 0.2, dark, 11, 0.5)
			end
		end
	end
	cash.Parent = parent
	if game:GetService("RunService"):IsClient() and game:GetService("RunService"):IsRunning() then
		local Ui = require(game:GetService("ReplicatedStorage"):WaitForChild("Ui")) :: any
		Ui.swapIcon(cash, Ui.CASH, cash:GetChildren(), 1.15, 10)
	end
	return cash
end

-- Kolorowa plakietka z rzadkoscia; "Secret" mieni sie wszystkimi kolorami
function Ghosts.rarityBadge(parent: Instance, index: number, pos: UDim2, size: UDim2, thick: number): Frame
	local info = Ghosts.LIST[index]
	local badge = Instance.new("Frame")
	badge.Name = "Badge"
	badge.AnchorPoint = Vector2.new(0.5, 0)
	badge.Position = pos
	badge.Size = size
	badge.BackgroundColor3 = WHITE
	badge.ZIndex = 2
	round(badge, UDim.new(0.5, 0))
	local gradient = Instance.new("UIGradient")
	if info.rarity == "Secret" or info.rarity == "Infinite" then
		gradient.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, rgb(255, 80, 120)),
			ColorSequenceKeypoint.new(0.3, rgb(255, 180, 50)),
			ColorSequenceKeypoint.new(0.55, rgb(80, 220, 130)),
			ColorSequenceKeypoint.new(0.8, rgb(70, 160, 255)),
			ColorSequenceKeypoint.new(1, rgb(200, 90, 255)),
		})
	else
		gradient.Color = ColorSequence.new(info.rarityColor:Lerp(WHITE, 0.25), info.rarityColor:Lerp(Color3.new(), 0.15))
		gradient.Rotation = 90
	end
	gradient.Parent = badge
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = thick
	stroke.Color = OUTLINE
	stroke.Parent = badge
	text(badge, "Rarity", info.rarity:upper(), WHITE, UDim2.fromScale(0.08, 0.12), UDim2.fromScale(0.84, 0.76), thick * 0.8)
	badge.Parent = parent
	return badge
end

Ghosts.BOARD_SIZE = UDim2.fromScale(11, 6.6) -- w studach
-- Ile razy wiekszy napis ma duszek o tej wadze: olbrzymy widac z daleka, wiec napis tez rosnie
function Ghosts.boardScale(size: number): number
	return math.max(1, size / 4)
end

-- Napis nad duszkiem stojacym w bazie
function Ghosts.makeBoard(index: number, weight: number, mutation: number?): BillboardGui
	local form = Mutations.LIST[mutation or 0]
	local board = Instance.new("BillboardGui")
	board.Name = "Board"
	local size = Ghosts.baseSize(index, weight)
	local grow = Ghosts.boardScale(size)
	board.Size = UDim2.fromScale(Ghosts.BOARD_SIZE.X.Scale * grow, Ghosts.BOARD_SIZE.Y.Scale * grow)
	board.StudsOffsetWorldSpace = v3(0, 4.5 + 8 * size, 0)
	board.MaxDistance = 170 + 60 * (grow - 1)
	board.LightInfluence = 0
	text(board, "GhostName", Ghosts.nameOf(index, mutation), if form then form.color else WHITE, UDim2.fromScale(0, 0), UDim2.fromScale(1, 0.31), 2.5)
	Ghosts.rarityBadge(board, index, UDim2.fromScale(0.5, 0.33), UDim2.fromScale(0.6, 0.2), 2)
	Ghosts.cashIcon(board, UDim2.fromScale(0.13, 0.665), UDim2.fromScale(0.3, 0.23))
	text(board, "Income", Ghosts.incomeText(Ghosts.incomeOf(index, weight, mutation)), Ghosts.MONEY_COLOR, UDim2.fromScale(0.33, 0.55), UDim2.fromScale(0.52, 0.23), 2.5).TextXAlignment =
		Enum.TextXAlignment.Left
	text(board, "Weight", Ghosts.weightText(weight), rgb(205, 232, 255), UDim2.fromScale(0.1, 0.79), UDim2.fromScale(0.8, 0.2), 2.5)
	return board
end

-- Numer swiata, w ktorym jest punkt, albo nil poza swiatami
function Ghosts.worldAt(position: Vector3): number?
	local worlds = workspace:FindFirstChild("Worlds")
	if not worlds then
		return nil
	end
	local p = worlds:GetPivot():PointToObjectSpace(position)
	local depth = worlds.Size.Z / 2 - p.Z
	local index = math.floor(depth / worlds:GetAttribute("WorldLength")) + 1
	return if depth >= 0 and Ghosts.WORLDS[index] then index else nil
end

return Ghosts
